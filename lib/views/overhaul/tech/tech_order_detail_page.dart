import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/overhaul/overhaul_order.dart';
import '../../../services/overhaul_api_service.dart';
import '../../common/app_snackbar.dart';
import '../widgets/evidence_upload_tile.dart';
import '../widgets/overhaul_status_pill.dart';
import '../widgets/signature_pad.dart';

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
  final _formKey = GlobalKey<FormState>();
  final _diagnosisController = TextEditingController();
  final _solutionController = TextEditingController();
  final _notesController = TextEditingController();
  final _signatureKey = GlobalKey<SignaturePadState>();

  late OverhaulOrder _order;
  String _result = 'fixed';
  String? _signatureDataUrl;
  bool _submitting = false;
  bool _draftRestored = false;
  Timer? _draftDebounce;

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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('开始维修前确认'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '⚠ 请确认：机器是否存在明显外观问题（划痕、磕碰、屏幕破损、掉漆等）？\n\n如发现明显外观问题，请先拍照留证，再开始维修，避免后续责任纠纷。',
              style: AppText.body.copyWith(height: 1.6),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '工单：${_order.orderNo} · 请在确认前完成必要拍照。',
              style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('返回，先去拍照'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('已确认外观，开始维修'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final res = await _api.startRepair(_order.id);
    if (!mounted) return;
    if (res.success) {
      await _refreshOrder();
    } else {
      if (!mounted) return;
      showAppSnackBar(context, res.message ?? '操作失败', type: SnackBarType.error);
    }
  }

  Future<void> _submitRepair() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;
    final signature = _signatureKey.currentState?.signatureDataUrl;
    if (signature == null || signature.isEmpty) {
      showAppSnackBar(context, '请先完成技术员签字', type: SnackBarType.error);
      return;
    }
    setState(() => _submitting = true);
    try {
      final res = await _api.submitRepair(
        orderId: _order.id,
        diagnosis: _diagnosisController.text.trim(),
        solution: _solutionController.text.trim(),
        result: _result,
        notes: _notesController.text.trim(),
        technicianSignature: signature,
      );
      if (!mounted) return;
      if (res.success) {
        await _clearDraft();
        if (!mounted) return;
        showAppSnackBar(context, '维修记录已提交', type: SnackBarType.success);
        Navigator.of(context).pop(true);
      } else {
        showAppSnackBar(context, res.message ?? '提交失败', type: SnackBarType.error);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ===== UI =====

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textColor = dark ? Colors.white : Colors.black87;
    final subColor = dark ? Colors.white60 : Theme.of(context).colorScheme.onSurfaceVariant;

    Widget body;
    if (_order.status == OverhaulConstants.statusAssigned) {
      body = _buildAssignedBody(subColor);
    } else if (_order.status == OverhaulConstants.statusRepairing) {
      body = _buildRepairingBody(textColor, subColor);
    } else {
      body = Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(
          '当前状态：${OverhaulConstants.statusLabel(_order.status)}，无需操作',
          style: AppText.body.copyWith(color: subColor),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('${_order.orderNo} · ${OverhaulConstants.statusLabel(_order.status)}'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildInfoCard(textColor, subColor),
            const SizedBox(height: AppSpacing.lg),
            body,
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(Color textColor, Color subColor) {
    final rows = <(String, String)>[
      ('机主', _order.ownerLine),
      ('备用电话', _order.backupPhone.isEmpty ? '未填' : _order.backupPhone),
      ('QQ', _order.customerQq.isEmpty ? '未填' : _order.customerQq),
      ('性别', _order.gender.isEmpty ? '未填' : _order.gender),
      ('学院', _order.college.isEmpty ? '未填' : _order.college),
      ('宿舍', _order.dormitory.isEmpty ? '未填' : _order.dormitory),
      ('学号', _order.studentId.isEmpty ? '未填' : _order.studentId),
      ('设备', _order.deviceLine),
      ('开机密码', _order.bootPassword.isEmpty ? '未填' : _order.bootPassword),
      ('外带附件', _order.accessories.isEmpty ? '未填' : _order.accessories),
      ('外观及硬件损坏',
          _order.existingDamage.isEmpty ? '未填' : _order.existingDamage),
      ('录入位置', _order.stationNo.isEmpty ? '未填' : '${_order.stationNo}号位'),
      ('活动', _order.activityLine.isEmpty ? '未填' : _order.activityLine),
      ('服务', _order.serviceTypes.join('、').isEmpty
          ? '未指定'
          : _order.serviceTypes.join('、')),
      ('保修状态', _order.isOutOfWarranty ? '已过保' : '保修期内'),
      ('允许重装系统', _order.allowReinstallText),
      ('允许清空硬盘', _order.allowFormatText),
      ('重要数据', _order.importantData.isEmpty ? '未填' : _order.importantData),
      ('故障描述', _order.problemDescription.isEmpty ? '未填' : _order.problemDescription),
      ('维修要求', _order.repairNotes.isEmpty ? '未填' : _order.repairNotes),
      ('备注', _order.notes.isEmpty ? '未填' : _order.notes),
      ('创建时间', _order.createdAt.isEmpty ? '' : _order.createdAt),
      ('更新时间', _order.updatedAt.isEmpty ? '' : _order.updatedAt),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(_order.orderNo, style: AppText.titleLg),
                const SizedBox(width: AppSpacing.sm),
                OverhaulStatusPill(status: _order.status),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ...rows.map(
              (row) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(
                        row.$1,
                        style: AppText.captionSm.copyWith(color: subColor),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        row.$2,
                        style: AppText.captionSm.copyWith(color: textColor),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssignedBody(Color subColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppTheme.errorRed.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Text(
            '⚠ 发现明显外观问题（划痕、磕碰、屏幕破损等），请务必先拍照留证再开始维修！建议拍摄接手时整机状态，作为补充证据（非强制）。',
            style: AppText.caption.copyWith(
              color: AppTheme.errorRed,
              fontWeight: FontWeight.w600,
              height: 1.6,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: EvidenceUploadTile(
              orderId: _order.id,
              node: OverhaulConstants.nodePreRepair,
              maxImages: 4,
              buttonLabel: '上传开工前留证',
              noteBuilder: () => '开工前整机状态',
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ElevatedButton(
          onPressed: _startRepair,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryBlue,
          ),
          child: const Text('开始维修'),
        ),
        Text(
          '开始前会再次确认外观状态',
          textAlign: TextAlign.center,
          style: AppText.captionSm.copyWith(color: subColor),
        ),
      ],
    );
  }

  Widget _buildRepairingBody(Color textColor, Color subColor) {
    return Form(
      key: _formKey,
      onChanged: _scheduleDraftSave,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_draftRestored)
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              decoration: BoxDecoration(
                color: AppTheme.warningOrange.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Text(
                '已恢复未提交的维修草稿',
                style: AppText.captionSm.copyWith(
                  color: AppTheme.warningOrange,
                ),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('维修记录', style: AppText.title),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _diagnosisController,
                    decoration: const InputDecoration(
                      labelText: '故障诊断 *',
                      alignLabelWithHint: true,
                    ),
                    maxLines: 3,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? '请填写故障诊断'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _solutionController,
                    decoration: const InputDecoration(
                      labelText: '解决方案 *',
                      alignLabelWithHint: true,
                    ),
                    maxLines: 3,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? '请填写解决方案'
                        : null,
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
                      if (v != null) {
                        setState(() => _result = v);
                        _saveDraft();
                      }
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
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('维修完成留证', style: AppText.titleSm),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '图片最多 5 张 + 视频 1 份（非强制）。建议拍摄维修完成后整机状态。',
                    style: AppText.captionSm.copyWith(color: subColor),
                  ),
                  const SizedBox(height: AppSpacing.sm),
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
          ),
          const SizedBox(height: AppSpacing.md),
          SignaturePad(
            key: _signatureKey,
            label: '技术员签字',
            initialDataUrl: _draftRestored ? _signatureDataUrl : null,
            onChanged: (dataUrl) {
              _signatureDataUrl = dataUrl;
              _saveDraft();
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          ElevatedButton(
            onPressed: _submitting ? null : _submitRepair,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryBlue,
            ),
            child: Text(_submitting ? '提交中...' : '提交维修记录'),
          ),
          if (_submitting)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.sm),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
