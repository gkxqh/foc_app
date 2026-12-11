import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../fy/fy.dart';
import '../../../models/overhaul/overhaul_order.dart';
import '../../../services/overhaul_api_service.dart';
import '../widgets/evidence_upload_tile.dart';
import '../widgets/overhaul_status_pill.dart';
import '../widgets/signature_edit_page.dart';
import '../widgets/signature_pad.dart' show SignaturePreview;

/// 技术员工单详情：
/// - assigned：开工前留证上传 +「开始维修」外观确认弹窗
/// - repairing：维修记录表单（诊断/方案/结果/备注）+ 完成留证 + 技术员签字
/// 表单草稿本地自动保存，提交成功后清除；重进自动恢复并提示。
class TechOrderDetailPage extends StatefulWidget {
  const TechOrderDetailPage({super.key, required this.order});

  final OverhaulOrder order;

  @override
  State<TechOrderDetailPage> createState() => _TechOrderDetailPageState();
}

class _TechOrderDetailPageState extends State<TechOrderDetailPage> {
  final _api = OverhaulApiService();
  final _diagnosisController = TextEditingController();
  final _solutionController = TextEditingController();
  final _notesController = TextEditingController();

  late OverhaulOrder _order;
  String _result = 'fixed';
  String? _signatureDataUrl;
  bool _submitting = false;
  bool _draftRestored = false;
  String? _diagnosisError;
  String? _solutionError;
  Timer? _draftDebounce;

  /// 技术员流程步骤条文案（状态机顺序）。
  static const List<String> _stepLabels = [
    '待技术员接机',
    '已分配',
    '维修中',
    '待通知',
    '待取机',
    '已完成',
  ];

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    _restoreDraft();
  }

  @override
  void dispose() {
    _draftDebounce?.cancel();
    _diagnosisController.dispose();
    _solutionController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  // ===== 草稿 =====

  Future<void> _restoreDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(OverhaulConstants.repairDraftKey(_order.id));
      if (raw == null) return;
      final draft = jsonDecode(raw);
      if (draft is! Map<String, dynamic>) return;
      if (!mounted) return;
      setState(() {
        _diagnosisController.text = draft['diagnosis']?.toString() ?? '';
        _solutionController.text = draft['solution']?.toString() ?? '';
        _notesController.text = draft['notes']?.toString() ?? '';
        _result = draft['result']?.toString() ?? 'fixed';
        // 签字随草稿一并恢复（对齐网页端 serializeFormDraft 保留签字字段）
        _signatureDataUrl = draft['technician_signature']?.toString();
        if ((_signatureDataUrl ?? '').isEmpty) _signatureDataUrl = null;
        _draftRestored = true;
      });
    } catch (_) {}
  }

  /// 输入防抖保存：连续敲键只落盘一次
  void _scheduleDraftSave() {
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 500), () {
      _saveDraft();
    });
  }

  Future<void> _saveDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        OverhaulConstants.repairDraftKey(_order.id),
        jsonEncode({
          'order_id': _order.id,
          'diagnosis': _diagnosisController.text,
          'solution': _solutionController.text,
          'notes': _notesController.text,
          'result': _result,
          if (_signatureDataUrl != null)
            'technician_signature': _signatureDataUrl,
        }),
      );
    } catch (_) {}
  }

  Future<void> _clearDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(OverhaulConstants.repairDraftKey(_order.id));
    } catch (_) {}
  }

  // ===== 操作 =====

  Future<void> _refreshOrder() async {
    final res = await _api.technicianOrders();
    if (!res.success || res.data == null) return;
    final orders = (res.data!['orders'] as List?)
        ?.whereType<Map>()
        .map((e) => OverhaulOrder.fromJson(e.cast<String, dynamic>()))
        .toList();
    if (orders == null) return;
    final fresh = orders.where((o) => o.id == _order.id).firstOrNull;
    if (fresh != null && mounted) {
      setState(() => _order = fresh);
    }
  }

  Future<void> _startRepair() async {
    // 开始维修前外观确认（对齐网页端警示流程）
    final confirmed = await showFyConfirm(
      context,
      en: 'START REPAIR',
      title: '开始维修前确认',
      body: '请确认：机器是否存在明显外观问题（划痕、磕碰、屏幕破损、掉漆等）？'
          '如发现明显外观问题，请先拍照留证，再开始维修，避免后续责任纠纷。\n\n'
          '工单：${_order.orderNo} · 请在确认前完成必要拍照。',
      confirmText: '已确认外观，开始维修',
      cancelText: '返回，先去拍照',
    );
    if (confirmed != true || !mounted) return;

    final res = await _api.startRepair(_order.id);
    if (!mounted) return;
    if (res.success) {
      await _refreshOrder();
    } else {
      if (!mounted) return;
      showFyToast(context, res.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  Future<void> _submitRepair() async {
    if (_submitting) return;
    // 与原表单校验一致：诊断与方案必填
    final diagnosis = _diagnosisController.text.trim();
    final solution = _solutionController.text.trim();
    setState(() {
      _diagnosisError = diagnosis.isEmpty ? '请填写故障诊断' : null;
      _solutionError = solution.isEmpty ? '请填写解决方案' : null;
    });
    if (_diagnosisError != null || _solutionError != null) return;
    final signature = _signatureDataUrl;
    if (signature == null || signature.isEmpty) {
      showFyToast(context, '请先完成技术员签字', tone: FyTone.danger);
      return;
    }
    setState(() => _submitting = true);
    try {
      final res = await _api.submitRepair(
        orderId: _order.id,
        diagnosis: diagnosis,
        solution: solution,
        result: _result,
        notes: _notesController.text.trim(),
        technicianSignature: signature,
      );
      if (!mounted) return;
      if (res.success) {
        await _clearDraft();
        if (!mounted) return;
        showFyToast(context, '维修记录已提交', tone: FyTone.ok);
        Navigator.of(context).pop(true);
      } else {
        showFyToast(context, res.message ?? '提交失败', tone: FyTone.danger);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ===== UI =====

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'ORDER DETAIL',
      title: '维修单详情',
      body: FyBody(
        maxWidth: 720,
        children: [
          _buildHeader(),
          _buildInfoSection(),
          if (_order.status == OverhaulConstants.statusAssigned)
            _buildAssignedBody()
          else if (_order.status == OverhaulConstants.statusRepairing)
            _buildRepairingBody()
          else
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 12),
              child: FyNotice(
                '当前状态：${OverhaulConstants.statusLabel(_order.status)}，无需操作',
                tone: FyTone.warn,
              ),
            ),
        ],
      ),
    );
  }

  /// 单号 + 状态 + 流程步骤条。
  Widget _buildHeader() {
    final cancelled = _order.status == OverhaulConstants.statusCancelled;
    return FyPanel(
      cut: true,
      accentEdge: true,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              OverhaulStatusPill(status: _order.status),
              const Spacer(),
              // 单号是结构数据：等宽
              FyMono('NO.${_order.orderNo}', size: 13),
            ],
          ),
          const SizedBox(height: 18),
          FySteps(
            labels: _stepLabels,
            current: cancelled
                ? _stepLabels.length - 1
                : _stepIndex(_order.status),
            abnormalLast: cancelled,
          ),
        ],
      ),
    );
  }

  int _stepIndex(String status) => switch (status) {
        OverhaulConstants.statusWaitingAssignment => 0,
        OverhaulConstants.statusAssigned => 1,
        OverhaulConstants.statusRepairing => 2,
        OverhaulConstants.statusReadyForPickup => 3,
        OverhaulConstants.statusNotified => 4,
        OverhaulConstants.statusCompleted => 5,
        _ => 0,
      };

  Widget _buildInfoSection() {
    final rows = <(String, Widget)>[
      ('机主', _kvText(_order.ownerLine)),
      ('备用电话', _kvText(_order.backupPhone)),
      ('QQ', _kvText(_order.customerQq)),
      ('性别', _kvText(_order.gender)),
      ('学院', _kvText(_order.college)),
      ('宿舍', _kvText(_order.dormitory)),
      ('学号', _kvText(_order.studentId)),
      ('设备', _kvText(_order.deviceLine)),
      // 开机密码是敏感字段：等宽展示
      ('开机密码', _kvMono(_order.bootPassword)),
      ('外带附件', _kvText(_order.accessories)),
      ('外观及硬件损坏', _kvText(_order.existingDamage)),
      ('录入位置', _kvText(_order.stationNo.isEmpty ? '未填' : '${_order.stationNo}号位')),
      ('活动', _kvText(_order.activityLine)),
      ('服务', _kvText(
          _order.serviceTypes.join('、').isEmpty
              ? '未指定'
              : _order.serviceTypes.join('、'))),
      ('保修状态', _kvText(_order.isOutOfWarranty ? '已过保' : '保修期内')),
      ('允许重装系统', _kvText(_order.allowReinstallText)),
      ('允许清空硬盘', _kvText(_order.allowFormatText)),
      ('重要数据', _kvText(_order.importantData)),
      ('故障描述', _kvText(_order.problemDescription)),
      ('维修要求', _kvText(_order.repairNotes)),
      ('备注', _kvText(_order.notes)),
      ('创建时间', _kvMono(_order.createdAt)),
      ('更新时间', _kvMono(_order.updatedAt)),
    ];

    return FySection(
      en: 'INFO',
      cn: '工单信息',
      first: true,
      children: [
        for (var i = 0; i < rows.length; i++)
          FyKV(rows[i].$1, null, last: i == rows.length - 1, child: rows[i].$2),
      ],
    );
  }

  Widget _kvText(String value) => Builder(
        builder: (context) => Text(
          value.isEmpty ? '未填' : value,
          textAlign: TextAlign.right,
          style: FyType.text(
            14,
            color: value.isEmpty
                ? FyColors.of(context).dim
                : FyColors.of(context).ink,
          ),
        ),
      );

  Widget _kvMono(String value) => Builder(
        builder: (context) => Text(
          value.isEmpty ? '未填' : value,
          textAlign: TextAlign.right,
          style: FyType.mono(
            13,
            color: value.isEmpty
                ? FyColors.of(context).dim
                : FyColors.of(context).ink,
          ),
        ),
      );

  Widget _buildAssignedBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FyNotice(
          '发现明显外观问题（划痕、磕碰、屏幕破损等），请务必先拍照留证再开始维修！'
          '建议拍摄接手时整机状态，作为补充证据（非强制）。',
          tone: FyTone.danger,
        ),
        const SizedBox(height: 12),
        FyPanel(
          padding: const EdgeInsets.all(14),
          child: EvidenceUploadTile(
            orderId: _order.id,
            node: OverhaulConstants.nodePreRepair,
            maxImages: 4,
            buttonLabel: '上传开工前留证',
            noteBuilder: () => '开工前整机状态',
          ),
        ),
        const SizedBox(height: 16),
        FyButton('开始维修', large: true, expand: true, onPressed: _startRepair),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Builder(
            builder: (context) => Text(
              '开始前会再次确认外观状态',
              textAlign: TextAlign.center,
              style: FyType.text(12, color: FyColors.of(context).dim),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildRepairingBody() {
    final c = FyColors.of(context);
    final resultOptions = OverhaulConstants.repairResultLabels.values.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_draftRestored) ...[
          FyNotice('已恢复未提交的维修草稿', tone: FyTone.warn),
          const SizedBox(height: 12),
        ],
        FySection(
          en: 'RECORD',
          cn: '维修记录',
          first: true,
          children: [
            FyField(
              controller: _diagnosisController,
              label: '故障诊断 *',
              error: _diagnosisError,
              maxLines: 3,
              onChanged: (_) => _scheduleDraftSave(),
            ),
            const SizedBox(height: 12),
            FyField(
              controller: _solutionController,
              label: '解决方案 *',
              error: _solutionError,
              maxLines: 3,
              onChanged: (_) => _scheduleDraftSave(),
            ),
            const SizedBox(height: 12),
            FySelect(
              label: '维修结果',
              options: resultOptions,
              value: OverhaulConstants.repairResultLabel(_result),
              onChanged: (label) {
                final key = OverhaulConstants.repairResultLabels.entries
                    .where((e) => e.value == label)
                    .map((e) => e.key)
                    .firstOrNull;
                if (key == null) return;
                setState(() => _result = key);
                _saveDraft();
              },
            ),
            const SizedBox(height: 12),
            FyField(
              controller: _notesController,
              label: '备注',
              maxLines: 2,
              onChanged: (_) => _scheduleDraftSave(),
            ),
          ],
        ),
        FySection(
          en: 'EVIDENCE',
          cn: '维修完成留证',
          children: [
            FyPanel(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '图片最多 5 张 + 视频 1 份（非强制）。建议拍摄维修完成后整机状态。',
                    style: FyType.text(12, color: c.dim),
                  ),
                  const SizedBox(height: 10),
                  EvidenceUploadTile(
                    orderId: _order.id,
                    node: OverhaulConstants.nodePostRepair,
                    maxImages: 5,
                    maxVideos: 1,
                    buttonLabel: '拍照上传',
                  ),
                ],
              ),
            ),
          ],
        ),
        FySection(
          en: 'SIGN',
          cn: '技术员签字',
          children: [_SignField(dataUrl: _signatureDataUrl, onChanged: _onSignature)],
        ),
        const SizedBox(height: 8),
        FyButton(
          '提交维修记录',
          large: true,
          expand: true,
          busy: _submitting,
          onPressed: _submitting ? null : _submitRepair,
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  void _onSignature(String? dataUrl) {
    setState(() => _signatureDataUrl = dataUrl);
    _saveDraft();
  }
}

/// 签字入口（fy 面板样式）：点击进入全屏签字页书写，确认后回填 PNG dataURL；
/// 已签时展示签字预览，可清除或重签。签字页继续复用 SignatureEditPage.push。
class _SignField extends StatelessWidget {
  const _SignField({required this.onChanged, this.dataUrl});

  final String? dataUrl;
  final void Function(String? dataUrl)? onChanged;

  Future<void> _sign(BuildContext context) async {
    final result = await SignatureEditPage.push(
      context,
      label: '技术员签字',
    );
    // 取消/返回：保留原签字不动
    if (result == null || result.isEmpty) return;
    onChanged?.call(result);
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final signed = dataUrl != null && dataUrl!.isNotEmpty;
    return FyPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '技术员签字',
                  style: FyType.text(14, weight: 600, color: c.ink),
                ),
              ),
              if (signed)
                FyButton(
                  '清除',
                  kind: FyButtonKind.danger,
                  onPressed: () => onChanged?.call(null),
                ),
            ],
          ),
          const SizedBox(height: 10),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _sign(context),
            child: Container(
              height: signed ? 96 : 88,
              width: double.infinity,
              decoration: BoxDecoration(border: Border.all(color: c.rule)),
              padding: const EdgeInsets.all(12),
              alignment: Alignment.center,
              child: signed
                  ? Row(
                      children: [
                        Expanded(
                          child: SignaturePreview(
                            dataUrl: dataUrl!,
                            height: 72,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(Icons.edit_outlined, size: 18, color: c.dim),
                        const SizedBox(width: 6),
                        Text(
                          '重新签名',
                          style: FyType.text(12, color: c.dim),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit_outlined, size: 18, color: c.dim),
                        const SizedBox(width: 6),
                        Text(
                          '点击签名',
                          style: FyType.text(14, color: c.dim),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            signed ? '点击预览区域可重新签名' : '点击后进入全屏签字页，写完点「确认签名」',
            style: FyType.text(12, color: c.dim),
          ),
        ],
      ),
    );
  }
}
