import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/network/api_client.dart' show ApiResponse;
import '../../../fy/fy.dart';
import '../../../models/overhaul/overhaul_order.dart';
import '../../../services/overhaul_api_service.dart';
import '../widgets/evidence_upload_tile.dart';
import '../widgets/overhaul_fy_kit.dart';
import '../widgets/signature_edit_page.dart';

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
      showFyToast(context, res.message ?? '生成短信失败', tone: FyTone.danger);
      return;
    }
    final content = res.data?['content']?.toString() ?? '';
    final url = res.data?['url']?.toString() ?? '';

    await showFySheet<void>(
      context,
      en: 'SMS',
      title: '${order.orderNo} 短信通知',
      children: [
        // 短信内容是资料展示区：直角细线框
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: FyColors.of(context).panel2,
            border: Border.all(color: FyColors.of(context).rule),
          ),
          child: Text(
            content,
            style: FyType.text(13, color: FyColors.of(context).ink, height: 1.6),
          ),
        ),
        if (url.isNotEmpty) ...[
          const SizedBox(height: 14),
          Center(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: FyColors.of(context).rule),
              ),
              child: QrImageView(
                data: url,
                size: 150,
                backgroundColor: Colors.white,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (url.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FyButton(
              '发送短信',
              icon: Icons.sms_outlined,
              expand: true,
              onPressed: () => _launchSms(order, content, url),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: FyButton(
            '复制内容',
            kind: FyButtonKind.ghost,
            expand: true,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: content));
              showFyToast(context, '已复制短信内容', tone: FyTone.ok);
            },
          ),
        ),
        FyButton(
          '确认已发送',
          expand: true,
          onPressed: () => _confirmSmsSent(order),
        ),
      ],
    );
  }

  /// 跳转系统短信发送；跳不了就退回复制内容
  Future<void> _launchSms(
    OverhaulOrder order,
    String content,
    String url,
  ) async {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      Clipboard.setData(ClipboardData(text: content));
      if (mounted) showFyToast(context, '已复制短信内容', tone: FyTone.ok);
    }
  }

  Future<void> _confirmSmsSent(OverhaulOrder order) async {
    final confirm = await _api.smsConfirm(order.id);
    if (!mounted) return;
    if (confirm.success) {
      Navigator.of(context).pop();
      showFyToast(context, '已标记为已通知', tone: FyTone.ok);
      setState(() => _activeStatus = OverhaulConstants.statusNotified);
      _load();
    } else {
      showFyToast(context, confirm.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  // ===== 登记修完（技术员签字） =====

  Future<void> _openStaffComplete(OverhaulOrder order) async {
    final ok = await showFySheet<bool>(
      context,
      en: 'COMPLETE',
      title: '登记修完 · ${order.orderNo}',
      children: [_StaffCompleteForm(order: order)],
    );
    if (ok == true) {
      _load();
    }
  }

  // ===== 确认取机（机主签字） =====

  /// 取机前核对：未通知先警示 + 责任归属告知（文案对齐网页端）
  Future<void> _openPickup(OverhaulOrder order) async {
    final unsent = order.isReadyForPickup && !order.smsSent;
    final ok = await showFyConfirm(
      context,
      en: 'PICKUP CHECK',
      title: '确认取机前核对',
      body: unsent
          ? '该机主尚未收到短信通知。\n\n交机时务必提醒机主确认责任归属：请机主当面检查设备外观与功能，确认无误后由机主签字。'
          : '交机时务必提醒机主确认责任归属：请机主当面检查设备外观与功能，确认无误后由机主签字。',
      confirmText: '继续取机',
      cancelText: '返回',
    );
    if (!ok || !mounted) return;
    final done = await showFySheet<bool>(
      context,
      en: 'PICKUP',
      title: '确认取机 · ${order.orderNo}',
      children: [_PickupForm(order: order)],
    );
    if (done == true) {
      _load();
    }
  }

  // ===== 收机留证 =====

  Future<void> _uploadReceiveEvidence(OverhaulOrder order) async {
    await showFySheet<void>(
      context,
      en: 'EVIDENCE',
      title: '收机留证 · ${order.orderNo}',
      children: [
        FyMono(
          '接到修好的机器先检查整体有无划痕损伤，发现后拍照留存。',
          size: 11,
        ),
        const SizedBox(height: 12),
        EvidenceUploadTile(
          orderId: order.id,
          node: OverhaulConstants.nodeReceive,
          maxImages: 4,
          onUploaded: _load,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const tabs = [
      (OverhaulConstants.statusReadyForPickup, '待通知'),
      (OverhaulConstants.statusNotified, '已通知'),
      (OverhaulConstants.statusRepairing, '维修中'),
    ];
    final activeIndex = tabs.indexWhere((t) => t.$1 == _activeStatus);
    final filtered = _filtered;
    final c = FyColors.of(context);

    return FyPage(
      en: 'PICKUP',
      title: '送还与取机 · 5 号位',
      body: Column(
        children: [
          if (_loadError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: FyNotice(
                '$_loadError（部分队列可能不完整，点击刷新重试）',
                tone: FyTone.danger,
                onTap: () => _load(),
                actionLabel: '刷新',
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FyNotice(
              '5号位须知：①修好的机器先发短信通知机主，并检查有无划痕损伤；②交机时务必提醒机主确认责任归属。',
              tone: FyTone.warn,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FySearchField(
              controller: _searchController,
              hint: '搜索编号、姓名、手机号、设备',
              onChanged: (_) => setState(() {}),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: FySegmented(
              options: [
                for (final t in tabs) '${t.$2} ${_countOf(t.$1)}',
              ],
              current: activeIndex < 0 ? 0 : activeIndex,
              onChanged: (i) => setState(() => _activeStatus = tabs[i].$1),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              color: c.accent,
              backgroundColor: c.panel,
              child: _loading && _orders.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: [
                        for (var i = 0; i < 5; i++)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: FySkeleton(height: 72),
                          ),
                      ],
                    )
                  : filtered.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: FyEmpty(
                                '暂无任务',
                                subtitle: '下拉刷新或切换状态查看',
                              ),
                            ),
                          ],
                        )
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                          children: filtered
                              .map((order) => _buildCard(order))
                              .toList(),
                        ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(OverhaulOrder order) {
    final smsUnsent = order.isReadyForPickup && !order.smsSent;
    List<Widget> trailing;
    VoidCallback onTap;
    if (order.isReadyForPickup) {
      onTap = () => _showSms(order);
      trailing = [
        Expanded(
          child: FyButton(
            order.smsSent ? '短信通知 · 已生成' : '短信通知',
            kind: FyButtonKind.ghost,
            expand: true,
            onPressed: () => _showSms(order),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FyButton(
            '确认取机',
            expand: true,
            onPressed: () => _openPickup(order),
          ),
        ),
      ];
    } else if (order.isNotified) {
      onTap = () => _openPickup(order);
      trailing = [
        Expanded(
          child: FyMono('已通知机主取机', size: 11),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FyButton(
            '确认取机',
            expand: true,
            onPressed: () => _openPickup(order),
          ),
        ),
      ];
    } else {
      // 维修中
      onTap = () => _uploadReceiveEvidence(order);
      trailing = [
        Expanded(
          child: FyButton(
            '收机留证${order.evidenceCount(OverhaulConstants.nodeReceive) > 0 ? ' · 已存${order.evidenceCount(OverhaulConstants.nodeReceive)}' : ''}',
            kind: FyButtonKind.ghost,
            expand: true,
            onPressed: () => _uploadReceiveEvidence(order),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FyButton(
            '登记修完',
            expand: true,
            onPressed: () => _openStaffComplete(order),
          ),
        ),
      ];
    }
    return FyOverhaulOrderCard(
      order: order,
      onTap: onTap,
      trailing: [
        if (smsUnsent) ...[
          FyTag('未通知', tone: FyTone.warn),
          const SizedBox(width: 8),
        ],
        ...trailing,
      ],
    );
  }
}

/// 登记修完面板内容：诊断/方案/结果 + 技术员签字（staff_complete_repair）
class _StaffCompleteForm extends StatefulWidget {
  const _StaffCompleteForm({required this.order});

  final OverhaulOrder order;

  @override
  State<_StaffCompleteForm> createState() => _StaffCompleteFormState();
}

class _StaffCompleteFormState extends State<_StaffCompleteForm> {
  final _api = OverhaulApiService();
  final _diagnosisController = TextEditingController();
  final _solutionController = TextEditingController();
  final _notesController = TextEditingController();
  String _result = 'fixed';
  String? _signature;
  bool _submitting = false;

  @override
  void dispose() {
    _diagnosisController.dispose();
    _solutionController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (_diagnosisController.text.trim().isEmpty) {
      showFyToast(context, '请填写故障诊断', tone: FyTone.danger);
      return;
    }
    if (_solutionController.text.trim().isEmpty) {
      showFyToast(context, '请填写解决方案', tone: FyTone.danger);
      return;
    }
    final signature = _signature;
    if (signature == null || signature.isEmpty) {
      showFyToast(context, '请先完成技术员签字', tone: FyTone.danger);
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
        showFyToast(context, res.message ?? '登记失败', tone: FyTone.danger);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _sign() async {
    final url = await SignatureEditPage.push(context, label: '技术员签字');
    if (url != null && mounted) setState(() => _signature = url);
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FyField(
          controller: _diagnosisController,
          label: '故障诊断 *',
          maxLines: 3,
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _solutionController,
          label: '解决方案 *',
          maxLines: 3,
        ),
        const SizedBox(height: 12),
        FySelect(
          label: '维修结果',
          options: OverhaulConstants.repairResultLabels.values.toList(),
          value:
              OverhaulConstants.repairResultLabels[_result] ?? '已修复',
          onChanged: (v) {
            final entry = OverhaulConstants.repairResultLabels.entries
                .where((e) => e.value == v)
                .firstOrNull;
            if (entry != null) setState(() => _result = entry.key);
          },
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _notesController,
          label: '备注',
          maxLines: 2,
        ),
        const SizedBox(height: 12),
        // 签字是可点入的操作项
        FyPressRow(
          onTap: _submitting ? null : _sign,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: Row(
            children: [
              Text(
                '技术员签字 *',
                style: FyType.text(14, weight: 500, color: c.ink2),
              ),
              const Spacer(),
              if (_signature != null) ...[
                FyTag('已签字', tone: FyTone.ok),
                const SizedBox(width: 8),
              ],
              FyMono(_signature == null ? '去签字 ›' : '重新签字 ›', size: 12),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FyButton(
          _submitting ? '登记中...' : '登记修完',
          large: true,
          expand: true,
          busy: _submitting,
          onPressed: _submitting ? null : _submit,
        ),
      ],
    );
  }
}

/// 确认取机面板内容：机主签字 + 取机留证（orders.pickup）
class _PickupForm extends StatefulWidget {
  const _PickupForm({required this.order});

  final OverhaulOrder order;

  @override
  State<_PickupForm> createState() => _PickupFormState();
}

class _PickupFormState extends State<_PickupForm> {
  final _api = OverhaulApiService();
  final _notesController = TextEditingController();
  String? _signature;
  bool _submitting = false;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final signature = _signature;
    if (signature == null || signature.isEmpty) {
      showFyToast(context, '请先完成机主签字', tone: FyTone.danger);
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
        showFyToast(context, res.message ?? '确认取机失败', tone: FyTone.danger);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _sign() async {
    final url = await SignatureEditPage.push(context, label: '机主签字');
    if (url != null && mounted) setState(() => _signature = url);
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FyPressRow(
          onTap: _submitting ? null : _sign,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: Row(
            children: [
              Text(
                '机主签字 *',
                style: FyType.text(14, weight: 500, color: c.ink2),
              ),
              const Spacer(),
              if (_signature != null) ...[
                FyTag('已签字', tone: FyTone.ok),
                const SizedBox(width: 8),
              ],
              FyMono(_signature == null ? '去签字 ›' : '重新签字 ›', size: 12),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 取机留证是资料区标题 + 上传块
        Text(
          '取机留证（可选）',
          style: FyType.text(14, weight: 500, color: c.ink2),
        ),
        const SizedBox(height: 10),
        EvidenceUploadTile(
          orderId: widget.order.id,
          node: OverhaulConstants.nodeReturn,
          maxImages: 4,
          buttonLabel: '拍照上传',
        ),
        const SizedBox(height: 12),
        FyField(
          controller: _notesController,
          label: '备注（可选）',
          maxLines: 2,
        ),
        const SizedBox(height: 16),
        FyButton(
          _submitting ? '确认中...' : '确认取机',
          large: true,
          expand: true,
          busy: _submitting,
          onPressed: _submitting ? null : _submit,
        ),
      ],
    );
  }
}
