import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../common/responsive_center.dart';

import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/event_model.dart';
import '../../providers/auth_provider.dart';
import '../../services/event_service.dart';
import '../auth/login_page.dart';
import '../common/app_snackbar.dart';
import '../common/empty_state.dart';
import '../common/skeleton_list.dart';
import '../common/staggered_in.dart';
import '../overhaul/overhaul_home_page.dart';
import '../overhaul/widgets/overhaul_entry_card.dart';
import 'number_page.dart';

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key});

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  final EventService _eventService = EventService();
  List<EventModel> _events = [];
  bool _isLoading = true;
  bool _wasLoggedIn = false;
  bool _didInitialFetch = false;
  String? _loadError; // 非空表示本次加载失败，需与“确实没有活动”的空态区分
  bool _needsLogin = false; // 未登录：活动列表接口需要登录态，显示引导而非错误
  int? _registeringEventId; // 正在提交报名的活动 id，防止重复提交

  final List<String> _departmentList = ["维修部", "研发部", "行政部", "设计部", "流媒部"];
  final List<String> _freeTimeList = [
    '08:00-10:00',
    '10:00-12:00',
    '14:00-16:00',
    '16:00-18:00',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isLoggedIn = context.watch<AuthProvider>().isLoggedIn;
    if (!_didInitialFetch) {
      // 首次进入拉取一次（原 initState + didChangeDependencies 双入口会重复请求）
      _didInitialFetch = true;
      _wasLoggedIn = isLoggedIn;
      _fetchEvents();
    } else if (isLoggedIn != _wasLoggedIn) {
      _wasLoggedIn = isLoggedIn;
      _fetchEvents();
    }
  }

  Future<void> _fetchEvents() async {
    // 活动列表接口要求登录态：未登录直接显示引导，不发必然 401 的请求
    // （401 会触发全局“登录已过期”清理与提示，此处静默降级为引导页）
    if (!context.read<AuthProvider>().isLoggedIn) {
      if (!mounted) return;
      setState(() {
        _needsLogin = true;
        _events = [];
        _loadError = null;
        _isLoading = false;
      });
      return;
    }
    setState(() {
      _needsLogin = false;
      _isLoading = true;
      _loadError = null;
    });
    try {
      final list = await _eventService.getEvents();
      if (!mounted) return;
      setState(() {
        _events = list;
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

  void _promptLogin(String action) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('请先登录'),
        content: Text('参与社团活动$action需要先登录账号。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoginPage()),
              );
            },
            child: const Text('前往登录'),
          ),
        ],
      ),
    );
  }

  void _showSignUpDialog(EventModel event) {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      _promptLogin('报名');
      return;
    }

    showDialog<_SignUpResult>(
      context: context,
      builder: (ctx) => _SignUpDialog(
        eventTitle: event.title,
        departmentList: _departmentList,
        freeTimeList: _freeTimeList,
      ),
    ).then((result) async {
      if (result == null || !mounted) return;
      setState(() => _registeringEventId = event.id);
      final ok = await _eventService.registerEvent(
        eventId: event.id,
        name: result.name,
        gender: result.gender,
        departments: result.departments,
        freeTimes: result.freeTimes,
      );
      if (!mounted) return;
      setState(() => _registeringEventId = null);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(ok ? '报名成功！' : '报名失败，请稍后重试')));
      // 成功后重新拉取列表，让"已报名"状态与按钮可用性与服务端保持同步
      if (ok) {
        _fetchEvents();
      }
    });
  }

  void _checkLuckyNumber(EventModel event) async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      _promptLogin('查看抽奖号码');
      return;
    }
    final uid = auth.user?.uid ?? '';
    if (uid.isEmpty) {
      showAppSnackBar(context, '用户信息未加载完成，请稍后重试', type: SnackBarType.error);
      return;
    }

    final numModel = await _eventService.getLuckyNum(event.id, uid);
    if (!mounted) return;
    if (numModel != null && numModel.luckyNum.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NumberPage(
            luckyNum: numModel.luckyNum,
            isWinner: numModel.isWinner,
          ),
        ),
      );
    } else {
      showAppSnackBar(context, '暂无您的抽奖号码或活动尚未开奖', type: SnackBarType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('社团活动'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: '刷新活动',
            onPressed: _fetchEvents,
          ),
        ],
      ),
      body: ResponsiveCenter(
        child: RefreshIndicator(
          onRefresh: _fetchEvents,
          // 与首页/历史工单统一：加载占位用骨架屏而非全屏转圈
          child: _needsLogin
              ? ListView(
                  children: [
                    const SizedBox(height: 80),
                    EmptyState(
                      icon: Icons.lock_person_rounded,
                      image: 'assets/illustrations/fy_q.png',
                      title: '登录后查看社团活动',
                      minHeight: 240,
                      action: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const LoginPage()),
                          );
                          // 返回后 didChangeDependencies 检测登录态变化会自动重拉
                        },
                        icon: const Icon(Icons.login_rounded),
                        label: const Text('去登录'),
                      ),
                    ),
                    // 首页同款大修入口卡：放在「去登录」按钮下方
                    const SizedBox(height: AppSpacing.xxxl),
                    OverhaulEntryCard(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const OverhaulHomePage(),
                          ),
                        );
                      },
                    ),
                  ],
                )
              : _isLoading
              ? const SkeletonList(
                  variant: SkeletonVariant.activity,
                  itemCount: 3,
                )
              : _loadError != null
              ? ListView(
                  children: [
                    const SizedBox(height: 80),
                    EmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: _loadError!,
                      minHeight: 240,
                      action: OutlinedButton.icon(
                        onPressed: _fetchEvents,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('重新加载'),
                      ),
                    ),
                  ],
                )
              : _events.isEmpty
              ? ListView(
                  children: [
                    // 飞扬大修活动入口（活动空窗期对持凭据用户自动隐藏）
                    OverhaulEntryCard(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const OverhaulHomePage(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 80),
                    EmptyState(
                      icon: Icons.event_busy_outlined,
                      image: 'assets/illustrations/fy_q.png',
                      title: '近期暂无正在进行的招新或技术活动',
                      minHeight: 240,
                      action: OutlinedButton.icon(
                        onPressed: _fetchEvents,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('重新加载'),
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  itemCount: _events.length + 1,
                  itemBuilder: (ctx, i) {
                    // 列表首位插入飞扬大修活动入口
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                        child: OverhaulEntryCard(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const OverhaulHomePage(),
                              ),
                            );
                          },
                        ),
                      );
                    }
                    final event = _events[i - 1];
                    final isSignUp = event.status == 1; // 报名进行中

                    return StaggeredIn(
                      index: i,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (event.poster != null &&
                                event.poster!.isNotEmpty)
                              // 海报缓存到本地：回退重进不再重复下载。
                              // 固定高在宽屏（折叠屏展开）会被 cover 裁成极端横条，
                              // 改为 16:9 随卡片宽度伸缩
                              AspectRatio(
                                aspectRatio: 16 / 9,
                                child: CachedNetworkImage(
                                  imageUrl: event.poster!,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  placeholder: (context, url) => Container(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest,
                                    child: const Center(
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                  // 海报加载失败用主题化占位填满，避免残留空白
                                  errorWidget: (context, url, error) =>
                                      Container(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .surfaceContainerHighest,
                                        child: Icon(
                                          Icons.image_not_supported_outlined,
                                          size: 40,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.all(AppSpacing.lg),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (event.type != null &&
                                          event.type!.isNotEmpty) ...[
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.primaryBlue
                                                .withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.badge,
                                            ),
                                          ),
                                          child: Text(
                                            event.type!,
                                            style: AppText.micro.copyWith(
                                              color: AppTheme.primaryBlue,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                      ],
                                      Expanded(
                                        child: Text(
                                          event.title,
                                          style: AppText.titleLg,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppSpacing.sm,
                                          vertical: AppSpacing.xs,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSignUp
                                              ? AppTheme.accentColor.withValues(
                                                  alpha: 0.15,
                                                )
                                              : Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant
                                                    .withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          event.statusText,
                                          style: AppText.captionSm.copyWith(
                                            color: isSignUp
                                                ? AppTheme.accentColor
                                                : Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    event.description,
                                    style: AppText.caption.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  if (event.signupStartTime.isNotEmpty)
                                    Text(
                                      '报名时间：${event.signupStartTime} ~ ${event.signupEndTime}',
                                      style: AppText.micro.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  const SizedBox(height: AppSpacing.lg),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: Wrap(
                                      alignment: WrapAlignment.end,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        if (event.isLucky)
                                          OutlinedButton.icon(
                                            onPressed: () =>
                                                _checkLuckyNumber(event),
                                            icon: const Icon(
                                              Icons
                                                  .confirmation_number_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('我的抽奖号'),
                                          ),
                                        ElevatedButton(
                                          onPressed:
                                              (isSignUp &&
                                                  !event.registered &&
                                                  _registeringEventId !=
                                                      event.id)
                                              ? () => _showSignUpDialog(event)
                                              : null,
                                          child: _registeringEventId == event.id
                                              ? const SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                              : Text(
                                                  event.registered
                                                      ? '已报名'
                                                      : '立即报名',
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
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _SignUpResult {
  final String name;
  final String gender;
  final List<String> departments;
  final List<String> freeTimes;

  const _SignUpResult({
    required this.name,
    required this.gender,
    required this.departments,
    required this.freeTimes,
  });
}

// 独立的报名弹窗组件：controller 由 State 持有并在 dispose 中释放，避免每次打开弹窗泄漏
class _SignUpDialog extends StatefulWidget {
  final String eventTitle;
  final List<String> departmentList;
  final List<String> freeTimeList;

  const _SignUpDialog({
    required this.eventTitle,
    required this.departmentList,
    required this.freeTimeList,
  });

  @override
  State<_SignUpDialog> createState() => _SignUpDialogState();
}

class _SignUpDialogState extends State<_SignUpDialog> {
  final _nameController = TextEditingController();
  String _gender = '男';
  final Set<String> _selectedDepts = {};
  final Set<String> _selectedTimes = {};

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('报名：${widget.eventTitle}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: '真实姓名',
                hintText: '请输入姓名',
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            // SegmentedButton 有固有最小宽，文字放大档位下允许折行防溢出
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                const Text('性别：'),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: '男', label: Text('男')),
                    ButtonSegment(value: '女', label: Text('女')),
                  ],
                  selected: {_gender},
                  onSelectionChanged: (set) =>
                      setState(() => _gender = set.first),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              '意向部门（可多选）：',
              style: AppText.caption.copyWith(fontWeight: FontWeight.bold),
            ),
            Wrap(
              spacing: 6,
              children: widget.departmentList.map((dept) {
                final isChecked = _selectedDepts.contains(dept);
                return FilterChip(
                  label: Text(dept),
                  selected: isChecked,
                  onSelected: (v) {
                    setState(() {
                      if (v) {
                        _selectedDepts.add(dept);
                      } else {
                        _selectedDepts.remove(dept);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              '空闲面试/值班时段（可多选）：',
              style: AppText.caption.copyWith(fontWeight: FontWeight.bold),
            ),
            Wrap(
              spacing: 6,
              children: widget.freeTimeList.map((time) {
                final isChecked = _selectedTimes.contains(time);
                return FilterChip(
                  label: Text(time),
                  selected: isChecked,
                  onSelected: (v) {
                    setState(() {
                      if (v) {
                        _selectedTimes.add(time);
                      } else {
                        _selectedTimes.remove(time);
                      }
                    });
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        ElevatedButton(
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) {
              showAppSnackBar(context, '请填写姓名', type: SnackBarType.error);
              return;
            }
            if (_selectedDepts.isEmpty) {
              showAppSnackBar(context, '请至少选择一个意向部门', type: SnackBarType.error);
              return;
            }
            Navigator.pop(
              context,
              _SignUpResult(
                name: name,
                gender: _gender,
                departments: _selectedDepts.toList(),
                freeTimes: _selectedTimes.toList(),
              ),
            );
          },
          child: const Text('确认报名'),
        ),
      ],
    );
  }
}
