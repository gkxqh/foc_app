import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../models/volunteer_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/volunteer_service.dart';
import 'volunteer_application_detail_page.dart';
import 'volunteer_common.dart';

class VolunteerEventDetailPage extends StatefulWidget {
  const VolunteerEventDetailPage({super.key, required this.id});

  final String id;

  @override
  State<VolunteerEventDetailPage> createState() =>
      _VolunteerEventDetailPageState();
}

class _VolunteerEventDetailPageState extends State<VolunteerEventDetailPage> {
  final _service = VolunteerService.instance;
  VolunteerMe? _me;
  VolunteerEventDetail? _detail;
  bool _loading = true;
  bool _busy = false;
  String _error = '';

  bool get _canManage {
    final me = _me;
    final detail = _detail;
    if (me == null || detail == null) return false;
    return me.user.roles.admin ||
        me.user.roles.statistician.contains(detail.event.department);
  }

  @override
  void initState() {
    super.initState();
    _load();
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
    final results = await Future.wait([
      _service.me(),
      _service.event(widget.id),
    ]);
    if (!mounted) return;
    final meRes = results[0] as VolunteerResult<VolunteerMe>;
    final evRes = results[1] as VolunteerResult<VolunteerEventDetail>;
    if (!meRes.ok) {
      setState(() {
        _loading = false;
        _error = resultMessage(meRes, fallback: '加载账号失败');
      });
      return;
    }
    if (!evRes.ok) {
      setState(() {
        _loading = false;
        _error = resultMessage(evRes, fallback: '加载活动失败');
      });
      return;
    }
    setState(() {
      _me = meRes.data;
      _detail = evRes.data;
      _loading = false;
      _error = '';
    });
  }

  Future<void> _editEvent() async {
    final detail = _detail;
    if (detail == null || _busy) return;
    final name = TextEditingController(text: detail.event.name);
    var starts = detail.event.startsOn;
    var ends = detail.event.endsOn;
    final startsCtrl = TextEditingController(text: starts);
    final endsCtrl = TextEditingController(text: ends);
    final ok = await showFyDialog<bool>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          Future<void> pick({required bool start}) async {
            final picked = await showFyDatePicker(
              ctx,
              initial: DateTime.tryParse(start ? starts : ends) ?? DateTime.now(),
              first: DateTime(2020, 1, 1),
              last: DateTime.now().add(const Duration(days: 366)),
            );
            if (picked != null) {
              setState(() {
                if (start) {
                  starts = dateOnly(picked);
                  startsCtrl.text = starts;
                  if (ends.compareTo(starts) < 0) {
                    ends = starts;
                    endsCtrl.text = ends;
                  }
                } else {
                  ends = dateOnly(picked);
                  endsCtrl.text = ends;
                }
              });
            }
          }

          return FyDialog(
            en: 'EDIT EVENT',
            title: '编辑活动信息',
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FyField(controller: name, label: '活动名称', maxLength: 200),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FyPressRow(
                        onTap: () => pick(start: true),
                        padding: EdgeInsets.zero,
                        child: FyField(controller: startsCtrl, enabled: false, label: '开始日期'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FyPressRow(
                        onTap: () => pick(start: false),
                        padding: EdgeInsets.zero,
                        child: FyField(controller: endsCtrl, enabled: false, label: '结束日期'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              FyButton('取消', kind: FyButtonKind.ghost, onPressed: () => Navigator.of(ctx).pop(false)),
              FyButton('保存', onPressed: () {
                if (name.text.trim().isEmpty) {
                  showFyToast(ctx, '请填写活动名称', tone: FyTone.warn);
                  return;
                }
                Navigator.of(ctx).pop(true);
              }),
            ],
          );
        },
      ),
    );
    final n = name.text.trim();
    name.dispose();
    startsCtrl.dispose();
    endsCtrl.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final res = await _service.updateEvent(widget.id, name: n, startsOn: starts, endsOn: ends);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) {
      volunteerToast(context, resultMessage(res), error: true);
      return;
    }
    volunteerToast(context, '活动信息已保存');
    await _load(quiet: true);
  }

  Future<void> _addRow() async {
    final detail = _detail;
    final me = _me;
    if (detail == null || me == null || _busy) return;
    final event = detail.event;
    final studentNo = TextEditingController();
    final sessions = TextEditingController(text: '1');
    final repairs = TextEditingController(text: '0');
    final points = TextEditingController();
    final basis = TextEditingController();
    var identity = 'audience';
    var position = 'basic';
    var category = me.categories.isNotEmpty ? me.categories.first : '活动参与';

    final ok = await showFyDialog<bool>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final c = FyColors.of(ctx);
          return FyDialog(
            en: 'ADD ROW',
            title: '添加活动记录',
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${event.name} · ${event.department} · ${event.endsOn}',
                  style: FyType.text(12, color: c.dim, height: 1.4),
                ),
                const SizedBox(height: 10),
                FyField(
                  controller: studentNo,
                  label: '成员学号',
                  hint: '填写门户成员学号',
                  keyboardType: TextInputType.text,
                ),
                const SizedBox(height: 12),
                if (event.type == 'repair') ...[
                  Row(
                    children: [
                      Expanded(
                        child: FyField(
                          controller: sessions,
                          label: '场次',
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FyField(
                          controller: repairs,
                          label: '修机台数',
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('分值按 4×场次 + 修机台数 自动计算。', style: FyType.text(11, color: c.dim)),
                ] else if (event.type == 'meeting') ...[
                  FySelect(
                    label: '参与身份',
                    options: const ['audience', 'speaker'],
                    value: identity,
                    onChanged: (v) => setState(() => identity = v),
                  ),
                  const SizedBox(height: 12),
                  FySelect(
                    label: '参与岗位',
                    options: const ['basic', 'management'],
                    value: position,
                    onChanged: (v) => setState(() => position = v),
                  ),
                  const SizedBox(height: 6),
                  Text('audience 听众 2 分 · speaker 主讲人 5 分；basic 普通 · management 管理岗位。', style: FyType.text(11, color: c.dim)),
                ] else ...[
                  FySelect(
                    label: '贡献类别',
                    options: me.categories,
                    value: category,
                    onChanged: (v) => setState(() => category = v),
                  ),
                  const SizedBox(height: 12),
                  FyField(
                    controller: points,
                    label: '申请分数',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: 12),
                  FyField(
                    controller: basis,
                    label: '计分依据',
                    maxLines: 3,
                    maxLength: 3000,
                  ),
                ],
              ],
            ),
            actions: [
              FyButton('取消', kind: FyButtonKind.ghost, onPressed: () => Navigator.of(ctx).pop(false)),
              FyButton('添加', onPressed: () {
                if (studentNo.text.trim().isEmpty) {
                  showFyToast(ctx, '请填写成员学号', tone: FyTone.warn);
                  return;
                }
                Navigator.of(ctx).pop(true);
              }),
            ],
          );
        },
      ),
    );
    final row = <String, dynamic>{'studentNo': studentNo.text.trim()};
    if (event.type == 'repair') {
      row['metrics'] = {
        'sessions': int.tryParse(sessions.text.trim()) ?? 1,
        'repairs': int.tryParse(repairs.text.trim()) ?? 0,
      };
    } else if (event.type == 'meeting') {
      row['metrics'] = {'identity': identity, 'position': position};
    } else {
      row['category'] = category;
      row['points'] = double.tryParse(points.text.trim()) ?? 0;
      row['basis'] = basis.text.trim();
    }
    for (final c in [studentNo, sessions, repairs, points, basis]) {
      c.dispose();
    }
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final res = await _service.addEventRow(widget.id, row);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) {
      volunteerToast(context, resultMessage(res), error: true);
      return;
    }
    volunteerToast(context, '已添加 ${res.data?.length ?? 0} 条记录');
    await _load(quiet: true);
  }

  Future<void> _uploadFile() async {
    if (_busy) return;
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1800, imageQuality: 85);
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
      name = '${name.isEmpty ? 'event' : name}.jpg';
    }
    setState(() => _busy = true);
    final res = await _service.uploadEventFile(widget.id, name: name, bytes: bytes);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) {
      volunteerToast(context, resultMessage(res), error: true);
      return;
    }
    volunteerToast(context, '活动材料已上传');
    await _load(quiet: true);
  }

  Future<void> _deleteFile(VolunteerFileItem f) async {
    if (_busy) return;
    final ok = await volunteerConfirm(
      context,
      title: '删除活动材料',
      message: '确认删除「${f.name}」？所有使用该活动的记录将不再包含此公共材料。',
      confirmLabel: '删除',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final res = await _service.deleteEventFile(widget.id, f.id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) {
      volunteerToast(context, resultMessage(res), error: true);
      return;
    }
    volunteerToast(context, '已删除');
    await _load(quiet: true);
  }

  Future<void> _submitRows(List<String> ids, {String? label}) async {
    if (_busy || ids.isEmpty) return;
    final ok = await volunteerConfirm(
      context,
      title: label ?? '提交活动记录',
      message: '确认提交 ${ids.length} 条草稿记录？提交后进入审批流程。',
      confirmLabel: '提交',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final res = await _service.submitEventRows(widget.id, ids);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) {
      volunteerToast(context, resultMessage(res), error: true);
      return;
    }
    final results = res.data ?? const [];
    final failed = results.where((r) => !r.ok).toList();
    if (failed.isEmpty) {
      volunteerToast(context, '已提交 ${results.length} 条');
    } else {
      volunteerToast(context, '成功 ${results.length - failed.length} 条，失败 ${failed.length} 条：${failed.first.error}', error: true);
    }
    await _load(quiet: true);
  }

  Future<void> _review(VolunteerApplication a, String action) async {
    final changed = await reviewEventRowsDialog(
      context,
      eventId: widget.id,
      ids: [a.id],
      action: action,
    );
    if (changed && mounted) await _load(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'EVENT',
      title: '活动详情',
      body: _loading
          ? const FyBody(children: [FySkeleton(height: 180), SizedBox(height: 12), FySkeleton(height: 200)])
          : _error == 'need_login'
          ? volunteerNeedLogin(context, onLoggedIn: _load)
          : _error.isNotEmpty
          ? volunteerError(_load, _error)
          : _content(),
    );
  }

  Widget _content() {
    final detail = _detail!;
    final event = detail.event;
    final c = FyColors.of(context);
    final apps = detail.applications.items;
    final drafts = apps.where((a) => a.isDraft).toList();
    final reviewable = apps.where((a) => a.canReview).toList();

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
                    child: Text(event.name, style: FyType.disp(18, weight: 700, color: c.ink, height: 1.3)),
                  ),
                  const SizedBox(width: 8),
                  FyTag(event.typeLabel, tone: FyTone.info),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${event.department} · ${event.startsOn}${event.endsOn == event.startsOn ? '' : ' ~ ${event.endsOn}'}',
                style: FyType.mono(11.5, color: c.dim),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: FyStat('${event.count}', '名单总数')),
                  Expanded(child: FyStat('${event.approved}', '已通过')),
                  Expanded(child: FyStat('${drafts.length}', '草稿')),
                  Expanded(child: FyStat('${reviewable.length}', '待初审')),
                ],
              ),
              if (_canManage) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FyButton('编辑活动', icon: Icons.edit_outlined, kind: FyButtonKind.ghost, busy: _busy, onPressed: _editEvent),
                    FyButton('添加记录', icon: Icons.person_add_alt, busy: _busy, onPressed: _addRow),
                    if (drafts.isNotEmpty)
                      FyButton(
                        '提交全部草稿',
                        icon: Icons.send_outlined,
                        busy: _busy,
                        onPressed: () => _submitRows(drafts.map((e) => e.id).toList(), label: '提交全部草稿'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        FySection(
          en: 'EVENT FILES',
          cn: '活动公共材料',
          trailing: _canManage
              ? FyButton('上传图片', icon: Icons.upload, kind: FyButtonKind.ghost, busy: _busy, onPressed: _uploadFile)
              : null,
          children: [
            if (detail.files.isEmpty)
              FyPanel(
                padding: const EdgeInsets.all(14),
                child: Text('暂无活动公共材料。', style: FyType.text(12.5, color: c.dim)),
              )
            else
              FyPanel(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  children: [
                    for (final f in detail.files)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Icon(Icons.attach_file, size: 17, color: c.dim),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: FyType.text(13, color: c.ink2)),
                            ),
                            FyMono(f.sizeLabel, size: 10.5, color: c.dim),
                            if (_canManage)
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: FyIconButton(
                                  icon: Icons.delete_outline,
                                  label: '删除活动材料',
                                  size: 18,
                                  onTap: _busy ? null : () => _deleteFile(f),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        FySection(
          en: 'ROWS',
          cn: '活动名单',
          trailing: apps.isEmpty ? null : FyMono('${apps.length} 条', size: 11, color: c.dim),
          children: [
            if (apps.isEmpty)
              const FyEmpty('暂无名单记录', subtitle: '具备统计员权限的账号可添加记录。')
            else
              for (final a in apps) ...[
                FyPanel(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: FyPressRow(
                    onTap: () async {
                      await pushFyPage<void>(context, VolunteerApplicationDetailPage(id: a.id));
                      if (mounted) await _load(quiet: true);
                    },
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${a.memberName} · ${a.category}',
                                style: FyType.text(14.5, weight: 600, color: c.ink),
                              ),
                            ),
                            FyTag(a.status.label, tone: statusTone(a.status)),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                [
                                  if (a.memberStudentNo.isNotEmpty) a.memberStudentNo,
                                  if (a.completedOn.isNotEmpty) a.completedOn,
                                ].join(' · '),
                                style: FyType.text(11.5, color: c.dim),
                              ),
                            ),
                            FyMono('${fmtSignedPoints(a.points)} 分', size: 12, weight: 600, color: a.points < 0 ? c.danger : c.accentInk),
                          ],
                        ),
                        if (a.reviewNote.isNotEmpty || a.lastError.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            a.reviewNote.isNotEmpty ? '意见：${a.reviewNote}' : '错误：${a.lastError}',
                            style: FyType.text(11.5, color: a.reviewNote.isNotEmpty ? c.dim : c.danger),
                          ),
                        ],
                        if (a.canReview || (a.isDraft && _canManage)) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (a.isDraft && _canManage)
                                FyButton(
                                  '提交',
                                  icon: Icons.send_outlined,
                                  kind: FyButtonKind.ghost,
                                  busy: _busy,
                                  onPressed: () => _submitRows([a.id]),
                                ),
                              if (a.canReview) ...[
                                FyButton('通过', icon: Icons.check, busy: _busy, onPressed: () => _review(a, 'approve')),
                                FyButton('退回', kind: FyButtonKind.danger, busy: _busy, onPressed: () => _review(a, 'reject')),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}
