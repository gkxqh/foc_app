import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../fy/fy.dart';
import '../../../models/overhaul/overhaul_directory.dart';
import '../../../models/overhaul/overhaul_models.dart';
import '../../../models/overhaul/overhaul_order.dart';
import '../../../providers/overhaul_provider.dart';
import '../../../services/overhaul_api_service.dart';
import '../widgets/evidence_thumb.dart';
import '../widgets/overhaul_fy_kit.dart';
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

    return FyPage(
      en: 'OVERHAUL ADMIN',
      title: '大修管理后台',
      actions: [
        FyIconButton(
          icon: Icons.swap_horiz,
          label: '切换身份',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FySegmented(
              options: _tabLabels,
              current: _tabIndex,
              onChanged: (i) => setState(() => _tabIndex = i),
            ),
          ),
          if (staff?.role != 'admin')
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: FyNotice(
                '当前为「${staff?.label ?? ''}」身份，仅可查看',
                tone: FyTone.warn,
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
  Timer? _searchDebounce;

  List<OverhaulActivity> _activities = [];
  int? _selectedActivityId;
  String _status = '';
  bool _trash = false;
  String _query = '';
  List<OverhaulOrder> _orders = [];
  bool _loading = true;
  int _totalMatched = 0;
  bool _truncated = false;

  // 删除审计（orders.deletions）
  bool _showDeletions = false;
  bool _deletionsLoading = false;
  List<Map<String, dynamic>> _deletions = const [];

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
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
      showFyToast(context, res.message ?? '活动加载失败', tone: FyTone.danger);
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

  void _submitSearch(String query) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() => _query = query.trim());
      _loadOrders();
    });
  }

  Future<void> _loadDeletions() async {
    setState(() => _deletionsLoading = true);
    final res = await _api.deletions();
    if (!mounted) return;
    setState(() {
      _deletions = (res.data?['records'] as List?)
              ?.whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList() ??
          const [];
      _deletionsLoading = false;
    });
    if (!res.success) {
      showFyToast(context, res.message ?? '删除记录加载失败', tone: FyTone.danger);
    }
  }

  void _toggleDeletions() {
    final opening = !_showDeletions;
    setState(() => _showDeletions = opening);
    if (opening && _deletions.isEmpty && !_deletionsLoading) _loadDeletions();
  }

  String _activityLabel(OverhaulActivity a) =>
      '${a.name}${a.getIsCurrent ? ' · 当前' : ''}${a.getIsLocked ? ' · 已锁定' : ''}';

  Future<void> _openDetail(OverhaulOrder order) async {
    final res = await _api.orderDetail(order.id);
    if (!mounted) return;
    if (!res.success || res.data == null) {
      showFyToast(context, res.message ?? '详情加载失败', tone: FyTone.danger);
      return;
    }
    await showFySheet<void>(
      context,
      en: 'ORDER DETAIL',
      title: '订单 NO.${order.orderNo}',
      children: [
        Builder(
          builder: (sheetContext) => _OrderDetailView(
            detail: res.data!,
            onEdit: () {
              Navigator.of(sheetContext).pop();
              _openEdit(order);
            },
            onClose: () => Navigator.of(sheetContext).pop(),
          ),
        ),
      ],
    );
  }

  Future<void> _openEdit(OverhaulOrder order) async {
    final res = await _api.orderDetail(order.id);
    if (!mounted) return;
    if (!res.success || res.data == null) {
      showFyToast(context, res.message ?? '加载失败', tone: FyTone.danger);
      return;
    }
    final changed = await showFySheet<bool>(
      context,
      en: 'EDIT ORDER',
      title: '编辑 NO.${order.orderNo}',
      children: [
        Builder(
          builder: (sheetContext) => _OrderEditSheet(
            order: res.data!.order,
            onSaved: () => Navigator.of(sheetContext).pop(true),
          ),
        ),
      ],
    );
    if (changed == true) _loadOrders();
  }

  Future<void> _cancelOrder(OverhaulOrder order) async {
    final reason = await _promptText(
      title: '取消工单 NO.${order.orderNo}',
      label: '取消原因',
      confirmText: '取消工单',
      danger: true,
    );
    if (reason == null) return;
    final res = await _api.cancelOrder(orderId: order.id, reason: reason);
    if (!mounted) return;
    if (res.success) {
      showFyToast(context, '工单已取消');
      _loadOrders();
    } else {
      showFyToast(context, res.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  Future<void> _deleteOrder(OverhaulOrder order) async {
    final reason = await _promptText(
      title: '删除工单 NO.${order.orderNo}',
      label: '删除原因（进入回收站，可恢复）',
      confirmText: '删除',
      danger: true,
    );
    if (reason == null) return;
    final res = await _api.deleteOrder(orderId: order.id, reason: reason);
    if (!mounted) return;
    if (res.success) {
      showFyToast(context, '已移入回收站');
      _loadOrders();
    } else {
      showFyToast(context, res.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  Future<void> _restoreOrder(OverhaulOrder order) async {
    final res = await _api.restoreOrder(order.id);
    if (!mounted) return;
    if (res.success) {
      showFyToast(context, '已恢复');
      _loadOrders();
    } else {
      showFyToast(context, res.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  Future<void> _purgeOrder(OverhaulOrder order) async {
    final input = await _promptText(
      title: '彻底删除 NO.${order.orderNo}',
      label: '请输入完整工单编号确认（不可恢复）',
      confirmText: '彻底删除',
      danger: true,
      mustMatch: order.orderNo,
    );
    if (input == null) return;
    final res = await _api.purgeOrder(orderId: order.id, orderNo: input);
    if (!mounted) return;
    if (res.success) {
      showFyToast(context, '已彻底删除');
      _loadOrders();
    } else {
      showFyToast(context, res.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  /// 底部面板输入文字（取消/删除原因；[mustMatch] 时必须输入完整工单编号）。
  Future<String?> _promptText({
    required String title,
    required String label,
    required String confirmText,
    required bool danger,
    String? mustMatch,
  }) async {
    final controller = TextEditingController();
    try {
      return await showFySheet<String>(
        context,
        en: 'CONFIRM',
        title: title,
        children: [
          Builder(
            builder: (sheetContext) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FyField(
                  controller: controller,
                  label: label,
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FyButton(
                        '取消',
                        kind: FyButtonKind.ghost,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FyButton(
                        confirmText,
                        kind: danger
                            ? FyButtonKind.danger
                            : FyButtonKind.primary,
                        onPressed: () {
                          final text = controller.text.trim();
                          if (mustMatch != null && text != mustMatch) {
                            showFyToast(
                              sheetContext,
                              '输入的编号不一致',
                              tone: FyTone.danger,
                            );
                            return;
                          }
                          Navigator.of(sheetContext).pop(text);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    } finally {
      controller.dispose();
    }
  }

  List<Widget> _orderTrailing(OverhaulOrder order) {
    if (_trash) {
      return [
        FyButton(
          '恢复',
          kind: FyButtonKind.ghost,
          onPressed: () => _restoreOrder(order),
        ),
        const SizedBox(width: 8),
        FyButton(
          '彻底删除',
          kind: FyButtonKind.danger,
          onPressed: () => _purgeOrder(order),
        ),
      ];
    }
    return [
      FyButton(
        '编辑',
        kind: FyButtonKind.ghost,
        onPressed: () => _openEdit(order),
      ),
      const SizedBox(width: 8),
      FyButton(
        '取消',
        kind: FyButtonKind.ghost,
        onPressed: () => _cancelOrder(order),
      ),
      const SizedBox(width: 8),
      FyButton(
        '删除',
        kind: FyButtonKind.danger,
        onPressed: () => _deleteOrder(order),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final statusOptions = <(String, String)>[
      ('', '全部状态'),
      ...OverhaulConstants.statusLabels.entries.map((e) => (e.key, e.value)),
    ];
    final selectedActivity =
        _activities.where((a) => a.id == _selectedActivityId).firstOrNull;

    Widget list;
    if (_loading && _orders.isEmpty) {
      list = Column(
        children: [
          FySkeleton(height: 84),
          const SizedBox(height: 10),
          FySkeleton(height: 84),
          const SizedBox(height: 10),
          FySkeleton(height: 84),
        ],
      );
    } else if (_orders.isEmpty) {
      list = FyEmpty(
        _trash ? '回收站是空的' : '暂无订单',
        subtitle: _trash ? null : '切换活动或筛选条件查看',
      );
    } else {
      list = Column(
        children: [
          for (final order in _orders)
            FyOverhaulOrderCard(
              order: order,
              onTap: () => _openDetail(order),
              trailing: _orderTrailing(order),
            ),
        ],
      );
    }

    return FyBody(
      onRefresh: _loadOrders,
      children: [
        if (_activities.isNotEmpty)
          FySelect(
            label: '活动',
            options: _activities.map(_activityLabel).toList(),
            value: selectedActivity != null
                ? _activityLabel(selectedActivity)
                : '',
            onChanged: (label) {
              final match =
                  _activities.where((a) => _activityLabel(a) == label).firstOrNull;
              if (match == null) return;
              setState(() => _selectedActivityId = match.id);
              _loadOrders();
            },
          ),
        const SizedBox(height: 12),
        FySearchField(
          controller: _searchController,
          hint: '关键词 / 单号',
          onChanged: _submitSearch,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (key, label) in statusOptions)
              FyChip(
                label,
                selected: _status == key,
                onTap: (_) {
                  setState(() => _status = key);
                  _loadOrders();
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Flexible(
              child: FyMono(
                _trash
                    ? '回收站'
                    : (_truncated
                        ? '共 $_totalMatched 单 · 仅显示前 ${_orders.length} 条'
                        : '共 $_totalMatched 单'),
                size: 12,
                color: c.dim,
              ),
            ),
            const Spacer(),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() => _trash = !_trash);
                _loadOrders();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FyCheckbox(
                      value: _trash,
                      onChanged: (v) {
                        setState(() => _trash = v);
                        _loadOrders();
                      },
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '回收站',
                      style: FyType.text(14, color: c.ink2),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (!_trash && _truncated) ...[
          const SizedBox(height: 4),
          FyNotice(
            '工单数量超限，仅显示前 ${_orders.length} 条，请缩小筛选范围',
            tone: FyTone.warn,
          ),
        ],
        const SizedBox(height: 10),
        FyDivider(
          label: _showDeletions ? '收起删除记录' : '删除记录',
          expanded: _showDeletions,
          onTap: _toggleDeletions,
        ),
        if (_showDeletions) ...[
          if (_deletionsLoading)
            FySkeleton(height: 64)
          else if (_deletions.isEmpty)
            FyEmpty('暂无删除记录')
          else
            ..._deletions.map(_deletionRow),
        ],
        const SizedBox(height: 6),
        list,
      ],
    );
  }

  Widget _deletionRow(Map<String, dynamic> row) {
    final c = FyColors.of(context);
    final action = row['action']?.toString() ?? '';
    final tone = switch (action) {
      'soft_delete' => FyTone.warn,
      'restore' => FyTone.info,
      _ => FyTone.danger,
    };
    final actionLabel = switch (action) {
      'soft_delete' => '移入回收站',
      'restore' => '恢复',
      _ => '彻底删除',
    };
    final created = row['created_at']?.toString() ?? '';
    final customer =
        '${row['customer_name'] ?? ''} ${row['customer_phone_mask'] ?? ''}'.trim();
    final actor = row['actor_name']?.toString() ?? '—';
    final reason = row['reason']?.toString() ?? '';
    final device = row['device_summary']?.toString() ?? '';
    final note = reason.isNotEmpty ? reason : device;
    final evidenceCount = int.tryParse(
          row['evidence_count']?.toString() ?? '',
        ) ??
        0;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FyTag(actionLabel, tone: tone),
              const SizedBox(width: 8),
              FyMono('NO.${row['order_no'] ?? ''}', size: 12, color: c.ink),
              const Spacer(),
              FyMono(created, size: 11),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  customer.isEmpty ? '—' : customer,
                  style: FyType.text(13, color: c.ink2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              FyMono('操作人 $actor', size: 11),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              evidenceCount > 0 ? '$note · 留证 $evidenceCount 份' : note,
              style: FyType.text(12, color: c.dim, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

/// 订单详情弹层内容：订单信息 / 技术员分配 / 维修记录 / 取机记录 / 留证 / 短信。
class _OrderDetailView extends StatelessWidget {
  const _OrderDetailView({
    required this.detail,
    required this.onEdit,
    required this.onClose,
  });

  final OverhaulOrderDetail detail;
  final VoidCallback onEdit;
  final VoidCallback onClose;

  Widget _kv(String label, String value) =>
      FyKV(label, value.isEmpty ? '未填' : value);

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final order = detail.order;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            OverhaulStatusPill(status: order.status),
            const Spacer(),
            FyMono('NO.${order.orderNo}', size: 12, color: c.ink),
          ],
        ),
        FySection(
          first: true,
          en: 'INFO',
          cn: '订单信息',
          children: [
            _kv('机主', order.ownerLine),
            _kv('手机号', order.customerPhone),
            _kv('备用电话', order.backupPhone),
            _kv('QQ', order.customerQq),
            _kv('性别', order.gender),
            _kv('学院', order.college),
            _kv('宿舍', order.dormitory),
            _kv('学号', order.studentId),
            _kv('设备', order.deviceLine),
            _kv('开机密码', order.bootPassword),
            _kv('外带附件', order.accessories),
            _kv('外观及硬件损坏', order.existingDamage),
            _kv('录入位置', order.stationNo.isEmpty ? '' : '${order.stationNo}号位'),
            _kv('活动', order.activityLine),
            _kv(
              '服务',
              order.serviceTypes.join('、').isEmpty
                  ? ''
                  : order.serviceTypes.join('、'),
            ),
            _kv('保修状态', order.isOutOfWarranty ? '已过保' : '保修期内'),
            _kv('允许重装系统', order.allowReinstallText),
            _kv('允许清空硬盘', order.allowFormatText),
            _kv('重要数据', order.importantData),
            _kv('故障描述', order.problemDescription),
            _kv('维修要求', order.repairNotes),
            _kv('备注', order.notes),
            _kv('创建时间', order.createdAt),
            _kv('更新时间', order.updatedAt),
            _kv('完成时间', order.completedAt.isEmpty ? '未完成' : order.completedAt),
            _kv('取消时间', order.cancelledAt.isEmpty ? '未取消' : order.cancelledAt),
          ],
        ),
        FySection(
          en: 'ASSIGNMENTS',
          cn: '技术员分配',
          children: [
            if (detail.assignments.isEmpty)
              Text('暂无记录', style: FyType.text(13, color: c.dim))
            else
              ...detail.assignments.map(
                (a) => _RecordCard(
                  title: a.technicianName,
                  subtitle: '${a.statusLabel} · ${a.assignedAt}',
                  body: a.notes,
                ),
              ),
          ],
        ),
        FySection(
          en: 'REPAIRS',
          cn: '维修记录',
          children: [
            if (detail.repairRecords.isEmpty)
              Text('暂无记录', style: FyType.text(13, color: c.dim))
            else
              ...detail.repairRecords.map(
                (r) => _RecordCard(
                  title: r.technicianName,
                  subtitle: '${r.resultLabel} · ${r.submittedAt}',
                  body: [
                    '诊断：${r.diagnosis}',
                    '方案：${r.solution}',
                    if (r.notes.isNotEmpty) r.notes,
                  ].join('\n'),
                  signature: r.technicianSignature,
                ),
              ),
          ],
        ),
        FySection(
          en: 'PICKUPS',
          cn: '取机记录',
          children: [
            if (detail.pickupRecords.isEmpty)
              Text('暂无记录', style: FyType.text(13, color: c.dim))
            else
              ...detail.pickupRecords.map(
                (p) => _RecordCard(
                  title: p.pickupTime,
                  subtitle: p.handlerName.isEmpty ? '系统/旧系统' : p.handlerName,
                  body: p.notes,
                  signature: p.customerSignature,
                ),
              ),
          ],
        ),
        FySection(
          en: 'EVIDENCE',
          cn: '留证记录',
          children: [
            if (detail.evidence.isEmpty)
              Text('暂无记录', style: FyType.text(13, color: c.dim))
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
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
                            const SizedBox(height: 4),
                            FyMono(
                              '${e.nodeLabel} ${e.createdAt.length > 10 ? e.createdAt.substring(0, 10) : e.createdAt}',
                              size: 10,
                              maxLines: 2,
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
        FySection(
          en: 'SMS',
          cn: '短信记录',
          children: [
            if (detail.smsLogs.isEmpty)
              Text('暂无记录', style: FyType.text(13, color: c.dim))
            else
              ...detail.smsLogs.map(
                (s) => _RecordCard(
                  title: s.statusLabel,
                  subtitle: s.sentAt.isEmpty ? s.createdAt : s.sentAt,
                  body: '${s.phoneMask} · ${s.content}',
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FyButton('编辑', kind: FyButtonKind.ghost, onPressed: onEdit),
            ),
            const SizedBox(width: 10),
            Expanded(child: FyButton('完成', onPressed: onClose)),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// 详情里的一条记录（分配 / 维修 / 取机 / 短信）：直角细线框。
class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.title,
    required this.subtitle,
    required this.body,
    this.signature,
  });

  final String title;
  final String subtitle;
  final String body;
  final String? signature;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: c.rule)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: FyType.text(14, weight: 600, color: c.ink, height: 1.4),
          ),
          FyMono(subtitle, size: 11),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              body,
              style: FyType.text(13, color: c.ink2, height: 1.5),
            ),
          ],
          if (signature != null && signature!.isNotEmpty) ...[
            const SizedBox(height: 8),
            SignaturePreview(dataUrl: signature!, height: 56),
          ],
        ],
      ),
    );
  }
}

/// 订单编辑弹层内容（可编辑字段对齐网页端 orders.update 表单核心项）。
class _OrderEditSheet extends StatefulWidget {
  const _OrderEditSheet({required this.order, required this.onSaved});

  final OverhaulOrder order;
  final VoidCallback onSaved;

  @override
  State<_OrderEditSheet> createState() => _OrderEditSheetState();
}

class _OrderEditSheetState extends State<_OrderEditSheet> {
  final _api = OverhaulApiService();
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
  String? _nameError;
  String? _phoneError;
  String? _problemError;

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
    if (_submitting) return;
    // 校验对齐原表单规则：姓名、手机号、故障描述必填
    final nameError =
        _nameController.text.trim().isEmpty ? '请输入姓名' : null;
    final phoneError = RegExp(r'^1[3-9]\d{9}$')
            .hasMatch(_phoneController.text.trim())
        ? null
        : '请输入正确的手机号';
    final problemError =
        _problemController.text.trim().isEmpty ? '请填写故障描述' : null;
    setState(() {
      _nameError = nameError;
      _phoneError = phoneError;
      _problemError = problemError;
    });
    if (nameError != null || phoneError != null || problemError != null) {
      return;
    }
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
        widget.onSaved();
      } else {
        showFyToast(context, res.message ?? '保存失败', tone: FyTone.danger);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final statusOptions = OverhaulConstants.statusLabels;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            OverhaulStatusPill(status: widget.order.status),
            const Spacer(),
            FyMono('NO.${widget.order.orderNo}', size: 12, color: c.ink),
          ],
        ),
        const SizedBox(height: 14),
        FyField(
          controller: _nameController,
          label: '机主姓名 *',
          error: _nameError,
          onChanged: (_) {
            if (_nameError != null) setState(() => _nameError = null);
          },
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _phoneController,
          label: '手机号 *',
          keyboardType: TextInputType.phone,
          error: _phoneError,
          onChanged: (_) {
            if (_phoneError != null) setState(() => _phoneError = null);
          },
        ),
        const SizedBox(height: 12),
        FySelect(
          label: '工单状态',
          options: statusOptions.values.toList(),
          value: statusOptions[_status] ?? '',
          onChanged: (label) => setState(
            () =>
                _status = statusOptions.entries
                    .where((e) => e.value == label)
                    .map((e) => e.key)
                    .firstOrNull ??
                '',
          ),
        ),
        const SizedBox(height: 12),
        FySelect(
          label: '录入工位',
          options: const ['1号位 (单号)', '4号位 (双号)'],
          value: _position == '1'
              ? '1号位 (单号)'
              : _position == '4'
              ? '4号位 (双号)'
              : '',
          onChanged: (label) =>
              setState(() => _position = label.startsWith('1') ? '1' : '4'),
        ),
        const SizedBox(height: 12),
        FySelect(
          label: '设备类型',
          options: OverhaulConstants.deviceTypeOptions,
          value: _deviceType,
          onChanged: (v) => setState(() => _deviceType = v),
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _modelController,
          label: '品牌与型号',
        ),
        const SizedBox(height: 12),
        FyField(controller: _collegeController, label: '就读学院'),
        const SizedBox(height: 12),
        FyField(controller: _dormController, label: '居住宿舍'),
        const SizedBox(height: 12),
        FyField(controller: _studentIdController, label: '学号'),
        const SizedBox(height: 12),
        FyField(
          controller: _qqController,
          label: 'QQ号码',
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _backupPhoneController,
          label: '备用联系人手机号',
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 12),
        FySelect(
          label: '性别',
          options: const ['男', '女'],
          value: _genderController.text,
          onChanged: (v) => setState(() => _genderController.text = v),
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _bootPasswordController,
          label: '开机密码',
          helper: '留空则清除服务端记录',
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _accessoriesController,
          label: '外带附件',
          maxLines: 2,
          maxLength: 200,
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _damageController,
          label: '已存在的外观及硬件损坏与缺陷',
          maxLines: 2,
          maxLength: 200,
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _importantDataController,
          label: '需要进行备份的重要数据',
          maxLines: 2,
          maxLength: 200,
        ),
        const SizedBox(height: 12),
        Text('所需服务', style: FyType.text(14, weight: 500, color: c.ink2)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in OverhaulConstants.serviceTypeOptions)
              FyChip(
                t,
                selected: _serviceTypes.contains(t),
                onTap: (selected) => setState(() {
                  selected ? _serviceTypes.add(t) : _serviceTypes.remove(t);
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        FySelect(
          label: '设备保修状态',
          options: const ['已过保', '仍在保修期内'],
          value: _outOfWarranty == 1
              ? '已过保'
              : _outOfWarranty == 0
              ? '仍在保修期内'
              : '',
          onChanged: (v) => setState(() => _outOfWarranty = v == '已过保' ? 1 : 0),
        ),
        const SizedBox(height: 12),
        FySelect(
          label: '允许重装系统',
          options: const ['是', '否'],
          value: _allowReinstall,
          onChanged: (v) => setState(() => _allowReinstall = v),
        ),
        const SizedBox(height: 12),
        FySelect(
          label: '允许清空硬盘',
          options: const ['是', '否'],
          value: _allowFormat,
          onChanged: (v) => setState(() => _allowFormat = v),
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _problemController,
          label: '故障描述 *',
          maxLines: 3,
          error: _problemError,
          onChanged: (_) {
            if (_problemError != null) setState(() => _problemError = null);
          },
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _repairNotesController,
          label: '维修要求',
          maxLines: 2,
        ),
        const SizedBox(height: 12),
        FyField(controller: _notesController, label: '备注', maxLines: 2),
        const SizedBox(height: 16),
        FyButton(
          _submitting ? '保存中...' : '保存',
          expand: true,
          large: true,
          busy: _submitting,
          onPressed: _submitting ? null : _submit,
        ),
      ],
    );
  }
}
