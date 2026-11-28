import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/overhaul/overhaul_directory.dart';
import '../../../models/overhaul/overhaul_models.dart';
import '../../../models/overhaul/overhaul_order.dart';
import '../../../providers/overhaul_provider.dart';
import '../../../services/overhaul_api_service.dart';
import '../../common/app_snackbar.dart';
import '../../common/empty_state.dart';
import '../widgets/evidence_thumb.dart';
import '../widgets/overhaul_status_pill.dart';
import '../widgets/signature_pad.dart';
import 'admin_manage_tabs.dart';

/// 大修管理后台：订单 / 统计 / 活动 / 值班码 / 技术员 五个区块。
class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  int _tabIndex = 0;
  static const _tabLabels = ['订单', '统计', '活动', '值班码', '技术员'];
  static const _tabIcons = [
    Icons.receipt_long_rounded,
    Icons.leaderboard_rounded,
    Icons.event_rounded,
    Icons.badge_rounded,
    Icons.group_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final overhaul = context.watch<OverhaulProvider>();
    final staff = overhaul.staff;
    final body = switch (_tabIndex) {
      0 => const _AdminOrdersTab(),
      1 => const AdminStatsTab(),
      2 => const AdminActivitiesTab(),
      3 => const AdminShiftCodesTab(),
      _ => const AdminTechniciansTab(),
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('大修管理后台'),
        actions: [
          IconButton(
            icon: const Icon(Icons.swap_horiz_rounded),
            tooltip: '切换身份',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              0,
            ),
            child: Row(
              children: List.generate(
                _tabLabels.length,
                (index) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: index == 0 ? 0 : AppSpacing.xs / 2,
                      right: index == _tabLabels.length - 1
                          ? 0
                          : AppSpacing.xs / 2,
                    ),
                    child: InkWell(
                      onTap: () => setState(() => _tabIndex = index),
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm,
                        ),
                        decoration: BoxDecoration(
                          color: _tabIndex == index
                              ? AppTheme.primaryBlue.withValues(alpha: 0.14)
                              : Colors.transparent,
                          borderRadius:
                              BorderRadius.circular(AppRadius.card),
                          border: Border.all(
                            color: _tabIndex == index
                                ? AppTheme.primaryBlue
                                    .withValues(alpha: 0.4)
                                : Colors.transparent,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              _tabIcons[index],
                              size: 18,
                              color: _tabIndex == index
                                  ? AppTheme.primaryBlue
                                  : Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                            SizedBox(height: 2),
                            Text(
                              _tabLabels[index],
                              style: AppText.micro.copyWith(
                                fontWeight: _tabIndex == index
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: _tabIndex == index
                                    ? AppTheme.primaryBlue
                                    : Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (staff?.role != 'admin')
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Text(
                '当前为「${staff?.label ?? ''}」身份，仅可查看',
                style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

// ==================== 订单管理 ====================

class _AdminOrdersTab extends StatefulWidget {
  const _AdminOrdersTab();

  @override
  State<_AdminOrdersTab> createState() => _AdminOrdersTabState();
}

class _AdminOrdersTabState extends State<_AdminOrdersTab> {
  final _api = OverhaulApiService();
  final _searchController = TextEditingController();

  List<OverhaulActivity> _activities = [];
  int? _selectedActivityId;
  String _status = '';
  bool _trash = false;
  String _query = '';
  List<OverhaulOrder> _orders = [];
  bool _loading = true;
  int _totalMatched = 0;
  bool _truncated = false;

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadActivities() async {
    final res = await _api.activitiesList();
    if (!mounted) return;
    if (res.success) {
      final list = res.data ?? const [];
      final current = list.where((a) => a.getIsCurrent).firstOrNull;
      setState(() {
        _activities = list;
        _selectedActivityId =
            current?.id ?? (list.isNotEmpty ? list.first.id : null);
      });
      _loadOrders();
    } else {
      setState(() => _loading = false);
      showAppSnackBar(context, res.message ?? '活动加载失败',
          type: SnackBarType.error);
    }
  }

  Future<void> _loadOrders() async {
    if (_selectedActivityId == null) return;
    setState(() => _loading = true);
    final params = <String, String>{
      'current': '0',
      'limit': '500',
      'activity_id': '$_selectedActivityId',
      if (_status.isNotEmpty) 'status': _status,
      if (_query.isNotEmpty) 'q': _query,
      if (_trash) 'trash': '1',
    };
    final res = await _api.listOrders(params);
    if (!mounted) return;
    setState(() {
      _orders = (res.data?['orders'] as List?)
              ?.whereType<Map>()
              .map((e) => OverhaulOrder.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [];
      _totalMatched =
          int.tryParse(res.data?['total']?.toString() ?? '') ?? _orders.length;
      // 服务端超限时仅返回前 500 条（对齐网页端 truncated 提示）
      _truncated = res.data?['truncated'] == true ||
          res.data?['truncated']?.toString() == '1';
      _loading = false;
    });
  }

  Future<void> _openDetail(OverhaulOrder order) async {
    final res = await _api.orderDetail(order.id);
    if (!mounted) return;
    if (!res.success || res.data == null) {
      showAppSnackBar(context, res.message ?? '详情加载失败',
          type: SnackBarType.error);
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.6,
        maxChildSize: 0.98,
        expand: false,
        builder: (sheetContext, scrollController) => _OrderDetailSheet(
          detail: res.data!,
          scrollController: scrollController,
          onEdit: () {
            Navigator.of(sheetContext).pop();
            _openEdit(order);
          },
        ),
      ),
    );
  }

  Future<void> _openEdit(OverhaulOrder order) async {
    final res = await _api.orderDetail(order.id);
    if (!mounted) return;
    if (!res.success || res.data == null) {
      showAppSnackBar(context, res.message ?? '加载失败', type: SnackBarType.error);
      return;
    }
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.6,
        maxChildSize: 0.98,
        expand: false,
        builder: (context, scrollController) => _OrderEditSheet(
          order: res.data!.order,
          scrollController: scrollController,
        ),
      ),
    );
    if (changed == true) _loadOrders();
  }

  Future<void> _cancelOrder(OverhaulOrder order) async {
    final reason = await _promptText(
      title: '取消工单 ${order.orderNo}',
      label: '取消原因',
      confirmText: '取消工单',
      danger: true,
    );
    if (reason == null) return;
    final res = await _api.cancelOrder(orderId: order.id, reason: reason);
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(context, '工单已取消', type: SnackBarType.success);
      _loadOrders();
    } else {
      showAppSnackBar(context, res.message ?? '操作失败', type: SnackBarType.error);
    }
  }

  Future<void> _deleteOrder(OverhaulOrder order) async {
    final reason = await _promptText(
      title: '删除工单 ${order.orderNo}',
      label: '删除原因（进入回收站，可恢复）',
      confirmText: '删除',
      danger: true,
    );
    if (reason == null) return;
    final res = await _api.deleteOrder(orderId: order.id, reason: reason);
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(context, '已移入回收站', type: SnackBarType.success);
      _loadOrders();
    } else {
      showAppSnackBar(context, res.message ?? '操作失败', type: SnackBarType.error);
    }
  }

  Future<void> _restoreOrder(OverhaulOrder order) async {
    final res = await _api.restoreOrder(order.id);
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(context, '已恢复', type: SnackBarType.success);
      _loadOrders();
    } else {
      showAppSnackBar(context, res.message ?? '操作失败', type: SnackBarType.error);
    }
  }

  Future<void> _purgeOrder(OverhaulOrder order) async {
    final input = await _promptText(
      title: '彻底删除 ${order.orderNo}',
      label: '请输入完整工单编号确认（不可恢复）',
      confirmText: '彻底删除',
      danger: true,
      mustMatch: order.orderNo,
    );
    if (input == null) return;
    final res = await _api.purgeOrder(orderId: order.id, orderNo: input);
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(context, '已彻底删除', type: SnackBarType.success);
      _loadOrders();
    } else {
      showAppSnackBar(context, res.message ?? '操作失败', type: SnackBarType.error);
    }
  }

  Future<String?> _promptText({
    required String title,
    required String label,
    required String confirmText,
    required bool danger,
    String? mustMatch,
  }) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
          maxLines: 2,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
            child: Text('取消'),
          ),
          ElevatedButton(
            style: danger
                ? ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.errorRed)
                : null,
            onPressed: () {
              if (mustMatch != null && controller.text.trim() != mustMatch) {
                showAppSnackBar(dialogContext, '输入的编号不一致',
                    type: SnackBarType.error);
                return;
              }
              Navigator.of(dialogContext).pop(controller.text.trim());
            },
            child: Text(confirmText),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final statusOptions = <(String, String)>[
      ('', '全部状态'),
      ...OverhaulConstants.statusLabels.entries
          .map((e) => (e.key, e.value)),
    ];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      children: [
        // 活动选择
        if (_activities.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              0,
            ),
            child: DropdownButtonFormField<int>(
              initialValue: _selectedActivityId,
              decoration: const InputDecoration(
                labelText: '活动',
                prefixIcon: Icon(Icons.event_rounded),
                isDense: true,
              ),
              items: _activities
                  .map(
                    (a) => DropdownMenuItem(
                      value: a.id,
                      child: Text(
                        '${a.name}${a.getIsCurrent ? ' · 当前' : ''}${a.getIsLocked ? ' · 已锁定' : ''}',
                        style: AppText.caption,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                setState(() => _selectedActivityId = v);
                _loadOrders();
              },
            ),
          ),
        // 搜索行
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onSubmitted: (v) {
                    setState(() => _query = v.trim());
                    _loadOrders();
                  },
                  decoration: InputDecoration(
                    hintText: '关键词 / 单号',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.search_rounded, size: 20),
                      onPressed: () {
                        setState(() => _query = _searchController.text.trim());
                        _loadOrders();
                      },
                    ),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              // 状态筛选
              PopupMenuButton<String>(
                initialValue: _status,
                onSelected: (v) {
                  setState(() => _status = v);
                  _loadOrders();
                },
                itemBuilder: (context) => statusOptions
                    .map(
                      (option) => PopupMenuItem(
                        value: option.$1,
                        child: Text(option.$2, style: AppText.caption),
                      ),
                    )
                    .toList(),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm + 2,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _status.isEmpty
                            ? '全部状态'
                            : OverhaulConstants.statusLabel(_status),
                        style: AppText.captionSm,
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.arrow_drop_down_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // 回收站开关 + 计数
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  _trash
                      ? '回收站'
                      : (_truncated
                          ? '共 $_totalMatched 单 · 仅显示前 ${_orders.length} 条'
                          : '共 $_totalMatched 单'),
                  style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Spacer(),
              SwitchListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '回收站',
                  style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                value: _trash,
                onChanged: (v) {
                  setState(() => _trash = v);
                  _loadOrders();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadOrders,
            child: _loading && _orders.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _orders.isEmpty
                    ? ListView(
                        children: const [
                          EmptyState(
                            icon: Icons.receipt_long_rounded,
                            title: '暂无订单',
                            subtitle: '切换活动或筛选条件查看',
                          ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        children: _orders
                            .map((order) => _AdminOrderCard(
                                  order: order,
                                  trash: _trash,
                                  onOpen: () => _openDetail(order),
                                  onEdit: () => _openEdit(order),
                                  onCancel: () => _cancelOrder(order),
                                  onDelete: () => _deleteOrder(order),
                                  onRestore: () => _restoreOrder(order),
                                  onPurge: () => _purgeOrder(order),
                                ))
                            .toList(),
                      ),
          ),
        ),
      ],
    );
  }
}

class _AdminOrderCard extends StatelessWidget {
  const _AdminOrderCard({
    required this.order,
    required this.trash,
    required this.onOpen,
    required this.onEdit,
    required this.onCancel,
    required this.onDelete,
    required this.onRestore,
    required this.onPurge,
  });

  final OverhaulOrder order;
  final bool trash;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onCancel;
  final VoidCallback onDelete;
  final VoidCallback onRestore;
  final VoidCallback onPurge;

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
                  Text(order.orderNo, style: AppText.title),
                  SizedBox(width: AppSpacing.sm),
                  OverhaulStatusPill(status: order.status, small: true),
                  if (trash) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.errorRed.withValues(alpha: 0.12),
                        borderRadius:
                            BorderRadius.circular(AppRadius.badge),
                      ),
                      child: const Text(
                        '回收站',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.errorRed,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    order.ownerLine,
                    style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(order.deviceLine, style: AppText.body),
              Text(
                '技术员：${order.technicianName.isEmpty ? '未分配' : order.technicianName} · ${order.activityName}',
                style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onOpen,
                      child: const Text('详情'),
                    ),
                  ),
                  if (!trash) ...[
                    const SizedBox(width: AppSpacing.sm),
                    PopupMenuButton<String>(
                      onSelected: (action) {
                        switch (action) {
                          case 'edit':
                            onEdit();
                          case 'cancel':
                            onCancel();
                          case 'delete':
                            onDelete();
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('编辑')),
                        PopupMenuItem(value: 'cancel', child: Text('取消工单')),
                        PopupMenuItem(value: 'delete', child: Text('删除（回收站）')),
                      ],
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.sm + 2),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.black12),
                          borderRadius:
                              BorderRadius.circular(AppRadius.pill),
                        ),
                        child: const Icon(Icons.more_horiz_rounded, size: 18),
                      ),
                    ),
                  ],
                  if (trash) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onRestore,
                        child: const Text('恢复'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    OutlinedButton(
                      onPressed: onPurge,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.errorRed,
                      ),
                      child: const Text('彻底删除'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 订单详情弹层：订单信息 / 技术员分配 / 维修记录 / 取机记录 / 留证 / 短信
class _OrderDetailSheet extends StatelessWidget {
  const _OrderDetailSheet({
    required this.detail,
    required this.scrollController,
    required this.onEdit,
  });

  final OverhaulOrderDetail detail;
  final ScrollController scrollController;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final order = detail.order;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textColor = dark ? Colors.white : Colors.black87;
    final subColor = dark ? Colors.white60 : Theme.of(context).colorScheme.onSurfaceVariant;

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Row(
          children: [
            Text('订单 ${order.orderNo}', style: AppText.titleLg),
            const SizedBox(width: AppSpacing.sm),
            OverhaulStatusPill(status: order.status),
            const Spacer(),
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _DetailBlock(title: '订单信息', children: [
          _DetailRow(
            '机主',
            order.ownerLine,
            textColor: textColor,
            subColor: subColor,
          ),
          _DetailRow('手机号', order.customerPhone, textColor: textColor, subColor: subColor),
          _DetailRow('备用电话', order.backupPhone.isEmpty ? '未填' : order.backupPhone, textColor: textColor, subColor: subColor),
          _DetailRow('QQ', order.customerQq.isEmpty ? '未填' : order.customerQq, textColor: textColor, subColor: subColor),
          _DetailRow('性别', order.gender.isEmpty ? '未填' : order.gender, textColor: textColor, subColor: subColor),
          _DetailRow('学院', order.college.isEmpty ? '未填' : order.college, textColor: textColor, subColor: subColor),
          _DetailRow('宿舍', order.dormitory.isEmpty ? '未填' : order.dormitory, textColor: textColor, subColor: subColor),
          _DetailRow('学号', order.studentId.isEmpty ? '未填' : order.studentId, textColor: textColor, subColor: subColor),
          _DetailRow('设备', order.deviceLine, textColor: textColor, subColor: subColor),
          _DetailRow('开机密码', order.bootPassword.isEmpty ? '未填' : order.bootPassword, textColor: textColor, subColor: subColor),
          _DetailRow('外带附件', order.accessories.isEmpty ? '未填' : order.accessories, textColor: textColor, subColor: subColor),
          _DetailRow('外观及硬件损坏', order.existingDamage.isEmpty ? '未填' : order.existingDamage, textColor: textColor, subColor: subColor),
          _DetailRow('录入位置', order.stationNo.isEmpty ? '未填' : '${order.stationNo}号位', textColor: textColor, subColor: subColor),
          _DetailRow('活动', order.activityLine.isEmpty ? '未填' : order.activityLine, textColor: textColor, subColor: subColor),
          _DetailRow(
            '服务',
            order.serviceTypes.join('、').isEmpty
                ? '未指定'
                : order.serviceTypes.join('、'),
            textColor: textColor,
            subColor: subColor,
          ),
          _DetailRow(
            '保修状态',
            order.isOutOfWarranty ? '已过保' : '保修期内',
            textColor: textColor,
            subColor: subColor,
          ),
          _DetailRow('允许重装系统', order.allowReinstallText, textColor: textColor, subColor: subColor),
          _DetailRow('允许清空硬盘', order.allowFormatText, textColor: textColor, subColor: subColor),
          _DetailRow('重要数据', order.importantData.isEmpty ? '未填' : order.importantData, textColor: textColor, subColor: subColor),
          _DetailRow('故障描述', order.problemDescription, textColor: textColor, subColor: subColor),
          _DetailRow('维修要求', order.repairNotes.isEmpty ? '未填' : order.repairNotes, textColor: textColor, subColor: subColor),
          _DetailRow('备注', order.notes.isEmpty ? '未填' : order.notes, textColor: textColor, subColor: subColor),
          _DetailRow('创建时间', order.createdAt, textColor: textColor, subColor: subColor),
          _DetailRow('更新时间', order.updatedAt, textColor: textColor, subColor: subColor),
          _DetailRow('完成时间', order.completedAt.isEmpty ? '未完成' : order.completedAt, textColor: textColor, subColor: subColor),
          _DetailRow('取消时间', order.cancelledAt.isEmpty ? '未取消' : order.cancelledAt, textColor: textColor, subColor: subColor),
        ]),
        _DetailBlock(title: '技术员分配', children: [
          if (detail.assignments.isEmpty)
            _EmptyLine(subColor: subColor)
          else
            ...detail.assignments.map(
              (a) => _RecordItem(
                title: a.technicianName,
                subtitle: '${a.statusLabel} · ${a.assignedAt}',
                body: a.notes,
                textColor: textColor,
                subColor: subColor,
              ),
            ),
        ]),
        _DetailBlock(title: '维修记录', children: [
          if (detail.repairRecords.isEmpty)
            _EmptyLine(subColor: subColor)
          else
            ...detail.repairRecords.map(
              (r) => _RecordItem(
                title: r.technicianName,
                subtitle: '${r.resultLabel} · ${r.submittedAt}',
                body: [
                  '诊断：${r.diagnosis}',
                  '方案：${r.solution}',
                  if (r.notes.isNotEmpty) r.notes,
                ].join('\n'),
                signature: r.technicianSignature,
                textColor: textColor,
                subColor: subColor,
              ),
            ),
        ]),
        _DetailBlock(title: '取机记录', children: [
          if (detail.pickupRecords.isEmpty)
            _EmptyLine(subColor: subColor)
          else
            ...detail.pickupRecords.map(
              (p) => _RecordItem(
                title: p.pickupTime,
                subtitle: p.handlerName.isEmpty ? '系统/旧系统' : p.handlerName,
                body: p.notes,
                signature: p.customerSignature,
                textColor: textColor,
                subColor: subColor,
              ),
            ),
        ]),
        _DetailBlock(title: '留证记录', children: [
          if (detail.evidence.isEmpty)
            _EmptyLine(subColor: subColor)
          else
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: detail.evidence
                  .map(
                    (e) => SizedBox(
                      width: 120,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          OverhaulEvidenceThumb(
                            evidenceId: e.id,
                            label: e.nodeLabel,
                            isVideo: e.isVideo,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            '${e.nodeLabel} ${e.createdAt.length > 10 ? e.createdAt.substring(0, 10) : e.createdAt}',
                            style: AppText.micro.copyWith(color: subColor),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
        ]),
        _DetailBlock(title: '短信记录', children: [
          if (detail.smsLogs.isEmpty)
            _EmptyLine(subColor: subColor)
          else
            ...detail.smsLogs.map(
              (s) => _RecordItem(
                title: s.statusLabel,
                subtitle: s.sentAt.isEmpty ? s.createdAt : s.sentAt,
                body: '${s.phoneMask} · ${s.content}',
                textColor: textColor,
                subColor: subColor,
              ),
            ),
        ]),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onEdit,
                child: const Text('编辑'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('完成'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }
}

class _DetailBlock extends StatelessWidget {
  const _DetailBlock({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.titleSm),
            const SizedBox(height: AppSpacing.sm),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(
    this.label,
    this.value, {
    required this.textColor,
    required this.subColor,
  });

  final String label;
  final String value;
  final Color textColor;
  final Color subColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(label, style: AppText.captionSm.copyWith(color: subColor)),
          ),
          Expanded(
            child: Text(value.isEmpty ? '未填' : value,
                style: AppText.captionSm.copyWith(color: textColor)),
          ),
        ],
      ),
    );
  }
}

class _RecordItem extends StatelessWidget {
  const _RecordItem({
    required this.title,
    required this.subtitle,
    required this.body,
    required this.textColor,
    required this.subColor,
    this.signature,
  });

  final String title;
  final String subtitle;
  final String body;
  final String? signature;
  final Color textColor;
  final Color subColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.captionSm.copyWith(
            fontWeight: FontWeight.bold,
            color: textColor,
          )),
          Text(subtitle, style: AppText.micro.copyWith(color: subColor)),
          if (body.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                body,
                style: AppText.captionSm.copyWith(color: textColor),
              ),
            ),
          if (signature != null && signature!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: SignaturePreview(dataUrl: signature!, height: 56),
            ),
        ],
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine({required this.subColor});

  final Color subColor;

  @override
  Widget build(BuildContext context) {
    return Text('暂无记录', style: AppText.captionSm.copyWith(color: subColor));
  }
}

/// 订单编辑弹层（可编辑字段对齐网页端 orders.update 表单核心项）
class _OrderEditSheet extends StatefulWidget {
  const _OrderEditSheet({
    required this.order,
    required this.scrollController,
  });

  final OverhaulOrder order;
  final ScrollController scrollController;

  @override
  State<_OrderEditSheet> createState() => _OrderEditSheetState();
}

class _OrderEditSheetState extends State<_OrderEditSheet> {
  final _api = OverhaulApiService();
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _modelController;
  late final TextEditingController _problemController;
  late final TextEditingController _repairNotesController;
  late final TextEditingController _notesController;
  late final TextEditingController _collegeController;
  late final TextEditingController _dormController;
  late final TextEditingController _studentIdController;
  late final TextEditingController _qqController;
  late final TextEditingController _bootPasswordController;
  late final TextEditingController _accessoriesController;
  late final TextEditingController _damageController;
  late final TextEditingController _importantDataController;
  late final TextEditingController _backupPhoneController;
  late final TextEditingController _genderController;
  String _deviceType = '';
  String _status = '';
  String _position = '';
  final Set<String> _serviceTypes = {};
  String _allowReinstall = '';
  String _allowFormat = '';
  int _outOfWarranty = -1;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final order = widget.order;
    _nameController = TextEditingController(text: order.customerName);
    _phoneController = TextEditingController(text: order.customerPhone);
    _modelController = TextEditingController(text: order.deviceModel);
    _problemController =
        TextEditingController(text: order.problemDescription);
    _repairNotesController = TextEditingController(text: order.repairNotes);
    _notesController = TextEditingController(text: order.notes);
    _collegeController = TextEditingController(text: order.college);
    _dormController = TextEditingController(text: order.dormitory);
    _studentIdController = TextEditingController(text: order.studentId);
    _qqController = TextEditingController(text: order.customerQq);
    // orders.update 是全量覆盖：开机密码/附件/损坏描述等不回填提交会清空服务端值
    _bootPasswordController = TextEditingController(text: order.bootPassword);
    _accessoriesController = TextEditingController(text: order.accessories);
    _damageController = TextEditingController(text: order.existingDamage);
    _importantDataController =
        TextEditingController(text: order.importantData);
    _backupPhoneController = TextEditingController(text: order.backupPhone);
    _genderController = TextEditingController(text: order.gender);
    _deviceType = order.deviceType;
    _status = order.status;
    _position = order.stationNo;
    _serviceTypes.addAll(order.serviceTypes);
    _allowReinstall = order.allowReinstall.isEmpty
        ? ''
        : (order.allowReinstallText == '是' ? '是' : '否');
    _allowFormat = order.allowFormat.isEmpty
        ? ''
        : (order.allowFormatText == '是' ? '是' : '否');
    _outOfWarranty = order.isOutOfWarranty ? 1 : 0;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _modelController.dispose();
    _problemController.dispose();
    _repairNotesController.dispose();
    _notesController.dispose();
    _collegeController.dispose();
    _dormController.dispose();
    _studentIdController.dispose();
    _qqController.dispose();
    _bootPasswordController.dispose();
    _accessoriesController.dispose();
    _damageController.dispose();
    _importantDataController.dispose();
    _backupPhoneController.dispose();
    _genderController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      final res = await _api.updateOrder({
        'order_id': widget.order.id.toString(),
        'customer_name': _nameController.text.trim(),
        'customer_phone': _phoneController.text.trim(),
        if (_backupPhoneController.text.isNotEmpty)
          'backup_phone': _backupPhoneController.text.trim(),
        'gender': _genderController.text.trim(),
        if (_collegeController.text.isNotEmpty)
          'college': _collegeController.text.trim(),
        if (_dormController.text.isNotEmpty)
          'dormitory': _dormController.text.trim(),
        if (_studentIdController.text.isNotEmpty)
          'student_id': _studentIdController.text.trim(),
        if (_qqController.text.isNotEmpty)
          'customer_qq': _qqController.text.trim(),
        'device_type': _deviceType,
        'device_model': _modelController.text.trim(),
        // 全量覆盖字段：必须随表单回传，否则服务端置空（含加密的开机密码）
        'login_password': _bootPasswordController.text,
        'accessories': _accessoriesController.text.trim(),
        'existing_damage': _damageController.text.trim(),
        'important_data': _importantDataController.text.trim(),
        'problem_description': _problemController.text.trim(),
        'repair_notes': _repairNotesController.text.trim(),
        'notes': _notesController.text.trim(),
        if (_status.isNotEmpty) 'status': _status,
        if (_position.isNotEmpty) 'position': _position,
        'service_type': _serviceTypes.toList(),
        if (_outOfWarranty >= 0) 'confirmed_out_of_warranty': _outOfWarranty,
        if (_allowReinstall.isNotEmpty)
          'allow_system_reinstall': _allowReinstall,
        if (_allowFormat.isNotEmpty) 'allow_disk_format': _allowFormat,
      });
      if (!mounted) return;
      if (res.success) {
        Navigator.of(context).pop(true);
      } else {
        showAppSnackBar(context, res.message ?? '保存失败', type: SnackBarType.error);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Row(
          children: [
            Text('编辑 ${widget.order.orderNo}', style: AppText.titleLg),
            const Spacer(),
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: '机主姓名 *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请输入姓名' : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _phoneController,
                decoration: const InputDecoration(labelText: '手机号 *'),
                keyboardType: TextInputType.phone,
                validator: (v) => RegExp(r'^1[3-9]\d{9}$').hasMatch(v ?? '')
                    ? null
                    : '请输入正确的手机号',
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _status.isEmpty ? null : _status,
                decoration: const InputDecoration(labelText: '工单状态'),
                items: OverhaulConstants.statusLabels.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _status = v ?? ''),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _position.isEmpty ? null : _position,
                decoration: const InputDecoration(labelText: '录入工位'),
                items: const [
                  DropdownMenuItem(value: '1', child: Text('1号位 (单号)')),
                  DropdownMenuItem(value: '4', child: Text('4号位 (双号)')),
                ],
                onChanged: (v) => setState(() => _position = v ?? ''),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _deviceType.isEmpty ? null : _deviceType,
                decoration: const InputDecoration(labelText: '设备类型'),
                items: OverhaulConstants.deviceTypeOptions
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) => setState(() => _deviceType = v ?? ''),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _modelController,
                decoration: const InputDecoration(labelText: '品牌与型号'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _collegeController,
                decoration: const InputDecoration(labelText: '就读学院'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _dormController,
                decoration: const InputDecoration(labelText: '居住宿舍'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _studentIdController,
                decoration: const InputDecoration(labelText: '学号'),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _qqController,
                decoration: const InputDecoration(labelText: 'QQ号码'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _backupPhoneController,
                decoration:
                    const InputDecoration(labelText: '备用联系人手机号'),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _genderController.text.isEmpty
                    ? null
                    : _genderController.text,
                decoration: const InputDecoration(labelText: '性别'),
                items: const [
                  DropdownMenuItem(value: '男', child: Text('男')),
                  DropdownMenuItem(value: '女', child: Text('女')),
                ],
                onChanged: (v) =>
                    setState(() => _genderController.text = v ?? ''),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _bootPasswordController,
                decoration: const InputDecoration(
                  labelText: '开机密码（留空则清除服务端记录）',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _accessoriesController,
                decoration: const InputDecoration(
                  labelText: '外带附件',
                  alignLabelWithHint: true,
                ),
                maxLines: 2,
                maxLength: 200,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _damageController,
                decoration: const InputDecoration(
                  labelText: '已存在的外观及硬件损坏与缺陷',
                  alignLabelWithHint: true,
                ),
                maxLines: 2,
                maxLength: 200,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _importantDataController,
                decoration: const InputDecoration(
                  labelText: '需要进行备份的重要数据',
                  alignLabelWithHint: true,
                ),
                maxLines: 2,
                maxLength: 200,
              ),
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('所需服务', style: AppText.captionSm),
              ),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: OverhaulConstants.serviceTypeOptions
                    .map(
                      (t) => FilterChip(
                        label: Text(t, style: AppText.captionSm),
                        selected: _serviceTypes.contains(t),
                        onSelected: (selected) => setState(() {
                          selected
                              ? _serviceTypes.add(t)
                              : _serviceTypes.remove(t);
                        }),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<int>(
                initialValue: _outOfWarranty >= 0 ? _outOfWarranty : null,
                decoration: const InputDecoration(labelText: '设备保修状态'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('已过保')),
                  DropdownMenuItem(value: 0, child: Text('仍在保修期内')),
                ],
                onChanged: (v) =>
                    setState(() => _outOfWarranty = v ?? -1),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _allowReinstall.isEmpty ? null : _allowReinstall,
                decoration:
                    const InputDecoration(labelText: '允许重装系统'),
                items: const [
                  DropdownMenuItem(value: '是', child: Text('是')),
                  DropdownMenuItem(value: '否', child: Text('否')),
                ],
                onChanged: (v) => setState(() => _allowReinstall = v ?? ''),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _allowFormat.isEmpty ? null : _allowFormat,
                decoration:
                    const InputDecoration(labelText: '允许清空硬盘'),
                items: const [
                  DropdownMenuItem(value: '是', child: Text('是')),
                  DropdownMenuItem(value: '否', child: Text('否')),
                ],
                onChanged: (v) => setState(() => _allowFormat = v ?? ''),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _problemController,
                decoration: const InputDecoration(
                  labelText: '故障描述 *',
                  alignLabelWithHint: true,
                ),
                maxLines: 3,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请填写故障描述' : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _repairNotesController,
                decoration: const InputDecoration(
                  labelText: '维修要求',
                  alignLabelWithHint: true,
                ),
                maxLines: 2,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: '备注',
                  alignLabelWithHint: true,
                ),
                maxLines: 2,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ElevatedButton(
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? '保存中...' : '保存'),
        ),
        const SizedBox(height: AppSpacing.xl),
      ],
    );
  }
}
