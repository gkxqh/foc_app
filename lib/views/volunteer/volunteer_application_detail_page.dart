import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../models/volunteer_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/volunteer_service.dart';
import 'volunteer_application_form_page.dart';
import 'volunteer_common.dart';

/// 初审通过/退回（仅活动记录：`POST /events/:id/reviews`）。
Future<bool> reviewEventRowsDialog(
  BuildContext context, {
  required String eventId,
  required List<String> ids,
  required String action,
}) async {
  final note = TextEditingController();
  final approved = action == 'approve';
  final ok = await showFyDialog<bool>(
    context,
    builder: (ctx) => FyDialog(
      en: 'REVIEW',
      title: approved ? '初审批通过' : '退回修改',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            approved
                ? '通过后将进入后续审批流程。'
                : '退回后记录回到草稿状态，填报人可修改后重新提交。',
            style: FyType.text(13, color: FyColors.of(ctx).dim, height: 1.5),
          ),
          const SizedBox(height: 12),
          FyField(
            controller: note,
            label: approved ? '初审意见（选填）' : '退回原因（必填）',
            maxLines: 3,
            maxLength: 3000,
          ),
        ],
      ),
      actions: [
        FyButton(
          '取消',
          kind: FyButtonKind.ghost,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
        FyButton(
          approved ? '确认通过' : '确认退回',
          kind: approved ? FyButtonKind.primary : FyButtonKind.danger,
          onPressed: () {
            if (!approved && note.text.trim().isEmpty) {
              showFyToast(ctx, '退回请填写原因', tone: FyTone.warn);
              return;
            }
            Navigator.of(ctx).pop(true);
          },
        ),
      ],
    ),
  );
  final text = note.text.trim();
  note.dispose();
  if (ok != true || !context.mounted) return false;
  final res = await VolunteerService.instance.reviewEventRows(
    eventId,
    ids,
    action: action,
    note: text,
  );
  if (!context.mounted) return false;
  if (res.ok) {
    final results = res.data ?? const [];
    final failed = results.where((r) => !r.ok).toList();
    if (failed.isEmpty) {
      volunteerToast(context, approved ? '已通过初审' : '已退回修改');
      return true;
    }
    volunteerToast(context, failed.first.error.isEmpty ? '处理失败' : failed.first.error, error: true);
    return false;
  }
  volunteerToast(context, resultMessage(res), error: true);
  return false;
}

class VolunteerApplicationDetailPage extends StatefulWidget {
  const VolunteerApplicationDetailPage({super.key, required this.id});

  final String id;

  @override
  State<VolunteerApplicationDetailPage> createState() =>
      _VolunteerApplicationDetailPageState();
}

class _VolunteerApplicationDetailPageState
    extends State<VolunteerApplicationDetailPage> {
  final _service = VolunteerService.instance;
  late String _currentId;
  VolunteerApplication? _app;
  VolunteerMe? _me;
  bool _loading = true;
  String _error = '';
  bool _busy = false;

  bool get _isOperator =>
      _me?.user.roles.admin == true || _me?.user.roles.operator == true;
  bool get _isOwn => _me != null && _app?.memberId == _me!.user.id;
  @override
  void initState() {
    super.initState();
    _currentId = widget.id;
    _load();
  }

  @override
  void didUpdateWidget(covariant VolunteerApplicationDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _currentId = widget.id;
      _load();
    }
  }

  Future<void> _load({bool quiet = false}) async {
    final auth = context.read<AuthProvider>();
    bindVolunteerAuth(auth);
    if (!quiet) setState(() => _loading = true);
    if (!auth.isLoggedIn || !auth.isJwtAccount) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'need_login';
      });
      return;
    }
    final targetId = _currentId;
    final results = await Future.wait([
      _service.me(),
      _service.application(targetId),
    ]);
    if (!mounted || targetId != _currentId) return;
    final meRes = results[0] as VolunteerResult<VolunteerMe>;
    final appRes = results[1] as VolunteerResult<VolunteerApplication>;
    if (!meRes.ok) {
      setState(() {
        _loading = false;
        _error = resultMessage(meRes, fallback: '加载账号失败');
      });
      return;
    }
    if (!appRes.ok) {
      setState(() {
        _loading = false;
        _error = resultMessage(appRes, fallback: '加载申请失败');
      });
      return;
    }
    setState(() {
      _me = meRes.data;
      _app = appRes.data;
      _loading = false;
      _error = '';
    });
  }

  Future<void> _run(Future<VolunteerResult<VolunteerApplication>> Function() action, {String? success}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) {
      volunteerToast(context, resultMessage(res), error: true);
      return;
    }
    setState(() {
      _app = res.data;
      if (res.data != null && res.data!.id.isNotEmpty) {
        _currentId = res.data!.id;
      }
    });
    if (success != null) volunteerToast(context, success);
  }

  Future<void> _edit() async {
    final app = _app;
    if (app == null) return;
    final updated = await pushFyPage<VolunteerApplication>(
      context,
      VolunteerApplicationFormPage(application: app),
    );
    if (!mounted) return;
    if (updated != null) {
      setState(() {
        _app = updated;
        if (updated.id.isNotEmpty) _currentId = updated.id;
      });
      volunteerToast(context, '已保存修改');
      await _load(quiet: true);
    }
  }

  Future<void> _upload() async {
    final app = _app;
    if (app == null || _busy) return;
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1800,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.isEmpty) {
      volunteerToast(context, '无法读取所选文件', error: true);
      return;
    }
    if (bytes.length > 10 * 1024 * 1024) {
      volunteerToast(context, '单个文件须小于 10 MB', error: true);
      return;
    }
    var name = file.name;
    if (!RegExp(r'\.(png|jpe?g|gif|webp)$', caseSensitive: false).hasMatch(name)) {
      name = '${name.isEmpty ? 'photo' : name}.jpg';
    }
    setState(() => _busy = true);
    final res = await _service.uploadApplicationFile(
      app.id,
      name: name,
      bytes: bytes,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) {
      volunteerToast(context, resultMessage(res), error: true);
      return;
    }
    volunteerToast(context, '材料已上传');
    await _load(quiet: true);
  }

  Future<void> _deleteFile(VolunteerFileItem f) async {
    final app = _app;
    if (app == null || _busy) return;
    final ok = await volunteerConfirm(
      context,
      title: '删除材料',
      message: '确认删除「${f.name}」？此操作只影响当前草稿。',
      confirmLabel: '删除',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final res = await _service.deleteApplicationFile(app.id, f.id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) {
      volunteerToast(context, resultMessage(res), error: true);
      return;
    }
    volunteerToast(context, '已删除');
    await _load(quiet: true);
  }

  Future<void> _submit() async {
    final app = _app;
    if (app == null) return;
    final ok = await volunteerConfirm(
      context,
      title: '提交申请',
      message: '提交后进入审批流程，草稿内容与材料将不可修改。确认提交？',
      confirmLabel: '提交',
    );
    if (!ok || !mounted) return;
    await _run(() => _service.submitApplication(app.id), success: '已提交');
  }

  Future<void> _copy() async {
    final app = _app;
    if (app == null) return;
    await _run(() => _service.copyApplication(app.id), success: '已生成新的草稿');
  }

  Future<void> _cancel() async {
    final app = _app;
    if (app == null) return;
    final ok = await volunteerConfirm(
      context,
      title: '撤回申请',
      message: '确认撤回该审批中的申请？',
      confirmLabel: '撤回',
      danger: true,
    );
    if (!ok || !mounted) return;
    await _run(() => _service.cancelApplication(app.id), success: '已撤回');
  }

  Future<void> _extend() async {
    final app = _app;
    if (app == null) return;
    final due = TextEditingController(
      text: dateOnly(DateTime.now().add(const Duration(days: 3))),
    );
    final note = TextEditingController();
    final ok = await showFyDialog<bool>(
      context,
      builder: (ctx) => FyDialog(
        en: 'EXTEND',
        title: '延长截止日期',
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FyPressRow(
              onTap: () async {
                final picked = await showFyDatePicker(
                  ctx,
                  initial: DateTime.tryParse(due.text) ?? DateTime.now().add(const Duration(days: 3)),
                  first: DateTime.now().add(const Duration(days: 1)),
                  last: DateTime.now().add(const Duration(days: 90)),
                );
                if (picked != null) due.text = dateOnly(picked);
              },
              padding: EdgeInsets.zero,
              child: FyField(
                controller: due,
                enabled: false,
                label: '新截止日期',
                helper: '点击选择日期',
              ),
            ),
            const SizedBox(height: 12),
            FyField(
              controller: note,
              label: '延期原因（必填）',
              maxLines: 3,
              maxLength: 3000,
            ),
          ],
        ),
        actions: [
          FyButton('取消', kind: FyButtonKind.ghost, onPressed: () => Navigator.of(ctx).pop(false)),
          FyButton('确认延期', onPressed: () {
            if (note.text.trim().isEmpty) {
              showFyToast(ctx, '请填写延期原因', tone: FyTone.warn);
              return;
            }
            Navigator.of(ctx).pop(true);
          }),
        ],
      ),
    );
    final dueOn = due.text.trim();
    final noteText = note.text.trim();
    due.dispose();
    note.dispose();
    if (ok != true || !mounted) return;
    await _run(
      () => _service.extendApplication(app.id, dueOn: dueOn, note: noteText),
      success: '截止日期已延长',
    );
  }

  Future<void> _review(String action) async {
    final app = _app;
    if (app == null || app.eventId == null) return;
    final changed = await reviewEventRowsDialog(
      context,
      eventId: app.eventId!,
      ids: [app.id],
      action: action,
    );
    if (changed && mounted) await _load(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'APPLICATION',
      title: '申请详情',
      body: _loading
          ? const FyBody(children: [FySkeleton(height: 200), SizedBox(height: 12), FySkeleton(height: 120)])
          : _error == 'need_login'
          ? volunteerNeedLogin(context, onLoggedIn: _load)
          : _error.isNotEmpty
          ? volunteerError(_load, _error)
          : _content(),
    );
  }

  Widget _content() {
    final app = _app!;
    final me = _me!;
    final c = FyColors.of(context);
    return FyBody(
      onRefresh: () => _load(quiet: true),
      children: [
        FyPanel(
          cut: true,
          accentEdge: true,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      app.activity.isEmpty ? '未填写事项' : app.activity,
                      style: FyType.disp(18, weight: 700, color: c.ink, height: 1.3),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FyTag(app.status.label, tone: statusTone(app.status)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                [
                  if (app.memberName.isNotEmpty) app.memberName,
                  if (app.department.isNotEmpty) app.department,
                  if (app.category.isNotEmpty) app.category,
                  if (app.completedOn.isNotEmpty) app.completedOn,
                ].join(' · '),
                style: FyType.mono(11.5, color: c.dim),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: FyStat(fmtSignedPoints(app.points), '申报积分')),
                  Expanded(child: FyStat('${app.files.length}', '个人材料')),
                  Expanded(child: FyStat('${app.totalFileCount}', '材料合计')),
                ],
              ),
              if (app.overdue) ...[
                const SizedBox(height: 10),
                const FyNotice('已超过截止时间，请尽快处理或申请延期。', tone: FyTone.warn),
              ],
              if (app.lastError.isNotEmpty) ...[
                const SizedBox(height: 10),
                FyNotice('推送审批失败：${app.lastError}', tone: FyTone.danger),
              ],
              if (app.dueAt.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('截止：${app.dueAt.replaceFirst('T', ' ').replaceFirst(RegExp(r'\.\d+Z$'), ' UTC')}', style: FyType.text(11.5, color: c.dim)),
              ],
            ],
          ),
        ),
        if (app.canReview && app.eventId != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: FyButton('初审通过', icon: Icons.check, busy: _busy, onPressed: () => _review('approve'))),
              const SizedBox(width: 10),
              Expanded(child: FyButton('退回修改', kind: FyButtonKind.danger, busy: _busy, onPressed: () => _review('reject'))),
            ],
          ),
        ],
        const SizedBox(height: 12),
        FySection(
          en: 'DETAIL',
          cn: '申请信息',
          children: [
            FyPanel(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _kv('贡献事项', app.activity, c),
                  _kv('计分依据', app.basis, c),
                  if (app.reviewNote.isNotEmpty) _kv('审批意见', app.reviewNote, c),
                  if (app.submittedAt.isNotEmpty) _kv('提交时间', app.submittedAt, c),
                  if (app.instanceCode.isNotEmpty) _kv('审批实例', app.instanceCode, c),
                  if (app.reporterName.isNotEmpty && app.reporterName != app.memberName)
                    _kv('填报人', app.reporterName, c),
                  if (app.metrics.isNotEmpty) _kv('指标', app.metrics.entries.map((e) => '${e.key}: ${e.value}').join('；'), c),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FySection(
          en: 'FILES',
          cn: '证明材料',
          trailing: app.canEdit
              ? FyButton('上传图片', icon: Icons.upload, kind: FyButtonKind.ghost, busy: _busy, onPressed: _upload)
              : null,
          children: [
            if (app.files.isEmpty && app.publicFiles.isEmpty)
              FyPanel(
                padding: const EdgeInsets.all(14),
                child: Text(
                  app.canEdit ? '尚无材料。提交前请上传证明图片（最多 5 份，单份 ≤ 10 MB）。' : '未上传材料。',
                  style: FyType.text(12.5, color: c.dim, height: 1.5),
                ),
              )
            else
              FyPanel(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  children: [
                    for (final f in app.files)
                      _fileRow(f, c, deletable: app.canEdit, onDelete: () => _deleteFile(f)),
                    for (final f in app.publicFiles)
                      _fileRow(f, c, deletable: false, public: true),
                  ],
                ),
              ),
          ],
        ),
        if (app.extensions.isNotEmpty) ...[
          const SizedBox(height: 12),
          FySection(
            en: 'EXTENSIONS',
            cn: '延期记录',
            children: [
              FyPanel(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in app.extensions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '${e['note'] ?? ''}（${e['created_at'] ?? ''}）',
                          style: FyType.text(12.5, color: c.ink2, height: 1.45),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
        if (app.adjustments.isNotEmpty) ...[
          const SizedBox(height: 12),
          FySection(
            en: 'ADJUSTMENTS',
            cn: '关联积分调整',
            children: [
              FyPanel(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final a in app.adjustments)
                      Text('${a.effectiveOn} · ${a.kindLabel} ${fmtSignedPoints(a.amount)} 分 · ${a.reason}', style: FyType.text(12.5, color: c.ink2, height: 1.5)),
                  ],
                ),
              ),
            ],
          ),
        ],
        if (app.comments.isNotEmpty) ...[
          const SizedBox(height: 12),
          FySection(
            en: 'COMMENTS',
            cn: '审批记录',
            children: [
              FyPanel(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final s in app.comments)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(s, style: FyType.text(12.5, color: c.ink2, height: 1.45)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        _actionBar(app, me, c),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _kv(String k, String v, FyColors c) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k, style: FyType.mono(10.5, color: c.dim)),
        const SizedBox(height: 2),
        Text(v.isEmpty ? '—' : v, style: FyType.text(13.5, color: c.ink, height: 1.5)),
      ],
    ),
  );

  Widget _fileRow(
    VolunteerFileItem f,
    FyColors c, {
    required bool deletable,
    bool public = false,
    VoidCallback? onDelete,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(public ? Icons.folder_outlined : Icons.attach_file, size: 17, color: c.dim),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${f.name}${public ? '（活动公共材料）' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FyType.text(13, color: c.ink2),
            ),
          ),
          const SizedBox(width: 8),
          FyMono(f.sizeLabel, size: 10.5, color: c.dim),
          if (deletable)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: FyIconButton(icon: Icons.delete_outline, label: '删除材料', size: 18, onTap: _busy ? null : onDelete),
            ),
        ],
      ),
    );
  }

  Widget _actionBar(VolunteerApplication app, VolunteerMe me, FyColors c) {
    final buttons = <Widget>[];
    if (app.canEdit) {
      buttons.add(FyButton('编辑草稿', icon: Icons.edit_outlined, kind: FyButtonKind.ghost, onPressed: _busy ? null : _edit));
    }
    if (app.isDraft && _isOwn && !app.isEvent) {
      buttons.add(FyButton('提交申请', icon: Icons.send_outlined, busy: _busy, onPressed: _submit));
    }
    if (app.canCopy) {
      buttons.add(FyButton('重新申报', icon: Icons.copy_outlined, kind: FyButtonKind.ghost, busy: _busy, onPressed: _copy));
    }
    if (app.canRetry) {
      buttons.add(FyButton('重试推送', icon: Icons.refresh, kind: FyButtonKind.ghost, busy: _busy, onPressed: () => _run(() => _service.retryApplication(app.id), success: '已重新推送')));
    }
    if (app.canCancel) {
      buttons.add(FyButton('撤回申请', icon: Icons.undo, kind: FyButtonKind.danger, busy: _busy, onPressed: _cancel));
    }
    if (_isOperator && app.status.inProgress) {
      buttons.add(FyButton('刷新进度', icon: Icons.sync, kind: FyButtonKind.ghost, busy: _busy, onPressed: () => _run(() => _service.refreshApplication(app.id), success: '已刷新审批进度')));
      buttons.add(FyButton('延长截止', icon: Icons.event, kind: FyButtonKind.ghost, busy: _busy, onPressed: _extend));
    }
    if (buttons.isEmpty) {
      return Text('当前状态无可执行操作。', style: FyType.text(12, color: c.dim));
    }
    return Wrap(spacing: 8, runSpacing: 8, children: buttons);
  }
}
