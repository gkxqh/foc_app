import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/overhaul/overhaul_directory.dart';
import '../../../models/overhaul/overhaul_order.dart';
import '../../../services/overhaul_api_service.dart';
import '../../common/app_snackbar.dart';
import '../../common/empty_state.dart';
import '../widgets/evidence_upload_tile.dart';
import '../widgets/overhaul_status_pill.dart';

/// 6 号位技术员取机位：待分配队列 → 分配/转单给技术员（含技术员搜索），
/// 或生成领取二维码供技术员扫码自领；支持派单留证上传。
/// 页面驻留期间 6 秒轮询（App 退后台自动暂停），任一状态加载失败给出可见提示。
class DispatchPage extends StatefulWidget {
  const DispatchPage({super.key});

  @override
  State<DispatchPage> createState() => _DispatchPageState();
}

class _DispatchPageState extends State<DispatchPage> {
  final _api = OverhaulApiService();
  final _searchController = TextEditingController();
  Timer? _pollTimer;

  String _activeStatus = OverhaulConstants.statusWaitingAssignment;
  List<OverhaulOrder> _orders = [];
  List<OverhaulTechnician> _technicians = [];
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state != null && state != AppLifecycleState.resumed) return;
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      const statuses = [
        OverhaulConstants.statusWaitingAssignment,
        OverhaulConstants.statusAssigned,
        OverhaulConstants.statusRepairing,
      ];
      final techRes = await _api.techniciansList();
      final orderResList = await Future.wait(
        statuses.map(
          (status) => _api.listOrders({'status': status, 'limit': '500'}),
        ),
      );
      if (!mounted) return;
      final failed = orderResList
          .where((r) => !r.success)
          .map((r) => r.message)
          .firstOrNull;
      setState(() {
        _technicians = techRes.success ? (techRes.data ?? const []) : [];
        _orders = orderResList
            .where((r) => r.success)
            .expand((r) => r.data?['orders'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => OverhaulOrder.fromJson(e.cast<String, dynamic>()))
            .toList();
        _loadError = failed ?? (techRes.success ? null : techRes.message);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = '加载失败：$e';
        });
      }
    }
  }

  List<OverhaulOrder> get _filtered {
    final q = _searchController.text.trim().toLowerCase();
    var list = _orders
        .where((o) => o.status == _activeStatus)
        .toList();
    if (q.isNotEmpty) {
      list = list
          .where(
            (o) => [
              o.orderNo,
              o.customerName,
              o.customerPhoneMask,
              o.deviceLine,
              o.problemDescription,
              o.technicianName,
            ].join(' ').toLowerCase().contains(q),
          )
          .toList();
    }
    return list;
  }

  Future<void> _openAssign(OverhaulOrder order) async {
    final technician = await showModalBottomSheet<OverhaulTechnician>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => _TechnicianPickerSheet(
          technicians: _technicians,
          currentTechId: order.technicianId,
          scrollController: scrollController,
        ),
      ),
    );
    if (technician == null) return;
    final res = await _api.assignOrder(order.id, technician.id);
    if (!mounted) return;
    if (res.success) {
      showAppSnackBar(
        context,
        '${order.orderNo} 已${order.status == OverhaulConstants.statusWaitingAssignment ? '分配' : '转单'}给 ${technician.displayName}',
        type: SnackBarType.success,
      );
      _load();
    } else {
      showAppSnackBar(context, res.message ?? '操作失败', type: SnackBarType.error);
    }
  }

  Future<void> _showClaimQr(OverhaulOrder order) async {
    final res = await _api.claimLink(order.id);
    if (!mounted) return;
    final url = res.data?['url']?.toString() ?? '';
    if (!res.success || url.isEmpty) {
      showAppSnackBar(context, res.message ?? '生成领取链接失败',
          type: SnackBarType.error);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${order.orderNo} 领取二维码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: QrImageView(
                data: url,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
            SizedBox(height: AppSpacing.sm),
            Text(
              '技术员扫码即可领取本工单（6 号位出示）',
              style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: url));
              showAppSnackBar(dialogContext, '领取链接已复制',
                  type: SnackBarType.success);
            },
            child: const Text('复制链接'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _uploadDispatchEvidence(OverhaulOrder order) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.lg,
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom + AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('派单留证 · ${order.orderNo}', style: AppText.title),
            const SizedBox(height: AppSpacing.md),
            EvidenceUploadTile(
              orderId: order.id,
              node: OverhaulConstants.nodeDispatch,
              maxImages: 4,
              onUploaded: _load,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const tabs = [
      (OverhaulConstants.statusWaitingAssignment, '待分配'),
      (OverhaulConstants.statusAssigned, '已分配'),
      (OverhaulConstants.statusRepairing, '维修中'),
    ];
    final filtered = _filtered;

    // 嵌入值班工作台:不带 Scaffold/AppBar,顶栏由工作台统一提供
    return Column(
      children: [
          if (_loadError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                0,
              ),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppTheme.errorRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      size: 16,
                      color: AppTheme.errorRed,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        '$_loadError（部分队列可能不完整，点击刷新重试）',
                        style: AppText.captionSm.copyWith(
                          color: AppTheme.errorRed,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _load(),
                      child: const Text('刷新'),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              0,
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: '搜索编号、姓名、手机号、设备、故障',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          // 状态分段
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              children: tabs
                  .map(
                    (tab) => Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: tab == tabs.first ? 0 : AppSpacing.xs / 2,
                          right: tab == tabs.last ? 0 : AppSpacing.xs / 2,
                        ),
                        child: _StatusTab(
                          label: tab.$2,
                          selected: _activeStatus == tab.$1,
                          onTap: () => setState(() => _activeStatus = tab.$1),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _loading && _orders.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : filtered.isEmpty
                      ? ListView(
                          children: const [
                            EmptyState(
                              icon: Icons.outbox_rounded,
                              title: '暂无任务',
                              subtitle: '下拉刷新或切换状态查看',
                            ),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                          ),
                          children: filtered
                              .map(
                                (order) => _DispatchOrderCard(
                                  order: order,
                                  onAssign: () => _openAssign(order),
                                  onQr: order.isWaitingAssignment
                                      ? () => _showClaimQr(order)
                                      : null,
                                  onEvidence: order.isWaitingAssignment
                                      ? () => _uploadDispatchEvidence(order)
                                      : null,
                                ),
                              )
                              .toList(),
                        ),
            ),
          ),
        ],
    );
  }
}

class _StatusTab extends StatelessWidget {
  const _StatusTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryBlue.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(
            color: selected
                ? AppTheme.primaryBlue.withValues(alpha: 0.4)
                : Colors.transparent,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: AppText.captionSm.copyWith(
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              color: selected ? AppTheme.primaryBlue : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _DispatchOrderCard extends StatelessWidget {
  const _DispatchOrderCard({
    required this.order,
    required this.onAssign,
    this.onQr,
    this.onEvidence,
  });

  final OverhaulOrder order;
  final VoidCallback onAssign;
  final VoidCallback? onQr;
  final VoidCallback? onEvidence;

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
                  const Spacer(),
                  Text(
                    '${order.stationNo}号位',
                    style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                order.deviceLine,
                style: AppText.body,
              ),
              Text(
                order.ownerLine,
                style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              if (order.problemDescription.isNotEmpty)
                Text(
                  order.problemDescription,
                  style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              if (order.technicianName.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    '当前：${order.technicianName}',
                    style: AppText.captionSm.copyWith(
                      color: AppTheme.primaryBlue,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onAssign,
                      child: Text(
                        order.isWaitingAssignment ? '分配技术员' : '转单',
                      ),
                    ),
                  ),
                  if (onQr != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    OutlinedButton(
                      onPressed: onQr,
                      child: const Text('二维码'),
                    ),
                  ],
                  if (onEvidence != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    OutlinedButton(
                      onPressed: onEvidence,
                      child: Text(
                        '派单留证 ${order.evidenceCount(OverhaulConstants.nodeDispatch) > 0 ? '· 已存${order.evidenceCount(OverhaulConstants.nodeDispatch)}' : ''}',
                      ),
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

/// 技术员选择底部弹层（搜索 + 单选）
class _TechnicianPickerSheet extends StatefulWidget {
  const _TechnicianPickerSheet({
    required this.technicians,
    required this.currentTechId,
    required this.scrollController,
  });

  final List<OverhaulTechnician> technicians;
  final int currentTechId;
  final ScrollController scrollController;

  @override
  State<_TechnicianPickerSheet> createState() => _TechnicianPickerSheetState();
}

class _TechnicianPickerSheetState extends State<_TechnicianPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = _query.isEmpty
        ? widget.technicians
        : widget.technicians
            .where(
              (t) =>
                  t.displayName.toLowerCase().contains(_query) ||
                  t.phone.contains(_query) ||
                  t.campus.contains(_query),
            )
            .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: '搜索技术员（昵称 / 手机号 / 校区）',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const EmptyState(
                  icon: Icons.person_search_rounded,
                  title: '没有匹配的技术员',
                )
              : ListView.builder(
                  controller: widget.scrollController,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final tech = filtered[index];
                    final isCurrent = tech.id == widget.currentTechId;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.card),
                      ),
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
                      title: Text(
                        tech.displayName,
                        style: AppText.body.copyWith(
                          fontWeight: isCurrent ? FontWeight.bold : null,
                        ),
                      ),
                      subtitle: Text(
                        [
                          if (tech.campus.isNotEmpty) tech.campus,
                          if (tech.phone.isNotEmpty) tech.phone,
                        ].join(' · '),
                        style: AppText.captionSm,
                      ),
                      trailing: isCurrent
                          ? const Text(
                              '当前',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.primaryBlue,
                                fontWeight: FontWeight.bold,
                              ),
                            )
                          : null,
                      onTap: () => Navigator.of(context).pop(tech),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
