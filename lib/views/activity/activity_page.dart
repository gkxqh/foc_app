import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../models/event_model.dart';
import '../../providers/auth_provider.dart';
import '../../services/event_service.dart';
import '../../views/auth/login_page.dart';
import '../overhaul/overhaul_home_page.dart';
import 'number_page.dart';

/// 社团活动：进行中的招新/技术活动列表，支持报名与抽奖号查询。
class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key});

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  final EventService _eventService = EventService();

  List<EventModel> _events = [];
  bool _isLoading = true;
  bool _didInitialFetch = false;
  bool _wasLoggedIn = false;
  String? _loadError;
  String? _registeringEventId; // 正在提交报名的活动
  int _signupDoneTick = 0; // 报名成功计数：自增触发对应卡片的黄条穿过
  String? _signupDoneEventId; // 最近一次报名成功的活动，仅这张卡片播

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final loggedIn = context.watch<AuthProvider>().isLoggedIn;
    if (!_didInitialFetch) {
      _didInitialFetch = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fetchEvents();
      });
    } else if (loggedIn != _wasLoggedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fetchEvents();
      });
    }
    _wasLoggedIn = loggedIn;
  }

  Future<void> _fetchEvents() async {
    final auth = context.read<AuthProvider>();
    // 未登录时不发请求：401 会触发全局「登录已过期」登出提示
    if (!auth.isLoggedIn) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _events = [];
          _loadError = null;
        });
      }
      return;
    }
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final events = await _eventService.getEvents();
      if (!mounted) return;
      setState(() {
        _events = events;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = '活动加载失败，请检查网络后重试';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final needsLogin = !auth.isLoggedIn;

    return FyPage(
      en: 'EVENTS',
      title: '社团活动',
      body: RefreshIndicator(
        onRefresh: _fetchEvents,
        color: FyColors.of(context).accent,
        backgroundColor: FyColors.of(context).panel,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                // 大修活动入口常驻列表首位
                const _OverhaulEntry(),
                const SizedBox(height: 12),
                if (needsLogin) ...[
                  FyEmpty(
                    '登录后查看社团活动',
                    action: FyButton(
                      '去登录',
                      onPressed: () => pushFyPage(context, const LoginPage()),
                    ),
                  ),
                ] else if (_isLoading) ...[
                  const FySkeleton(height: 180),
                  const SizedBox(height: 12),
                  const FySkeleton(height: 180),
                  const SizedBox(height: 12),
                  const FySkeleton(height: 180),
                ] else if (_loadError != null)
                  FyEmpty(
                    _loadError!,
                    action: FyButton(
                      '重新加载',
                      kind: FyButtonKind.ghost,
                      icon: Icons.refresh,
                      onPressed: _fetchEvents,
                    ),
                  )
                else if (_events.isEmpty)
                  FyEmpty(
                    '近期暂无正在进行的招新或技术活动',
                    action: FyButton(
                      '重新加载',
                      kind: FyButtonKind.ghost,
                      icon: Icons.refresh,
                      onPressed: _fetchEvents,
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, box) {
                      // 宽屏两列卡片，窄屏单列
                      final columns = box.maxWidth >= 720 ? 2 : 1;
                      if (columns == 1) {
                        return Column(
                          children: [
                            for (var i = 0; i < _events.length; i++) ...[
                              FyCome(index: i, child: _eventCard(i)),
                              const SizedBox(height: 12),
                            ],
                          ],
                        );
                      }
                      final cardWidth =
                          (box.maxWidth - 12 * (columns - 1)) / columns;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (var i = 0; i < _events.length; i++)
                            SizedBox(
                              width: cardWidth,
                              child: FyCome(index: i, child: _eventCard(i)),
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _eventCard(int i) => _EventCard(
    event: _events[i],
    registering: _registeringEventId == _events[i].id.toString(),
    doneTick: _signupDoneEventId == _events[i].id.toString()
        ? _signupDoneTick
        : 0,
    onLucky: () => _checkLuckyNumber(_events[i]),
    onSignUp: () => _signUp(_events[i]),
  );

  /// 报名：未登录先弹窗引导；登录后打开报名面板收集信息并提交。
  Future<void> _signUp(EventModel event) async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      final ok = await showFyConfirm(
        context,
        en: 'SIGN UP',
        title: '请先登录',
        body: '参与社团活动报名需要先登录账号。',
        confirmText: '前往登录',
        cancelText: '取消',
      );
      if (ok && mounted) {
        await pushFyPage(context, const LoginPage());
        if (!mounted || !context.read<AuthProvider>().isLoggedIn) return;
      } else {
        return;
      }
    }
    final result = await showFySheet<_SignUpResult>(
      context,
      en: 'SIGN UP',
      title: '报名：${event.title}',
      children: const [_SignUpForm()],
    );
    if (result == null || !mounted) return;

    setState(() => _registeringEventId = event.id.toString());
    final ok = await _eventService.registerEvent(
      eventId: event.id,
      name: result.name,
      gender: result.gender,
      departments: result.departments,
      freeTimes: result.freeTimes,
    );
    if (!mounted) return;
    if (ok) {
      // 成功：先记下这张卡片并自增计数触发黄条穿过，toast 与刷新照旧。
      setState(() {
        _registeringEventId = null;
        _signupDoneEventId = event.id.toString();
        _signupDoneTick++;
      });
      showFyToast(context, '报名成功！', tone: FyTone.ok);
      _fetchEvents();
    } else {
      setState(() => _registeringEventId = null);
      showFyToast(context, '报名失败，请稍后重试', tone: FyTone.danger);
    }
  }

  /// 查询我的抽奖号并打开号码页。
  Future<void> _checkLuckyNumber(EventModel event) async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      final ok = await showFyConfirm(
        context,
        en: 'LUCKY',
        title: '请先登录',
        body: '查看抽奖号码需要先登录账号。',
        confirmText: '前往登录',
        cancelText: '取消',
      );
      if (ok && mounted) {
        await pushFyPage(context, const LoginPage());
        if (!mounted || !context.read<AuthProvider>().isLoggedIn) return;
      } else {
        return;
      }
    }
    final uid = context.read<AuthProvider>().user?.uid ?? '';
    if (uid.isEmpty) {
      if (mounted) {
        showFyToast(context, '用户信息未加载完成，请稍后重试', tone: FyTone.warn);
      }
      return;
    }
    final numModel = await _eventService.getLuckyNum(event.id, uid);
    if (!mounted) return;
    if (numModel == null || numModel.luckyNum.isEmpty) {
      showFyToast(context, '暂无您的抽奖号码或活动尚未开奖', tone: FyTone.warn);
      return;
    }
    await pushFyPage(
      context,
      NumberPage(luckyNum: numModel.luckyNum, isWinner: numModel.isWinner),
    );
  }
}

/// 大修活动入口面板。
class _OverhaulEntry extends StatelessWidget {
  const _OverhaulEntry();

  @override
  Widget build(BuildContext context) {
    return FyPanel(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FyEyebrow('OVERHAUL', slash: true),
                const SizedBox(height: 2),
                Text(
                  '飞扬大修',
                  style: FyType.disp(
                    16,
                    weight: 700,
                    color: FyColors.of(context).ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '线下集中维修活动',
                  style: FyType.text(
                    12,
                    color: FyColors.of(context).dim,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FyButton(
            '进入',
            kind: FyButtonKind.ghost,
            onPressed: () => pushFyPage(context, const OverhaulHomePage()),
          ),
        ],
      ),
    );
  }
}

/// 活动卡：海报、类型与状态、描述、报名时间、抽奖号与报名操作。
class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.registering,
    this.doneTick = 0,
    required this.onLucky,
    required this.onSignUp,
  });

  final EventModel event;
  final bool registering;
  final int doneTick;
  final VoidCallback onLucky;
  final VoidCallback onSignUp;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final canSignUp = event.status == 1 && !event.registered && !registering;
    final poster = event.poster;
    return FyPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (poster != null && poster.isNotEmpty) ...[
            ClipPath(
              clipper: const ShapeBorderClipper(
                shape: FyCutBorder(topRight: Fy.cut),
              ),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: CachedNetworkImage(
                  imageUrl: poster,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => Container(
                    color: c.panel2,
                    child: Icon(
                      Icons.image_not_supported_outlined,
                      color: c.dim,
                    ),
                  ),
                  placeholder: (context, url) =>
                      FyHatch(color: c.rule, alpha: 0.5),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (event.type != null && event.type!.isNotEmpty)
                FyTag(event.type!),
              FyTag(
                event.statusText,
                tone: event.status == 1 ? FyTone.accent : FyTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            event.title,
            style: FyType.disp(16, weight: 700, color: c.ink, height: 1.3),
          ),
          const SizedBox(height: 6),
          if (event.description.isNotEmpty)
            Text(
              event.description,
              style: FyType.text(13, color: c.ink2, height: 1.5),
            ),
          if (event.signupStartTime.isNotEmpty) ...[
            const SizedBox(height: 8),
            FyMono(
              '报名时间：${event.signupStartTime} ~ ${event.signupEndTime}',
              size: 11,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (event.isLucky)
                FyButton('我的抽奖号', kind: FyButtonKind.ghost, onPressed: onLucky),
              const Spacer(),
              FyButton(
                event.registered ? '已报名' : (event.status == 1 ? '立即报名' : '已结束'),
                busy: registering,
                doneTick: doneTick,
                doneLabel: '已报名',
                onPressed: canSignUp ? onSignUp : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 报名信息。
class _SignUpResult {
  const _SignUpResult(this.name, this.gender, this.departments, this.freeTimes);

  final String name;
  final String gender;
  final List<String> departments;
  final List<String> freeTimes;
}

/// 报名面板：姓名 + 性别 + 意向部门 + 空闲时段。
class _SignUpForm extends StatefulWidget {
  const _SignUpForm();

  @override
  State<_SignUpForm> createState() => _SignUpFormState();
}

class _SignUpFormState extends State<_SignUpForm> {
  final _nameController = TextEditingController();
  String _gender = '男';
  final List<String> _departments = [];
  final List<String> _freeTimes = [];

  static const _departmentOptions = ['维修部', '研发部', '行政部', '设计部', '流媒部'];
  static const _freeTimeOptions = [
    '08:00-10:00',
    '10:00-12:00',
    '14:00-16:00',
    '16:00-18:00',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FyField(controller: _nameController, label: '真实姓名', hint: '请输入姓名'),
        const SizedBox(height: 16),
        Text('性别', style: FyType.text(14, weight: 500, color: c.ink2)),
        const SizedBox(height: 8),
        FySegmented(
          options: const ['男', '女'],
          current: _gender == '男' ? 0 : 1,
          onChanged: (i) => setState(() => _gender = i == 0 ? '男' : '女'),
        ),
        const SizedBox(height: 16),
        _chipGroup('意向部门（可多选）：', _departmentOptions, _departments),
        _chipGroup('空闲面试/值班时段（可多选）：', _freeTimeOptions, _freeTimes),
        const SizedBox(height: 18),
        FyButton('确认报名', expand: true, onPressed: _submit),
      ],
    );
  }

  Widget _chipGroup(String label, List<String> options, List<String> selected) {
    final c = FyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: FyType.text(14, weight: 500, color: c.ink2)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options)
                FyChip(
                  option,
                  selected: selected.contains(option),
                  onTap: (_) => setState(() {
                    if (selected.contains(option)) {
                      selected.remove(option);
                    } else {
                      selected.add(option);
                    }
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showFyToast(context, '请填写姓名', tone: FyTone.danger);
      return;
    }
    if (_departments.isEmpty) {
      showFyToast(context, '请至少选择一个意向部门', tone: FyTone.danger);
      return;
    }
    Navigator.of(context).pop(
      _SignUpResult(name, _gender, List.of(_departments), List.of(_freeTimes)),
    );
  }
}
