import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/network/api_client.dart' show ApiResponse;
import '../../../models/overhaul/overhaul_order.dart';
import '../../../services/overhaul_api_service.dart';
import '../../common/app_snackbar.dart';
import '../../common/empty_state.dart';
import '../widgets/evidence_upload_tile.dart';
import '../widgets/overhaul_status_pill.dart';
import '../widgets/signature_pad.dart';

/// 5 号位机主取机位：
/// ① 待通知：短信通知机主（生成内容 → 跳转短信发送 → 确认已发）、登记修完（技术员签字）
/// ② 已通知：确认取机（机主签字 + 取机留证）
/// ③ 维修中：收机留证
class ServicePage extends StatefulWidget {
  const ServicePage({super.key});

  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  final _api = OverhaulApiService();
  final _searchController = TextEditingController();
  Timer? _pollTimer;

  String _activeStatus = OverhaulConstants.statusReadyForPickup;
  List<OverhaulOrder> _orders = [];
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
        OverhaulConstants.statusReadyForPickup,
        OverhaulConstants.statusNotified,
        OverhaulConstants.statusRepairing,
      ];
      final results = await Future.wait(
        statuses.map(
          (status) => _api.listOrders({'status': status, 'limit': '500'}),
        ),
      );
      if (!mounted) return;
      final failed = results
          .where((r) => !r.success)
          .map((r) => r.message)
          .firstOrNull;
      setState(() {
        _orders = results
            .where((r) => r.success)
            .expand((r) => r.data?['orders'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => OverhaulOrder.fromJson(e.cast<String, dynamic>()))
            .toList();
        _loadError = failed;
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
    var list = _orders.where((o) => o.status == _activeStatus).toList();
    if (q.isNotEmpty) {
      list = list
          .where(
            (o) => [
              o.orderNo,
              o.customerName,
              o.customerPhoneMask,
              o.deviceLine,
              o.technicianName,
            ].join(' ').toLowerCase().contains(q),
          )
          .toList();
    }
    return list;
  }

  int _countOf(String status) =>
      _orders.where((o) => o.status == status).length;

  // ===== 短信通知 =====

  Future<void> _showSms(OverhaulOrder order) async {
    final res = await _api.smsNotice(order.id);
    if (!mounted) return;
    if (!res.success) {
      showAppSnackBar(context, res.message ?? '生成短信失败',
          type: SnackBarType.error);
      return;
    }
    final content = res.data?['content']?.toString() ?? '';
    final url = res.data?['url']?.toString() ?? '';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${order.orderNo} 短信通知'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: Theme.of(dialogContext)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Text(content, style: AppText.caption.copyWith(height: 1.6)),
            ),
            SizedBox(height: AppSpacing.md),
            if (url.isNotEmpty)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: QrImageView(
                    data: url,
                    size: 150,
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          if (url.isNotEmpty)
            TextButton(
              onPressed: () async {
                final uri = Uri.tryParse(url);
                if (uri != null && await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                } else {
                  Clipboard.setData(ClipboardData(text: content));
                  if (dialogContext.mounted) {
                    showAppSnackBar(dialogContext, '已复制短信内容',
                        type: SnackBarType.success);
                  }
                }
              },
              child: const Text('发送短信'),
            ),
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: content));
              showAppSnackBar(dialogContext, '已复制短信内容',
                  type: SnackBarType.success);
            },
            child: const Text('复制内容'),
          ),
          ElevatedButton(
            onPressed: () async {
              final confirm = await _api.smsConfirm(order.id);
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              if (!mounted) return;
              if (confirm.success) {
                showAppSnackBar(context, '已标记为已通知',
                    type: SnackBarType.success);
                setState(() => _activeStatus = OverhaulConstants.statusNotified);
                _load();
              } else {
                showAppSnackBar(context, confirm.message ?? '操作失败',
                    type: SnackBarType.error);
              }
            },
            child: const Text('确认已发送'),
          ),
        ],
      ),
    );
  }

  // ===== 登记修完（技术员签字） =====

  Future<void> _openStaffComplete(OverhaulOrder order) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _StaffCompleteSheet(order: order),
    );
    if (ok == true) {
      _load();
    }
  }

  // ===== 确认取机（机主签字） =====

  Future<void> _openPickup(OverhaulOrder order) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _PickupSheet(order: order),
    );
    if (ok == true) {
      _load();
    }
  }

  // ===== 收机留证 =====

  Future<void> _uploadReceiveEvidence(OverhaulOrder order) async {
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
            Text('收机留证 · ${order.orderNo}', style: AppText.title),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '接到修好的机器先检查整体有无划痕损伤，发现后拍照留存。',
              style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.md),
            EvidenceUploadTile(
              orderId: order.id,
              node: OverhaulConstants.nodeReceive,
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
      (OverhaulConstants.statusReadyForPickup, '待通知'),
      (OverhaulConstants.statusNotified, '已通知'),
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
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppTheme.errorRed.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Text(
                '5号位须知：①修好的机器先发短信通知机主，并检查有无划痕损伤；②交机时务必提醒机主确认责任归属。',
                style: AppText.captionSm.copyWith(
                  color: AppTheme.errorRed,
                  height: 1.5,
                ),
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
                hintText: '搜索编号、姓名、手机号、设备',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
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
                        child: InkWell(
                          onTap: () => setState(() => _activeStatus = tab.$1),
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.sm,
                            ),
                            decoration: BoxDecoration(
                              color: _activeStatus == tab.$1
                                  ? AppTheme.primaryBlue
                                      .withValues(alpha: 0.14)
                                  : Colors.transparent,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.card),
                              border: Border.all(
                                color: _activeStatus == tab.$1
                                    ? AppTheme.primaryBlue
                                        .withValues(alpha: 0.4)
                                    : Colors.transparent,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                '${tab.$2} ${_countOf(tab.$1)}',
                                style: AppText.captionSm.copyWith(
                                  fontWeight: _activeStatus == tab.$1
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: _activeStatus == tab.$1
                                      ? AppTheme.primaryBlue
                                      : Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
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
                              icon: Icons.inbox_rounded,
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
                              .map((order) => _ServiceOrderCard(
                                    order: order,
                                    onSms: _showSms,
                                    onComplete: _openStaffComplete,
                                    onPickup: _openPickup,
                                    onReceiveEvidence: _uploadReceiveEvidence,
                                  ))
                              .toList(),
                        ),
            ),
          ),
        ],
    );
  }
}

class _ServiceOrderCard extends StatelessWidget {
  const _ServiceOrderCard({
    required this.order,
    required this.onSms,
    required this.onComplete,
    required this.onPickup,
    required this.onReceiveEvidence,
  });

  final OverhaulOrder order;
  final void Function(OverhaulOrder) onSms;
  final void Function(OverhaulOrder) onComplete;
  final void Function(OverhaulOrder) onPickup;
  final void Function(OverhaulOrder) onReceiveEvidence;

  @override
  Widget build(BuildContext context) {
    final smsUnsent = order.isReadyForPickup && !order.smsSent;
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
                  if (smsUnsent) ...[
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
                      child: Text(
                        '未通知',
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
                    '技术员：${order.technicianName.isEmpty ? '未分配' : order.technicianName}',
                    style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(order.deviceLine, style: AppText.body),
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
              const SizedBox(height: AppSpacing.sm),
              _buildActions(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    if (order.isReadyForPickup) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => onSms(order),
              child: Text(
                order.smsSent ? '短信通知 · 已生成' : '短信通知',
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: ElevatedButton(
              onPressed: () => onPickup(order),
              child: const Text('确认取机'),
            ),
          ),
        ],
      );
    }
    if (order.isNotified) {
      return Row(
        children: [
          Expanded(
            child: Text(
              '已通知机主取机',
              style: AppText.captionSm.copyWith(
                color: AppTheme.accentColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => onPickup(order),
            child: const Text('确认取机'),
          ),
        ],
      );
    }
    // 维修中
    return Row(
      children: [
        Expanded(
          child: Text(
            '维修进行中',
            style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
        OutlinedButton(
          onPressed: () => onReceiveEvidence(order),
          child: Text(
            '收机留证${order.evidenceCount(OverhaulConstants.nodeReceive) > 0 ? ' · 已存${order.evidenceCount(OverhaulConstants.nodeReceive)}' : ''}',
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        ElevatedButton(
          onPressed: () => onComplete(order),
          child: const Text('登记修完'),
        ),
      ],
    );
  }
}

/// 登记修完弹层：诊断/方案/结果 + 技术员签字（staff_complete_repair）
class _StaffCompleteSheet extends StatefulWidget {
  const _StaffCompleteSheet({required this.order});

  final OverhaulOrder order;

  @override
  State<_StaffCompleteSheet> createState() => _StaffCompleteSheetState();
}

class _StaffCompleteSheetState extends State<_StaffCompleteSheet> {
  final _api = OverhaulApiService();
  final _formKey = GlobalKey<FormState>();
  final _signatureKey = GlobalKey<SignaturePadState>();
  final _diagnosisController = TextEditingController();
  final _solutionController = TextEditingController();
  final _notesController = TextEditingController();
  String _result = 'fixed';
  bool _submitting = false;

  @override
  void dispose() {
    _diagnosisController.dispose();
    _solutionController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    final signature = _signatureKey.currentState?.signatureDataUrl;
    if (signature == null || signature.isEmpty) {
      showAppSnackBar(context, '请先完成技术员签字', type: SnackBarType.error);
      return;
    }
    setState(() => _submitting = true);
    try {
      final ApiResponse<dynamic> res = await _api.staffCompleteRepair(
        orderId: widget.order.id,
        diagnosis: _diagnosisController.text.trim(),
        solution: _solutionController.text.trim(),
        result: _result,
        notes: _notesController.text.trim(),
        technicianSignature: signature,
      );
      if (!mounted) return;
      if (res.success) {
        Navigator.of(context).pop(true);
      } else {
        showAppSnackBar(context, res.message ?? '登记失败', type: SnackBarType.error);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.6,
        maxChildSize: 0.98,
        expand: false,
        builder: (context, scrollController) => Form(
          key: _formKey,
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Row(
                children: [
                  Text(
                    '登记修完 · ${widget.order.orderNo}',
                    style: AppText.title,
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _diagnosisController,
                decoration: const InputDecoration(
                  labelText: '故障诊断 *',
                  alignLabelWithHint: true,
                ),
                maxLines: 3,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请填写故障诊断' : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _solutionController,
                decoration: const InputDecoration(
                  labelText: '解决方案 *',
                  alignLabelWithHint: true,
                ),
                maxLines: 3,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请填写解决方案' : null,
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _result,
                decoration: const InputDecoration(labelText: '维修结果'),
                items: OverhaulConstants.repairResultLabels.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _result = v);
                },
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
              const SizedBox(height: AppSpacing.md),
              SignaturePad(
                key: _signatureKey,
                label: '技术员签字',
                onChanged: (_) {},
              ),
              const SizedBox(height: AppSpacing.lg),
              ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: Text(_submitting ? '登记中...' : '登记修完'),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }
}

/// 确认取机弹层：机主签字 + 取机留证（orders.pickup）
class _PickupSheet extends StatefulWidget {
  const _PickupSheet({required this.order});

  final OverhaulOrder order;

  @override
  State<_PickupSheet> createState() => _PickupSheetState();
}

class _PickupSheetState extends State<_PickupSheet> {
  final _api = OverhaulApiService();
  final _signatureKey = GlobalKey<SignaturePadState>();
  final _notesController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final signature = _signatureKey.currentState?.signatureDataUrl;
    if (signature == null || signature.isEmpty) {
      showAppSnackBar(context, '请先完成机主签字', type: SnackBarType.error);
      return;
    }
    setState(() => _submitting = true);
    try {
      final res = await _api.pickup(
        orderId: widget.order.id,
        customerSignature: signature,
        notes: _notesController.text.trim(),
      );
      if (!mounted) return;
      if (res.success) {
        Navigator.of(context).pop(true);
      } else {
        showAppSnackBar(context, res.message ?? '确认取机失败',
            type: SnackBarType.error);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.6,
        maxChildSize: 0.98,
        expand: false,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Row(
              children: [
                Text(
                  '确认取机 · ${widget.order.orderNo}',
                  style: AppText.title,
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppTheme.warningOrange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Text(
                '交机给机主时务必提醒机主确认责任归属。请机主在下方签字确认取机。',
                style: AppText.captionSm.copyWith(
                  color: AppTheme.warningOrange,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SignaturePad(
              key: _signatureKey,
              label: '机主签字',
              onChanged: (_) {},
            ),
            const SizedBox(height: AppSpacing.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('取机留证（可选）', style: AppText.titleSm),
                    const SizedBox(height: AppSpacing.sm),
                    EvidenceUploadTile(
                      orderId: widget.order.id,
                      node: OverhaulConstants.nodeReturn,
                      maxImages: 4,
                      buttonLabel: '拍照上传',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _notesController,
              decoration: const InputDecoration(
                labelText: '备注（可选）',
                alignLabelWithHint: true,
              ),
              maxLines: 2,
            ),
            const SizedBox(height: AppSpacing.lg),
            ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: Text(_submitting ? '确认中...' : '确认取机'),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }
}
