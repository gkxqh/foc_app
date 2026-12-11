import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../fy/fy.dart';
import '../../../models/overhaul/overhaul_directory.dart';
import '../../../models/overhaul/overhaul_order.dart';
import '../../../services/overhaul_api_service.dart';
import '../widgets/evidence_upload_tile.dart';
import '../widgets/overhaul_fy_kit.dart';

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
    final technician = await showFySheet<OverhaulTechnician>(
      context,
      en: 'TECHNICIANS',
      title: order.isWaitingAssignment ? '分配技术员' : '转单 · ${order.orderNo}',
      children: [
        _TechnicianPicker(
          technicians: _technicians,
          currentTechId: order.technicianId,
        ),
      ],
    );
    if (technician == null) return;
    final res = await _api.assignOrder(order.id, technician.id);
    if (!mounted) return;
    if (res.success) {
      showFyToast(
        context,
        '${order.orderNo} 已${order.status == OverhaulConstants.statusWaitingAssignment ? '分配' : '转单'}给 ${technician.displayName}',
        tone: FyTone.ok,
      );
      _load();
    } else {
      showFyToast(context, res.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  Future<void> _showClaimQr(OverhaulOrder order) async {
    final res = await _api.claimLink(order.id);
    if (!mounted) return;
    final url = res.data?['url']?.toString() ?? '';
    if (!res.success || url.isEmpty) {
      showFyToast(context, res.message ?? '生成领取链接失败', tone: FyTone.danger);
      return;
    }
    await showFySheet<void>(
      context,
      en: 'CLAIM QR',
      title: '${order.orderNo} 领取二维码',
      children: [
        // 二维码是资料展示区：直角细线框白底，不切角
        Center(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: FyColors.of(context).rule),
            ),
            child: QrImageView(
              data: url,
              size: 220,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: FyMono('技术员扫码即可领取本工单（6 号位出示）', size: 11),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FyButton(
                '复制链接',
                kind: FyButtonKind.ghost,
                expand: true,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: url));
                  showFyToast(context, '领取链接已复制', tone: FyTone.ok);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FyButton(
                '关闭',
                kind: FyButtonKind.ghost,
                expand: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _uploadDispatchEvidence(OverhaulOrder order) async {
    await showFySheet<void>(
      context,
      en: 'EVIDENCE',
      title: '派单留证 · ${order.orderNo}',
      children: [
        EvidenceUploadTile(
          orderId: order.id,
          node: OverhaulConstants.nodeDispatch,
          maxImages: 4,
          onUploaded: _load,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const tabs = [
      (OverhaulConstants.statusWaitingAssignment, '待分配'),
      (OverhaulConstants.statusAssigned, '已分配'),
      (OverhaulConstants.statusRepairing, '维修中'),
    ];
    final activeIndex = tabs.indexWhere((t) => t.$1 == _activeStatus);
    final filtered = _filtered;
    final c = FyColors.of(context);

    return FyPage(
      en: 'DISPATCH',
      title: '技术员取机 · 6 号位',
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
            child: FySearchField(
              controller: _searchController,
              hint: '搜索编号、姓名、手机号、设备、故障',
              onChanged: (_) => setState(() {}),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: FySegmented(
              options: [for (final t in tabs) t.$2],
              current: activeIndex < 0 ? 0 : activeIndex,
              onChanged: (i) =>
                  setState(() => _activeStatus = tabs[i].$1),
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
                              .map(
                                (order) => FyOverhaulOrderCard(
                                  order: order,
                                  onTap: () => _openAssign(order),
                                  trailing: [
                                    Expanded(
                                      child: FyButton(
                                        order.isWaitingAssignment
                                            ? '分配技术员'
                                            : '转单',
                                        kind: FyButtonKind.ghost,
                                        expand: true,
                                        onPressed: () => _openAssign(order),
                                      ),
                                    ),
                                    if (order.isWaitingAssignment) ...[
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: FyButton(
                                          '二维码',
                                          kind: FyButtonKind.ghost,
                                          expand: true,
                                          onPressed: () =>
                                              _showClaimQr(order),
                                        ),
                                      ),
                                    ],
                                    if (order.isWaitingAssignment) ...[
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: FyButton(
                                          '派单留证${order.evidenceCount(OverhaulConstants.nodeDispatch) > 0 ? ' · 已存${order.evidenceCount(OverhaulConstants.nodeDispatch)}' : ''}',
                                          kind: FyButtonKind.ghost,
                                          expand: true,
                                          onPressed: () =>
                                              _uploadDispatchEvidence(order),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              )
                              .toList(),
                        ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 技术员选择面板内容（搜索 + 单选），置于 showFySheet 内
class _TechnicianPicker extends StatefulWidget {
  const _TechnicianPicker({
    required this.technicians,
    required this.currentTechId,
  });

  final List<OverhaulTechnician> technicians;
  final int currentTechId;

  @override
  State<_TechnicianPicker> createState() => _TechnicianPickerState();
}

class _TechnicianPickerState extends State<_TechnicianPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FySearchField(
          hint: '搜索技术员（昵称 / 手机号 / 校区）',
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
        ),
        const SizedBox(height: 6),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: FyEmpty('没有匹配的技术员'),
          )
        else
          for (final tech in filtered)
            FyPressRow(
              current: tech.id == widget.currentTechId,
              onTap: () => Navigator.of(context).pop(tech),
              padding:
                  const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tech.displayName,
                          style: FyType.text(
                            15,
                            weight:
                                tech.id == widget.currentTechId ? 600 : 400,
                            color: c.ink,
                          ),
                        ),
                        FyMono(
                          [
                            if (tech.campus.isNotEmpty) tech.campus,
                            if (tech.phone.isNotEmpty) tech.phone,
                          ].join(' · '),
                          size: 11,
                        ),
                      ],
                    ),
                  ),
                  if (tech.id == widget.currentTechId) const FyTag('当前'),
                ],
              ),
            ),
      ],
    );
  }
}
