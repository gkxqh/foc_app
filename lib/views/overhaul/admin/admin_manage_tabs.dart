import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/overhaul/overhaul_directory.dart';
import '../../../services/overhaul_api_service.dart';
import '../../common/app_snackbar.dart';
import '../../common/confirm_dialog.dart';
import '../../common/empty_state.dart';

/// 打开本地文件（CSV 导出预览），失败仅返回 false 交由上层提示
Future<bool> openOverhaulFile(String path) async {
  try {
    final result = await OpenFilex.open(path);
    return result.type == ResultType.done;
  } catch (_) {
    return false;
  }
}

/// 统计 Tab：技术员接单量排行 + 志愿时长，支持 CSV 导出。
class AdminStatsTab extends StatefulWidget {
  const AdminStatsTab({super.key});

  @override
  State<AdminStatsTab> createState() => _AdminStatsTabState();
}

class _AdminStatsTabState extends State<AdminStatsTab> {
  final _api = OverhaulApiService();
  OverhaulTechStats? _stats;
  bool _loading = true;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _api.techStats();
    if (!mounted) return;
    setState(() {
      _stats = res.success ? res.data : null;
      _loading = false;
    });
    if (!res.success) {
      showAppSnackBar(context, res.message ?? '统计加载失败',
          type: SnackBarType.error);
    }
  }

  Future<void> _exportCsv() async {
    final rows = _stats?.rows ?? const [];
    if (rows.isEmpty) {
      showAppSnackBar(context, '没有可导出的统计数据', type: SnackBarType.warning);
      return;
    }
    setState(() => _exporting = true);
    String esc(String text) => RegExp(r'[",\n\r]').hasMatch(text)
        ? '"${text.replaceAll('"', '""')}"'
        : text;
    try {
      final header = ['排名', 'ID', '技术员昵称', '校区', '手机号', '接单量', '志愿时长（h）'];
      final lines = <String>[
        header.join(','),
        ...rows.map(
          (r) => [
            '${r.rank}',
            '${r.id}',
            esc(r.nickname),
            esc(r.campus),
            esc(r.phone),
            '${r.orderCount}',
            esc(r.hours),
          ].join(','),
        ),
      ];
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/飞大修接单统计-${DateTime.now().toIso8601String().substring(0, 10)}.csv',
      );
      // UTF-8 BOM 保证 Excel 打开中文不乱码（必须经 utf8 编码，直接用
      // codeUnits 会把中文截断成坏字节）
      await file.writeAsBytes(
        [0xEF, 0xBB, 0xBF, ...utf8.encode(lines.join('\r\n'))],
      );
      if (!mounted) return;
      final opened = await openOverhaulFile(file.path);
      if (!mounted) return;
      showAppSnackBar(
        context,
        opened ? '已导出：${file.path}' : 'CSV 已生成：${file.path}',
        type: SnackBarType.success,
      );
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, '导出失败：$e', type: SnackBarType.error);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _stats == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final rows = _stats?.rows ?? const [];
    if (rows.isEmpty) {
      return ListView(
        children: const [
          EmptyState(
            icon: Icons.leaderboard_rounded,
            title: '暂无统计数据',
            subtitle: '下拉刷新或等活动结束后查看',
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              Text(
                '技术员 ${_stats?.summaryTechnicians ?? 0} 人 · 接单 ${_stats?.summaryOrders ?? 0} 单',
                style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: _exporting ? null : _exportCsv,
                icon: Icon(Icons.download_rounded, size: 18),
                label: Text(_exporting ? '导出中...' : '导出 CSV'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ...rows.asMap().entries.map(
                (entry) => _StatRow(
                  rank: entry.value.rank,
                  nickname: entry.value.nickname,
                  campus: entry.value.campus,
                  orderCount: entry.value.orderCount,
                  hours: entry.value.hours,
                  color: _rankColor(entry.key),
                ),
              ),
        ],
      ),
    );
  }

  Color _rankColor(int index) {
    switch (index) {
      case 0:
        return AppTheme.rankGold;
      case 1:
        return AppTheme.rankSilver;
      case 2:
        return AppTheme.rankBronze;
      default:
        return Colors.black26;
    }
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.rank,
    required this.nickname,
    required this.campus,
    required this.orderCount,
    required this.hours,
    required this.color,
  });

  final int rank;
  final String nickname;
  final String campus;
  final int orderCount;
  final String hours;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.15),
            child: Text(
              '$rank',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: color.computeLuminance() > 0.5
                    ? Colors.black
                    : color,
              ),
            ),
          ),
          title: Text(nickname, style: AppText.bodyLg),
          subtitle: Text(
            campus.isEmpty ? '-' : campus,
            style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          trailing: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$orderCount 单',
                style: AppText.titleSm.copyWith(color: AppTheme.primaryBlue),
              ),
              Text(
                '$hours h',
                style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 活动 Tab：创建 / 设当前 / 锁定 / 取消当前。
class AdminActivitiesTab extends StatefulWidget {
  const AdminActivitiesTab({super.key});

  @override
  State<AdminActivitiesTab> createState() => _AdminActivitiesTabState();
}

class _AdminActivitiesTabState extends State<AdminActivitiesTab> {
  final _api = OverhaulApiService();
  List<OverhaulActivity> _activities = [];
  bool _loading = true;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _api.activitiesList();
    if (!mounted) return;
    setState(() {
      _activities = res.success ? (res.data ?? const []) : _activities;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final nameController = TextEditingController();
    final dateController = TextEditingController();
    final locationController = TextEditingController();
    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('创建活动'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: '活动名称 *'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: dateController,
              decoration: const InputDecoration(
                labelText: '活动日期',
                hintText: '如 2026.11',
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: locationController,
              decoration: const InputDecoration(labelText: '地点'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(true),
            child: const Text('创建'),
          ),
        ],
      ),
    );
    final name = nameController.text.trim();
    final date = dateController.text.trim();
    final location = locationController.text.trim();
    nameController.dispose();
    dateController.dispose();
    locationController.dispose();
    if (created != true || !mounted) return;
    if (name.isEmpty) {
      showAppSnackBar(context, '活动名称不能为空', type: SnackBarType.error);
      return;
    }
    setState(() => _creating = true);
    try {
      final res = await _api.activityCreate({
        'name': name,
        if (date.isNotEmpty) 'activity_date': date,
        if (location.isNotEmpty) 'location': location,
      });
      if (!mounted) return;
      if (res.success) {
        showAppSnackBar(context, '活动已创建', type: SnackBarType.success);
        _load();
      } else {
        showAppSnackBar(context, res.message ?? '创建失败', type: SnackBarType.error);
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _setCurrent(OverhaulActivity activity) async {
    final res = await _api.activitySetCurrent(activity.id);
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(context, '已设为当前活动', type: SnackBarType.success);
      _load();
    } else {
      showAppSnackBar(context, res.message ?? '操作失败', type: SnackBarType.error);
    }
  }

  Future<void> _clearCurrent() async {
    final ok = await showConfirmDialog(
      context,
      title: '取消当前活动',
      content: '取消后接机开单入口将关闭，确定继续？',
      danger: true,
    );
    if (!ok) return;
    final res = await _api.activityClearCurrent();
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(context, '已取消当前活动', type: SnackBarType.success);
      _load();
    } else {
      showAppSnackBar(context, res.message ?? '操作失败', type: SnackBarType.error);
    }
  }

  Future<void> _toggleLock(OverhaulActivity activity) async {
    final locking = !activity.getIsLocked;
    final ok = await showConfirmDialog(
      context,
      title: locking ? '锁定活动' : '解锁活动',
      content: locking
          ? '锁定「${activity.name}」后将关闭接机开单入口，且不能被其它活动切换，确定锁定？'
          : '解锁「${activity.name}」后将恢复开单与切换能力。',
      danger: locking,
    );
    if (!ok) return;
    final res = await _api.activitySetLock(activity.id, locking);
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(
        context,
        locking ? '已锁定' : '已解锁',
        type: SnackBarType.success,
      );
      _load();
    } else {
      showAppSnackBar(context, res.message ?? '操作失败', type: SnackBarType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _activities.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _creating ? null : _create,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('创建活动'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ..._activities.map(
            (activity) => _ActivityCard(
              activity: activity,
              onSetCurrent: () => _setCurrent(activity),
              onClearCurrent: _clearCurrent,
              onToggleLock: () => _toggleLock(activity),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    required this.activity,
    required this.onSetCurrent,
    required this.onClearCurrent,
    required this.onToggleLock,
  });

  final OverhaulActivity activity;
  final VoidCallback onSetCurrent;
  final VoidCallback onClearCurrent;
  final VoidCallback onToggleLock;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(activity.name, style: AppText.title),
                  ),
                  if (activity.getIsCurrent)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color:
                            AppTheme.primaryBlue.withValues(alpha: 0.14),
                        borderRadius:
                            BorderRadius.circular(AppRadius.badge),
                      ),
                      child: const Text(
                        '当前',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryBlue,
                        ),
                      ),
                    ),
                  if (activity.getIsLocked) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color:
                            AppTheme.errorRed.withValues(alpha: 0.12),
                        borderRadius:
                            BorderRadius.circular(AppRadius.badge),
                      ),
                      child: Text(
                        '已锁定',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.errorRed,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                [
                  if (activity.activityDate.isNotEmpty) activity.activityDate,
                  if (activity.location.isNotEmpty) activity.location,
                  '${activity.orderCount} 单',
                ].join(' · '),
                style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  if (!activity.getIsCurrent)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onSetCurrent,
                        child: const Text('设为当前'),
                      ),
                    )
                  else
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onClearCurrent,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.errorRed,
                        ),
                        child: const Text('取消当前'),
                      ),
                    ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onToggleLock,
                      child: Text(activity.getIsLocked ? '解锁' : '锁定'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 值班码 Tab：生成 / 禁用。
class AdminShiftCodesTab extends StatefulWidget {
  const AdminShiftCodesTab({super.key});

  @override
  State<AdminShiftCodesTab> createState() => _AdminShiftCodesTabState();
}

class _AdminShiftCodesTabState extends State<AdminShiftCodesTab> {
  final _api = OverhaulApiService();
  List<OverhaulShiftCode> _codes = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _api.shiftCodesList();
    if (!mounted) return;
    setState(() {
      _codes = res.success ? (res.data ?? const []) : _codes;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final codeController = TextEditingController();
    final labelController = TextEditingController();
    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('生成值班码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codeController,
              autofocus: true,
              decoration: const InputDecoration(labelText: '值班码 *'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: labelController,
              decoration: const InputDecoration(
                labelText: '备注（如：11.15 上午 1号位）',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('生成'),
          ),
        ],
      ),
    );
    final code = codeController.text.trim();
    final label = labelController.text.trim();
    codeController.dispose();
    labelController.dispose();
    if (created != true || !mounted) return;
    if (code.isEmpty) {
      showAppSnackBar(context, '值班码不能为空', type: SnackBarType.error);
      return;
    }
    final res = await _api.shiftCodeCreate({
      'code': code,
      if (label.isNotEmpty) 'label': label,
    });
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(context, '值班码已生成', type: SnackBarType.success);
      _load();
    } else {
      showAppSnackBar(context, res.message ?? '生成失败', type: SnackBarType.error);
    }
  }

  Future<void> _disable(OverhaulShiftCode code) async {
    final ok = await showConfirmDialog(
      context,
      title: '禁用值班码',
      content: '禁用后「${code.code}」将无法登录，确定禁用？',
      danger: true,
    );
    if (!ok) return;
    final res = await _api.shiftCodeDisable(code.id);
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(context, '已禁用', type: SnackBarType.success);
      _load();
    } else {
      showAppSnackBar(context, res.message ?? '操作失败', type: SnackBarType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _codes.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _create,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('生成值班码'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (_codes.isEmpty)
            const EmptyState(
              icon: Icons.badge_rounded,
              title: '暂无值班码',
            )
          else
            ..._codes.map(
              (code) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Card(
                  child: ListTile(
                    title: Text(
                      code.code,
                      style: AppText.bodyLg.copyWith(
                        fontWeight: FontWeight.bold,
                        color: code.getDisabled
                            ? Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.75)
                            : AppTheme.primaryBlue,
                      ),
                    ),
                    subtitle: Text(
                      [
                        if (code.label.isNotEmpty) code.label,
                        code.createdAt,
                      ].join(' · '),
                      style: AppText.captionSm.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    trailing: code.getDisabled
                        ? Text(
                            '已禁用',
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
                            ),
                          )
                        : TextButton(
                            onPressed: () => _disable(code),
                            child: const Text('禁用'),
                          ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 技术员管理 Tab：列表 / 新增 / 生成绑定码 / 从云上飞扬用户导入。
class AdminTechniciansTab extends StatefulWidget {
  const AdminTechniciansTab({super.key});

  @override
  State<AdminTechniciansTab> createState() => _AdminTechniciansTabState();
}

class _AdminTechniciansTabState extends State<AdminTechniciansTab> {
  final _api = OverhaulApiService();
  final _searchController = TextEditingController();
  List<OverhaulTechnician> _technicians = [];
  bool _loading = true;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _api.techniciansList();
    if (!mounted) return;
    setState(() {
      _technicians = res.success ? (res.data ?? const []) : _technicians;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final campusController = TextEditingController();
    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('新增技术员'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: '昵称 *'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: '手机号'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: campusController,
              decoration: const InputDecoration(
                labelText: '校区',
                hintText: '江安 / 望江',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('新增'),
          ),
        ],
      ),
    );
    final name = nameController.text.trim();
    final phone = phoneController.text.trim();
    final campus = campusController.text.trim();
    nameController.dispose();
    phoneController.dispose();
    campusController.dispose();
    if (created != true || !mounted) return;
    if (name.isEmpty) {
      showAppSnackBar(context, '昵称不能为空', type: SnackBarType.error);
      return;
    }
    final res = await _api.technicianCreate({
      'display_name': name,
      if (phone.isNotEmpty) 'phone': phone,
      if (campus.isNotEmpty) 'campus': campus,
    });
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(context, '技术员已新增', type: SnackBarType.success);
      _load();
    } else {
      showAppSnackBar(context, res.message ?? '新增失败', type: SnackBarType.error);
    }
  }

  Future<void> _bindToken(OverhaulTechnician tech) async {
    final res = await _api.technicianBindToken(tech.id);
    if (!mounted) return;
    final token = res.data?['bind_token']?.toString() ?? '';
    if (!res.success || token.isEmpty) {
      showAppSnackBar(context, res.message ?? '生成绑定码失败',
          type: SnackBarType.error);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${tech.displayName} 的绑定码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              token,
              style: AppText.heading.copyWith(
                color: AppTheme.primaryBlue,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: AppSpacing.md),
            Text(
              '让技术员在技术员入口使用「绑定码绑定」完成自助绑定',
              style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _importFyUsers() async {
    final ok = await showConfirmDialog(
      context,
      title: '从云上飞扬导入',
      content: '将云上飞扬用户表中符合技术员条件的用户导入大修系统，已存在的自动跳过，继续？',
    );
    if (!ok) return;
    setState(() => _importing = true);
    try {
      final res = await _api.importFyUsers();
      if (!mounted) return;
      if (res.success) {
        final imported = res.data?['imported_count'];
        final skipped = res.data?['skipped_count'];
        showAppSnackBar(
          context,
          '导入 ${imported ?? 0} 人，跳过 ${skipped ?? 0} 人',
          type: SnackBarType.success,
        );
        _load();
      } else {
        showAppSnackBar(context, res.message ?? '导入失败', type: SnackBarType.error);
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _technicians.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final query = _searchController.text.trim();
    final filtered = query.isEmpty
        ? _technicians
        : _technicians
            .where(
              (t) =>
                  t.displayName.contains(query) ||
                  t.phone.contains(query) ||
                  t.campus.contains(query),
            )
            .toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: '搜索技术员',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                ),
              ),
              SizedBox(width: AppSpacing.sm),
              PopupMenuButton<String>(
                onSelected: (action) {
                  switch (action) {
                    case 'create':
                      _create();
                    case 'import':
                      _importFyUsers();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'create', child: Text('新增技术员')),
                  PopupMenuItem(value: 'import', child: Text('从云上飞扬导入')),
                ],
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.sm + 2),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryBlue,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: _importing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.more_vert_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (filtered.isEmpty)
            const EmptyState(
              icon: Icons.group_rounded,
              title: '没有匹配的技术员',
            )
          else
            ...filtered.map(
              (tech) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          AppTheme.primaryBlue.withValues(alpha: 0.13),
                      child: Text(
                        tech.displayName.isNotEmpty
                            ? tech.displayName.characters.first
                            : '?',
                        style: const TextStyle(
                          color: AppTheme.primaryBlue,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(tech.displayName, style: AppText.bodyLg),
                    subtitle: Text(
                      [
                        if (tech.campus.isNotEmpty) tech.campus,
                        if (tech.phone.isNotEmpty) tech.phone,
                      ].join(' · '),
                      style: AppText.captionSm.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    trailing: TextButton(
                      onPressed: () => _bindToken(tech),
                      child: const Text('绑定码'),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
