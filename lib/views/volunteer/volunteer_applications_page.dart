import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../models/volunteer_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/volunteer_service.dart';
import 'volunteer_application_detail_page.dart';
import 'volunteer_application_form_page.dart';
import 'volunteer_common.dart';

/// 申请/审批列表：`mine=true` 为我的申请，`reviewQueue=true` 为待初审队列。
class VolunteerApplicationsPage extends StatefulWidget {
  const VolunteerApplicationsPage({
    super.key,
    this.mine = true,
    this.reviewQueue = false,
    this.initialStatus,
  });

  final bool mine;
  final bool reviewQueue;
  final String? initialStatus;

  @override
  State<VolunteerApplicationsPage> createState() =>
      _VolunteerApplicationsPageState();
}

class _VolunteerApplicationsPageState
    extends State<VolunteerApplicationsPage> {
  final _service = VolunteerService.instance;
  List<VolunteerApplication> _items = const [];
  bool _loading = true;
  String _error = '';
  String? _status;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _status = widget.reviewQueue ? 'REVIEW' : widget.initialStatus;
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
    final meRes = await _service.me();
    if (!mounted) return;
    if (!meRes.ok) {
      setState(() {
        _loading = false;
        _error = resultMessage(meRes, fallback: '加载账号信息失败');
      });
      return;
    }
    final res = await _service.applications(
      mine: widget.reviewQueue ? false : widget.mine,
      status: _status,
      pageSize: 50,
    );
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _loading = false;
        _error = resultMessage(res, fallback: '加载申请列表失败');
      });
      return;
    }
    var items = res.data!.items;
    if (widget.reviewQueue) {
      items = items.where((a) => a.canReview).toList(growable: false);
    }
    setState(() {
      _items = items;
      _total = widget.reviewQueue ? items.length : res.data!.total;
      _loading = false;
      _error = '';
    });
  }

  Future<void> _openCreate() async {
    final created = await pushFyPage<VolunteerApplication>(
      context,
      const VolunteerApplicationFormPage(),
    );
    if (created != null) {
      if (!mounted) return;
      await pushFyPage<void>(context, VolunteerApplicationDetailPage(id: created.id));
      if (mounted) await _load(quiet: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.reviewQueue ? '待初审' : '我的申请';
    final en = widget.reviewQueue ? 'REVIEW QUEUE' : 'APPLICATIONS';
    return FyPage(
      en: en,
      title: title,
      actions: widget.mine && !widget.reviewQueue
          ? [
              FyIconButton(
                icon: Icons.add,
                label: '新建申请',
                onTap: _openCreate,
              ),
            ]
          : const [],
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) {
      return const FyBody(
        children: [
          FySkeleton(height: 72),
          SizedBox(height: 10),
          FySkeleton(height: 72),
          SizedBox(height: 10),
          FySkeleton(height: 72),
        ],
      );
    }
    if (_error == 'need_login') {
      return volunteerNeedLogin(
        context,
        title: '请使用飞扬账号登录',
        subtitle: '旧版登录方式无法使用志愿积分申请与审批，请重新登录。',
        onLoggedIn: _load,
      );
    }
    if (_error.isNotEmpty) return volunteerError(_load, _error);

    final c = FyColors.of(context);
    return FyBody(
      onRefresh: () => _load(quiet: true),
      children: [
        if (!widget.reviewQueue) _statusFilter(c),
        const SizedBox(height: 10),
        if (_items.isEmpty)
          FyEmpty(
            widget.reviewQueue ? '暂无待初审记录' : '还没有申请记录',
            subtitle: widget.reviewQueue
                ? '仅显示范围内、待你初审的例会活动记录。'
                : '点击右上角「+」新建一条志愿积分申请。',
          )
        else ...[
          FyMono('共 $_total 条', size: 11, color: c.dim),
          const SizedBox(height: 8),
          for (final a in _items) ...[
            _row(a, c),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }

  Widget _statusFilter(FyColors c) {
    const options = [
      ('', '全部'),
      ('DRAFT', '草稿'),
      ('REVIEW', '待初审'),
      ('WAITING', '待推送'),
      ('PENDING', '审批中'),
      ('APPROVED', '已通过'),
      ('REJECTED', '已驳回'),
      ('CANCELED', '已撤回'),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final o in options)
          FyChip(
            o.$2,
            selected: (_status ?? '') == o.$1,
            onTap: (_) {
              setState(() => _status = o.$1.isEmpty ? null : o.$1);
              _load();
            },
          ),
      ],
    );
  }

  Widget _row(VolunteerApplication a, FyColors c) {
    final memberLabel = widget.mine
        ? (a.memberName.isEmpty ? '' : '${a.memberName} · ${a.department}')
        : '${a.memberName} · ${a.category}';
    return FyPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: FyPressRow(
        onTap: () async {
          await pushFyPage<void>(
            context,
            VolunteerApplicationDetailPage(id: a.id),
          );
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
                    a.activity.isEmpty ? '未填写事项' : a.activity,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: FyType.text(15, weight: 600, color: c.ink, height: 1.35),
                  ),
                ),
                const SizedBox(width: 8),
                FyTag(a.status.label, tone: statusTone(a.status)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      if (a.completedOn.isNotEmpty) a.completedOn,
                      if (memberLabel.isNotEmpty) memberLabel,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FyType.text(11.5, color: c.dim),
                  ),
                ),
                const SizedBox(width: 8),
                FyMono(
                  '${fmtSignedPoints(a.points)} 分',
                  size: 12,
                  weight: 600,
                  color: a.points < 0 ? c.danger : c.accentInk,
                ),
              ],
            ),
            if (a.reviewNote.isNotEmpty || a.lastError.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                a.reviewNote.isNotEmpty ? '意见：${a.reviewNote}' : '错误：${a.lastError}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: FyType.text(11.5, color: a.reviewNote.isNotEmpty ? c.dim : c.danger),
              ),
            ],
            if (widget.reviewQueue && a.canReview) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  FyButton(
                    '通过',
                    icon: Icons.check,
                    onPressed: () => _review(a, 'approve'),
                  ),
                  const SizedBox(width: 8),
                  FyButton(
                    '退回',
                    kind: FyButtonKind.danger,
                    onPressed: () => _review(a, 'reject'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _review(VolunteerApplication a, String action) async {
    if (a.eventId == null || a.eventId!.isEmpty) return;
    final ok = await reviewEventRowsDialog(
      context,
      eventId: a.eventId!,
      ids: [a.id],
      action: action,
    );
    if (ok && mounted) await _load(quiet: true);
  }
}
