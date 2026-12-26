import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../models/volunteer_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/volunteer_service.dart';
import 'volunteer_common.dart';
import 'volunteer_event_detail_page.dart';

class VolunteerEventsPage extends StatefulWidget {
  const VolunteerEventsPage({super.key});

  @override
  State<VolunteerEventsPage> createState() => _VolunteerEventsPageState();
}

class _VolunteerEventsPageState extends State<VolunteerEventsPage> {
  final _service = VolunteerService.instance;
  VolunteerMe? _me;
  List<VolunteerEvent> _items = const [];
  bool _loading = true;
  String _error = '';
  int _total = 0;

  bool get _canCreate =>
      _me != null &&
      (_me!.user.roles.admin || _me!.user.roles.statistician.isNotEmpty);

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
    final meRes = await _service.me();
    if (!mounted) return;
    if (!meRes.ok) {
      setState(() {
        _loading = false;
        _error = resultMessage(meRes, fallback: '加载账号失败');
      });
      return;
    }
    _me = meRes.data;
    final res = await _service.events(pageSize: 50);
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _loading = false;
        _error = resultMessage(res, fallback: '加载活动列表失败');
      });
      return;
    }
    setState(() {
      _items = res.data!.items;
      _total = res.data!.total;
      _loading = false;
      _error = '';
    });
  }

  Future<void> _create() async {
    final me = _me;
    if (me == null) return;
    final isAdmin = me.user.roles.admin;
    final departments = isAdmin
        ? me.departments
        : me.departments
              .where((d) => me.user.roles.statistician.contains(d))
              .toList();
    if (departments.isEmpty) {
      volunteerToast(context, '当前账号没有可管理的部门', error: true);
      return;
    }
    final created = await showCreateEventDialog(context, departments);
    if (created != null && mounted) {
      await pushFyPage<void>(context, VolunteerEventDetailPage(id: created.event.id));
      if (mounted) await _load(quiet: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'EVENTS',
      title: '活动管理',
      actions: _canCreate
          ? [FyIconButton(icon: Icons.add, label: '新建活动', onTap: _create)]
          : const [],
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) {
      return const FyBody(children: [FySkeleton(height: 76), SizedBox(height: 10), FySkeleton(height: 76)]);
    }
    if (_error == 'need_login') return volunteerNeedLogin(context, onLoggedIn: _load);
    if (_error.isNotEmpty) return volunteerError(_load, _error);
    final c = FyColors.of(context);
    return FyBody(
      onRefresh: () => _load(quiet: true),
      children: [
        if (_items.isNotEmpty) ...[
          FyMono('共 $_total 个活动', size: 11, color: c.dim),
          const SizedBox(height: 8),
        ],
        if (_items.isEmpty)
          const FyEmpty('暂无活动', subtitle: '具备统计员权限的账号可新建活动并导入名单。')
        else
          for (final e in _items) ...[
            FyPanel(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: FyPressRow(
                onTap: () async {
                  await pushFyPage<void>(context, VolunteerEventDetailPage(id: e.id));
                  if (mounted) await _load(quiet: true);
                },
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(e.name, style: FyType.text(15, weight: 600, color: c.ink, height: 1.35)),
                        ),
                        const SizedBox(width: 8),
                        FyTag(e.typeLabel, tone: FyTone.info),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${e.department} · ${e.startsOn}${e.endsOn == e.startsOn ? '' : ' ~ ${e.endsOn}'}',
                            style: FyType.text(11.5, color: c.dim),
                          ),
                        ),
                        FyMono('${e.approved}/${e.count} 已通过', size: 11, color: c.dim),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

Future<VolunteerEventDetail?> showCreateEventDialog(
  BuildContext context,
  List<String> departments,
) async {
  final name = TextEditingController();
  final today = dateOnly(DateTime.now());
  final startsCtrl = TextEditingController(text: today);
  final endsCtrl = TextEditingController(text: today);
  var type = 'meeting';
  var dept = departments.first;
  var starts = today;
  var ends = today;

  final ok = await showFyDialog<bool>(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final c = FyColors.of(ctx);
        Future<void> pickDate({required bool start}) async {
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
          en: 'NEW EVENT',
          title: '新建活动',
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FyField(controller: name, label: '活动名称', maxLength: 200),
              const SizedBox(height: 12),
              FySelect(
                label: '活动类型',
                options: const ['meeting', 'repair', 'training', 'other'],
                value: type,
                onChanged: (v) => setState(() => type = v),
              ),
              const SizedBox(height: 6),
              Text('meeting 例会 · repair 大修 · training 培训 · other 其他', style: FyType.text(11, color: c.dim)),
              const SizedBox(height: 12),
              FySelect(
                label: '业务部门',
                options: departments,
                value: dept,
                onChanged: (v) => setState(() => dept = v),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FyPressRow(
                      onTap: () => pickDate(start: true),
                      padding: EdgeInsets.zero,
                      child: FyField(controller: startsCtrl, enabled: false, label: '开始日期'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FyPressRow(
                      onTap: () => pickDate(start: false),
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
            FyButton('创建', onPressed: () {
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
  if (ok != true || !context.mounted) return null;
  final res = await VolunteerService.instance.createEvent(
    name: n,
    type: type,
    department: dept,
    startsOn: starts,
    endsOn: ends,
  );
  if (!context.mounted) return null;
  if (!res.ok) {
    volunteerToast(context, resultMessage(res), error: true);
    return null;
  }
  volunteerToast(context, '活动已创建');
  return res.data;
}
