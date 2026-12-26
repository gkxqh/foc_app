import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../models/volunteer_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/volunteer_service.dart';
import '../auth/login_page.dart';
import 'volunteer_applications_page.dart';
import 'volunteer_application_detail_page.dart';
import 'volunteer_application_form_page.dart';
import 'volunteer_events_page.dart';

/// 志愿积分（原生）：积分总览 + 分类积分 + 明细 + 快捷入口。
///
/// 直接复用 App 现有飞扬 `access_token`（`Authorization: Bearer`）调用门户
/// `/approval/api/portal/*`，不走 WebView/Cookie。写操作（申请、审批、材料上传、
/// 活动管理）由二期原生页面承载。
class VolunteerPage extends StatefulWidget {
  const VolunteerPage({super.key});

  @override
  State<VolunteerPage> createState() => _VolunteerPageState();
}

enum _VolunteerView { loading, ready, needLogin, unbound, disabled, error }

class _VolunteerPageState extends State<VolunteerPage> {
  final VolunteerService _service = VolunteerService.instance;

  _VolunteerView _view = _VolunteerView.loading;
  VolunteerMe? _me;
  VolunteerScores? _scores;
  String? _month;
  String _error = '';
  String _loginTitle = '请先登录飞扬账号';
  String _loginSubtitle = '登录后即可查看志愿积分与时长记录。';
  bool _switchingMonth = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _bindService(AuthProvider auth) {
    _service.bind(
      token: () => auth.authToken,
      refresh: () async {
        if (!auth.isJwtAccount) return false;
        try {
          return await auth.refreshAccessToken();
        } catch (_) {
          return false;
        }
      },
    );
  }

  Future<void> _load({bool showLoading = true}) async {
    final auth = context.read<AuthProvider>();
    _bindService(auth);
    if (showLoading && mounted) {
      setState(() => _view = _VolunteerView.loading);
    }

    final token = auth.authToken;
    if (!auth.isLoggedIn || token == null || token.isEmpty) {
      if (!mounted) return;
      setState(() {
        _view = _VolunteerView.needLogin;
        _loginTitle = '请先登录飞扬账号';
        _loginSubtitle = '登录后即可查看志愿积分与时长记录。';
      });
      return;
    }
    if (!auth.isJwtAccount) {
      if (!mounted) return;
      setState(() {
        _view = _VolunteerView.needLogin;
        _loginTitle = '请使用飞扬账号登录';
        _loginSubtitle = '志愿积分使用飞扬统一身份认证。当前为旧版登录方式，请重新登录后查看。';
      });
      return;
    }

    final results = await Future.wait([
      _service.me(),
      _service.scores(month: _month),
    ]);
    if (!mounted) return;
    final meRes = results[0] as VolunteerResult<VolunteerMe>;
    final scoreRes = results[1] as VolunteerResult<VolunteerScores>;

    for (final r in [meRes, scoreRes]) {
      if (!r.ok) {
        _showFailure(r);
        return;
      }
    }
    setState(() {
      _me = meRes.data;
      _scores = scoreRes.data;
      _month = scoreRes.data?.month;
      _view = _VolunteerView.ready;
      _error = '';
    });
  }

  void _showFailure(VolunteerResult<dynamic> r) {
    setState(() {
      switch (r.status) {
        case VolunteerStatus.unbound:
          _view = _VolunteerView.unbound;
          _error = r.message ?? '';
        case VolunteerStatus.accountDisabled:
          _view = _VolunteerView.disabled;
          _error = r.message ?? '';
        case VolunteerStatus.unauthorized:
          _view = _VolunteerView.needLogin;
          _loginTitle = '登录已过期';
          _loginSubtitle = (r.message ?? '').isEmpty
              ? '请重新登录飞扬账号后查看。'
              : '${r.message}。请重新登录后再试。';
        case VolunteerStatus.unavailable:
        case VolunteerStatus.error:
        case VolunteerStatus.ok:
          _view = _VolunteerView.error;
          _error = r.message ?? '加载失败，请稍后重试';
      }
    });
  }

  String _serverCurrentMonth(VolunteerScores s) {
    if (s.today.length >= 7) {
      final ym = s.today.substring(0, 7);
      if (RegExp(r'^\d{4}-\d{2}$').hasMatch(ym)) return ym;
    }
    final d = DateTime.now().toUtc().add(const Duration(hours: 8));
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
  }

  bool get _canNextMonth {
    final s = _scores;
    if (s == null || s.month.isEmpty) return false;
    return s.month.compareTo(_serverCurrentMonth(s)) < 0;
  }

  Future<void> _shiftMonth(int delta) async {
    final s = _scores;
    if (s == null || _switchingMonth) return;
    if (delta > 0 && !_canNextMonth) return;
    final parts = s.month.split('-');
    if (parts.length != 2) return;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (y == null || m == null) return;
    var ny = y;
    var nm = m + delta;
    if (nm < 1) {
      nm = 12;
      ny -= 1;
    } else if (nm > 12) {
      nm = 1;
      ny += 1;
    }
    final target =
        '${ny.toString().padLeft(4, '0')}-${nm.toString().padLeft(2, '0')}';
    setState(() => _switchingMonth = true);
    final res = await _service.scores(month: target);
    if (!mounted) return;
    setState(() => _switchingMonth = false);
    if (res.ok && res.data != null) {
      setState(() {
        _scores = res.data;
        _month = target;
      });
      return;
    }
    if (res.status == VolunteerStatus.unbound ||
        res.status == VolunteerStatus.accountDisabled ||
        res.status == VolunteerStatus.unauthorized) {
      _showFailure(res);
    } else {
      showFyToast(
        context,
        res.message ?? '加载失败，请稍后重试',
        tone: FyTone.warn,
      );
    }
  }

  // ─────────────────────────── 数字格式 ───────────────────────────

  static String _fmt(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    final s = v.toStringAsFixed(2);
    return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  static String _fmtSigned(double v) {
    if (v > 0) return '+${_fmt(v)}';
    return _fmt(v);
  }

  // ─────────────────────────── 页面 ───────────────────────────

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'VOLUNTEER POINTS',
      title: '志愿积分',
      body: switch (_view) {
        _VolunteerView.loading => _loadingBody(),
        _VolunteerView.needLogin => _needLoginBody(),
        _VolunteerView.unbound => _unboundBody(),
        _VolunteerView.disabled => _disabledBody(),
        _VolunteerView.error => _errorBody(),
        _VolunteerView.ready => _readyBody(),
      },
    );
  }

  Widget _loadingBody() => FyBody(
    children: const [
      FySkeleton(height: 160),
      SizedBox(height: 12),
      FySkeleton(height: 50),
      SizedBox(height: 12),
      FySkeleton(height: 190),
    ],
  );

  Widget _needLoginBody() => FyBody(
    children: [
      const SizedBox(height: 16),
      FyEmpty(
        _loginTitle,
        subtitle: _loginSubtitle,
        action: FyButton(
          '去登录',
          icon: Icons.login,
          onPressed: () async {
            await pushFyPage<void>(context, const LoginPage());
            if (mounted) await _load();
          },
        ),
      ),
    ],
  );

  Widget _unboundBody() => FyBody(
    onRefresh: () => _load(showLoading: false),
    children: [
      const SizedBox(height: 16),
      const FyEmpty(
        '飞扬账号尚未绑定志愿积分门户',
        subtitle: '请联系管理员将你的飞扬账号绑定到志愿积分门户账号（自助认领已下线）。',
      ),
      const SizedBox(height: 12),
      FyNotice(
        '管理员已完成绑定？点击此处刷新',
        onTap: () => _load(showLoading: false),
      ),
    ],
  );

  Widget _disabledBody() => FyBody(
    onRefresh: () => _load(showLoading: false),
    children: [
      const SizedBox(height: 16),
      FyEmpty(
        '志愿积分门户账号已停用',
        subtitle: _error.isEmpty ? '请联系门户管理员处理。' : _error,
      ),
    ],
  );

  Widget _errorBody() => FyBody(
    onRefresh: () => _load(showLoading: false),
    children: [
      const SizedBox(height: 16),
      FyEmpty(
        '积分加载失败',
        subtitle: _error.isEmpty ? '请检查网络后重试。' : _error,
        action: FyButton(
          '重试',
          icon: Icons.refresh,
          onPressed: () => _load(),
        ),
      ),
    ],
  );

  Widget _readyBody() {
    final scores = _scores;
    final me = _me;
    if (scores == null || me == null) return _loadingBody();
    final c = FyColors.of(context);
    final user = me.user;
    final contributions = [
      for (final item in scores.contributions)
        VolunteerRecord(
          date: item.date,
          title: item.activity.isEmpty ? '志愿活动' : item.activity,
          category: item.category,
          points: item.points,
        ),
    ];
    final adjustments = [
      for (final entry in scores.entries)
        VolunteerRecord(
          date: entry.effectiveOn,
          title: entry.reason.isEmpty ? entry.kindLabel : entry.reason,
          category: entry.category,
          points: entry.amount,
          tag: entry.kindLabel,
        ),
    ];
    final records = [...contributions, ...adjustments]
      ..sort((a, b) => b.date.compareTo(a.date));

    return FyBody(
      onRefresh: () => _load(showLoading: false),
      children: [
        _heroPanel(user, scores),
        const SizedBox(height: 12),
        _quickActions(me, scores),
        if (scores.pending > 0) ...[
          const SizedBox(height: 12),
          FyNotice(
            '有 ${scores.pending} 条志愿申请正在审批中，通过后计入积分。',
            tone: FyTone.info,
          ),
        ],
        const SizedBox(height: 12),
        _monthBar(scores, c),
        const SizedBox(height: 8),
        _categorySection(scores, c),
        const SizedBox(height: 8),
        _recordSection(records, scores, c),
      ],
    );
  }

  Widget _quickActions(VolunteerMe me, VolunteerScores scores) {
    final u = me.user;
    final roles = u.roles;
    final canReview = roles.admin || roles.reviewer.isNotEmpty;
    final canEvents =
        roles.admin ||
        roles.operator ||
        roles.statistician.isNotEmpty ||
        roles.reviewer.isNotEmpty ||
        roles.minister.isNotEmpty;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FyButton(
          '新建申请',
          icon: Icons.add,
          onPressed: () async {
            final created = await pushFyPage<VolunteerApplication>(
              context,
              const VolunteerApplicationFormPage(),
            );
            if (created != null && mounted) {
              await pushFyPage<void>(
                context,
                VolunteerApplicationDetailPage(id: created.id),
              );
              if (mounted) await _load(showLoading: false);
            }
          },
        ),
        FyButton(
          '我的申请',
          icon: Icons.fact_check_outlined,
          kind: FyButtonKind.ghost,
          onPressed: () async {
            await pushFyPage<void>(context, const VolunteerApplicationsPage());
            if (mounted) await _load(showLoading: false);
          },
        ),
        if (canReview)
          FyButton(
            '待我初审',
            icon: Icons.how_to_reg_outlined,
            kind: FyButtonKind.ghost,
            onPressed: () async {
              await pushFyPage<void>(
                context,
                const VolunteerApplicationsPage(reviewQueue: true),
              );
              if (mounted) await _load(showLoading: false);
            },
          ),
        if (canEvents)
          FyButton(
            '活动管理',
            icon: Icons.event_note_outlined,
            kind: FyButtonKind.ghost,
            onPressed: () async {
              await pushFyPage<void>(context, const VolunteerEventsPage());
              if (mounted) await _load(showLoading: false);
            },
          ),
      ],
    );
  }

  Widget _heroPanel(VolunteerUser user, VolunteerScores scores) {
    final c = FyColors.of(context);
    final roles = user.roles.labels;
    final meta = [
      if (user.studentNo.isNotEmpty) user.studentNo,
      if (user.department.isNotEmpty) user.department,
    ].join(' · ');
    return FyPanel(
      cut: true,
      accentEdge: true,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FyEyebrow('VOLUNTEER POINTS'),
          const SizedBox(height: 4),
          Text(
            user.name.isEmpty ? '志愿者' : user.name,
            style: FyType.disp(19, weight: 700, color: c.ink, height: 1.25),
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FyType.mono(11, color: c.dim),
            ),
          ],
          if (roles.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final role in roles) FyTag(role)],
            ),
          ],
          const SizedBox(height: 18),
          FyStat(_fmt(scores.total), '累计积分 TOTAL', accent: true),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: FyStat(_fmt(scores.semesterTotal), '本学期')),
              Expanded(child: FyStat(_fmt(scores.monthTotal), '本月积分')),
              Expanded(child: FyStat('${scores.pending}', '审批中')),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${scores.semesterLabel} · 已通过 ${scores.approvedCount} 次 · 活跃 ${scores.activeDays} 天',
            style: FyType.text(11.5, color: c.dim, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _monthBar(VolunteerScores scores, FyColors c) {
    return FyPanel(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          FyIconButton(
            icon: Icons.chevron_left,
            label: '上一月',
            onTap: _switchingMonth ? null : () => _shiftMonth(-1),
          ),
          Expanded(
            child: Center(
              child: _switchingMonth
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : FyMono(
                      '${scores.month} · 当月 ${_fmtSigned(scores.monthTotal)} 分',
                      size: 12,
                      color: c.ink2,
                    ),
            ),
          ),
          FyIconButton(
            icon: Icons.chevron_right,
            label: '下一月',
            onTap: _switchingMonth || !_canNextMonth
                ? null
                : () => _shiftMonth(1),
          ),
        ],
      ),
    );
  }

  Widget _categorySection(VolunteerScores scores, FyColors c) {
    final entries = scores.categories.entries.toList();
    var maxValue = 0.0;
    for (final e in entries) {
      if (e.value > maxValue) maxValue = e.value;
    }
    return FySection(
      en: 'BY CATEGORY',
      cn: '${scores.semesterLabel} 分类积分',
      trailing: FyMono('${_fmt(scores.semesterTotal)} 分', size: 11, color: c.dim),
      children: [
        FyPanel(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) Divider(height: 1, color: c.rule),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 76,
                        child: Text(
                          entries[i].key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: FyType.text(13, color: c.ink2),
                        ),
                      ),
                      Expanded(
                        child: ClipRect(
                          child: Container(
                            height: 6,
                            alignment: Alignment.centerLeft,
                            color: c.rule,
                            child: FractionallySizedBox(
                              widthFactor: maxValue <= 0
                                  ? 0
                                  : (entries[i].value / maxValue).clamp(0, 1),
                              child: ColoredBox(color: c.accent),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 46,
                        child: Text(
                          _fmt(entries[i].value),
                          textAlign: TextAlign.right,
                          style: FyType.mono(
                            13,
                            weight: 600,
                            color: entries[i].value > 0 ? c.ink : c.dim,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _recordSection(
    List<VolunteerRecord> records,
    VolunteerScores scores,
    FyColors c,
  ) {
    return FySection(
      en: 'RECORDS',
      cn: '积分明细',
      trailing: records.isEmpty
          ? null
          : FyMono('${records.length} 条', size: 11, color: c.dim),
      children: [
        if (records.isEmpty)
          const FyEmpty(
            '暂无积分记录',
            subtitle: '已通过的志愿申请与手工调整会显示在这里。',
          )
        else
          FyPanel(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
            child: Column(
              children: [
                for (var i = 0; i < records.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.rule),
                  _recordRow(records[i], c),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _recordRow(VolunteerRecord record, FyColors c) {
    final category = record.category == record.tag ? '' : record.category;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: FyMono(record.date, size: 11, color: c.dim),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.title,
                  style: FyType.text(
                    13.5,
                    weight: 500,
                    color: c.ink,
                    height: 1.35,
                  ),
                ),
                if (record.tag != null || category.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (record.tag != null) FyTag(record.tag!),
                      if (category.isNotEmpty)
                        Text(
                          category,
                          style: FyType.text(11.5, color: c.dim),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: FyMono(
              _fmtSigned(record.points),
              size: 14,
              weight: 600,
              color: record.points < 0 ? c.danger : c.accentInk,
            ),
          ),
        ],
      ),
    );
  }
}
