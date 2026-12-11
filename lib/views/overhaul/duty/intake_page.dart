import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/network/api_client.dart' show ApiResponse;
import '../../../fy/fy.dart';
import '../../../services/overhaul_api_service.dart';
import '../widgets/overhaul_fy_kit.dart';

/// 1/4 号位接机录入：双工位发号（1号位奇数号 / 4号位偶数号）+
/// 完整开单表单 + 接机强制 5 张留证（A/B/C/D 面 + 开机画面，未拍齐禁提交）。
/// intake_token 幂等防重复提交；支持「提交并添加下一个」连续录单。
/// 表单草稿本地自动保存（照片不进草稿，重进需重拍），提交成功后清除。
class IntakePage extends StatefulWidget {
  const IntakePage({super.key});

  @override
  State<IntakePage> createState() => _IntakePageState();
}

class _IntakePageState extends State<IntakePage> {
  final _api = OverhaulApiService();
  final ImagePicker _picker = ImagePicker();

  final _orderNumberController = TextEditingController();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _backupPhoneController = TextEditingController();
  final _collegeController = TextEditingController();
  final _dormController = TextEditingController();
  final _studentIdController = TextEditingController();
  final _qqController = TextEditingController();
  final _deviceModelController = TextEditingController();
  final _bootPasswordController = TextEditingController();
  final _accessoriesController = TextEditingController();
  final _damageController = TextEditingController();
  final _problemController = TextEditingController();
  final _importantDataController = TextEditingController();
  final _repairNotesController = TextEditingController();
  final _notesController = TextEditingController();

  String _position = '';
  String _gender = '';
  String _deviceType = '';
  int _outOfWarranty = -1;
  String _allowReinstall = '';
  String _allowFormat = '';
  final Set<String> _serviceTypes = {};
  final List<XFile?> _intakeShots = List<XFile?>.filled(5, null);

  String _oddNumber = '----';
  String _evenNumber = '----';
  String? _intakeClosed;
  bool _submitting = false;
  String _intakeToken = '';

  // 表单校验错误（字段名 → 提示），提交时计算、修改时清除
  final Map<String, String> _errors = {};

  // 接机草稿：自动保存 / 恢复（照片不存）
  bool _draftRestored = false;
  Timer? _draftDebounce;

  @override
  void initState() {
    super.initState();
    _resetToken();
    _restoreDraft();
    _refreshNumbers();
  }

  @override
  void dispose() {
    _draftDebounce?.cancel();
    _scroll.dispose();
    for (final c in [
      _orderNumberController,
      _nameController,
      _phoneController,
      _backupPhoneController,
      _collegeController,
      _dormController,
      _studentIdController,
      _qqController,
      _deviceModelController,
      _bootPasswordController,
      _accessoriesController,
      _damageController,
      _problemController,
      _importantDataController,
      _repairNotesController,
      _notesController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ===== 草稿 =====

  /// 输入防抖保存：连续敲键只落盘一次
  void _scheduleDraftSave() {
    _draftDebounce?.cancel();
    _draftDebounce = Timer(const Duration(milliseconds: 500), _saveDraft);
  }

  Future<void> _saveDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        OverhaulConstants.intakeDraftKey,
        jsonEncode({
          'position': _position,
          'name': _nameController.text,
          'gender': _gender,
          'phone': _phoneController.text,
          'backup_phone': _backupPhoneController.text,
          'college': _collegeController.text,
          'dormitory': _dormController.text,
          'student_id': _studentIdController.text,
          'customer_qq': _qqController.text,
          'device_type': _deviceType,
          'device_model': _deviceModelController.text,
          'boot_password': _bootPasswordController.text,
          'accessories': _accessoriesController.text,
          'existing_damage': _damageController.text,
          'out_of_warranty': _outOfWarranty,
          'service_types': _serviceTypes.toList(),
          'allow_reinstall': _allowReinstall,
          'allow_format': _allowFormat,
          'problem': _problemController.text,
          'important_data': _importantDataController.text,
          'repair_notes': _repairNotesController.text,
          'notes': _notesController.text,
        }),
      );
    } catch (_) {}
  }

  Future<void> _restoreDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(OverhaulConstants.intakeDraftKey);
      if (raw == null) return;
      final draft = jsonDecode(raw);
      if (draft is! Map<String, dynamic>) return;
      final position = draft['position']?.toString() ?? '';
      final hasContent = [
        position,
        draft['name'],
        draft['phone'],
        draft['backup_phone'],
        draft['college'],
        draft['dormitory'],
        draft['student_id'],
        draft['customer_qq'],
        draft['device_type'],
        draft['device_model'],
        draft['boot_password'],
        draft['accessories'],
        draft['existing_damage'],
        draft['problem'],
        draft['important_data'],
        draft['repair_notes'],
        draft['notes'],
      ].any((v) => v != null && v.toString().trim().isNotEmpty) ||
          (draft['service_types'] as List? ?? const []).isNotEmpty;
      if (!hasContent) return;
      if (!mounted) return;
      setState(() {
        _position = position;
        _nameController.text = draft['name']?.toString() ?? '';
        _gender = draft['gender']?.toString() ?? '';
        _phoneController.text = draft['phone']?.toString() ?? '';
        _backupPhoneController.text = draft['backup_phone']?.toString() ?? '';
        _collegeController.text = draft['college']?.toString() ?? '';
        _dormController.text = draft['dormitory']?.toString() ?? '';
        _studentIdController.text = draft['student_id']?.toString() ?? '';
        _qqController.text = draft['customer_qq']?.toString() ?? '';
        _deviceType = draft['device_type']?.toString() ?? '';
        _deviceModelController.text = draft['device_model']?.toString() ?? '';
        _bootPasswordController.text = draft['boot_password']?.toString() ?? '';
        _accessoriesController.text = draft['accessories']?.toString() ?? '';
        _damageController.text = draft['existing_damage']?.toString() ?? '';
        _outOfWarranty =
            int.tryParse(draft['out_of_warranty']?.toString() ?? '') ?? -1;
        _serviceTypes
          ..clear()
          ..addAll(
            (draft['service_types'] as List? ?? const [])
                .map((e) => e.toString()),
          );
        _allowReinstall = draft['allow_reinstall']?.toString() ?? '';
        _allowFormat = draft['allow_format']?.toString() ?? '';
        _problemController.text = draft['problem']?.toString() ?? '';
        _importantDataController.text =
            draft['important_data']?.toString() ?? '';
        _repairNotesController.text = draft['repair_notes']?.toString() ?? '';
        _notesController.text = draft['notes']?.toString() ?? '';
        _draftRestored = true;
        _syncOrderNumber();
      });
    } catch (_) {}
  }

  Future<void> _clearDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(OverhaulConstants.intakeDraftKey);
    } catch (_) {}
  }

  /// 顶部提示条上的「清空草稿」：丢弃草稿并重置表单
  Future<void> _discardDraft() async {
    await _clearDraft();
    if (!mounted) return;
    setState(() {
      _resetFormFields();
      _draftRestored = false;
    });
    _refreshNumbers();
  }

  void _resetFormFields() {
    for (final c in [
      _orderNumberController,
      _nameController,
      _phoneController,
      _backupPhoneController,
      _collegeController,
      _dormController,
      _studentIdController,
      _qqController,
      _deviceModelController,
      _bootPasswordController,
      _accessoriesController,
      _damageController,
      _problemController,
      _importantDataController,
      _repairNotesController,
      _notesController,
    ]) {
      c.clear();
    }
    _gender = '';
    _deviceType = '';
    _outOfWarranty = -1;
    _allowReinstall = '';
    _allowFormat = '';
    _serviceTypes.clear();
    _intakeShots.setAll(0, List<XFile?>.filled(5, null));
    _errors.clear();
  }

  // ===== 发号 =====

  void _resetToken() {
    final random = Random();
    _intakeToken =
        'intake:${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}:${random.nextInt(1 << 31).toRadixString(36)}';
  }

  Future<void> _refreshNumbers() async {
    final oddRes = await _api.nextNumber('1');
    if (oddRes.statusCode == 423) {
      if (!mounted) return;
      setState(() {
        _intakeClosed = oddRes.message ?? '接机开单入口已关闭';
        _oddNumber = '----';
        _evenNumber = '----';
      });
      return;
    }
    final evenRes = await _api.nextNumber('4');
    if (!mounted) return;
    setState(() {
      _intakeClosed = null;
      _oddNumber = _extractNumber(oddRes) ?? '----';
      _evenNumber = _extractNumber(evenRes) ?? '----';
      _syncOrderNumber();
    });
  }

  String? _extractNumber(ApiResponse<dynamic> res) {
    if (res.success && res.data != null) {
      final number = res.data!['order_number'] ?? res.data!['order_no'];
      if (number != null) return number.toString();
    }
    return null;
  }

  void _syncOrderNumber() {
    _orderNumberController.text =
        _position == '1' ? _oddNumber : (_position == '4' ? _evenNumber : '');
  }

  // ===== 留证 =====

  bool get _shotsReady => _intakeShots.every((f) => f != null);

  String get _missingShots {
    final missing = <String>[];
    for (var i = 0; i < _intakeShots.length; i++) {
      if (_intakeShots[i] == null) missing.add(OverhaulConstants.intakeShotLabels[i]);
    }
    return missing.join('、');
  }

  Future<void> _pickShot(int index) async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 3000,
      imageQuality: 90,
    );
    if (file == null || !mounted) return;
    setState(() => _intakeShots[index] = file);
  }

  // ===== 校验 =====

  /// 与原 TextFormField validator 同口径；返回第一条错误用于提示
  Map<String, String> _validate() {
    final errors = <String, String>{};
    if (_position.isEmpty) errors['position'] = '请选择录入位置';
    if (_nameController.text.trim().isEmpty) errors['name'] = '请输入姓名';
    // 与服务端 ^1[3-9]\d{9}$ 校验一致，现场即时反馈避免提交后才报错
    if (!RegExp(r'^1[3-9]\d{9}$').hasMatch(_phoneController.text.trim())) {
      errors['phone'] = '请输入正确的手机号';
    }
    final backup = _backupPhoneController.text.trim();
    if (backup.isNotEmpty &&
        !RegExp(r'^1[3-9]\d{9}$').hasMatch(backup)) {
      errors['backup_phone'] = '请输入正确的备用联系人手机号';
    }
    if (_deviceType.isEmpty) errors['device_type'] = '请选择设备类型';
    if (_problemController.text.trim().isEmpty) {
      errors['problem'] = '请填写故障描述';
    }
    return errors;
  }

  void _clearError(String field) {
    if (_errors.containsKey(field)) {
      setState(() => _errors.remove(field));
    }
  }

  // ===== 提交 =====

  Future<void> _submit({bool addNext = false}) async {
    if (_submitting) return;
    if (_intakeClosed != null) {
      showFyToast(context, _intakeClosed!, tone: FyTone.danger);
      return;
    }
    final errors = _validate();
    if (errors.isNotEmpty) {
      setState(() {
        _errors
          ..clear()
          ..addAll(errors);
      });
      showFyToast(context, errors.values.first, tone: FyTone.danger);
      return;
    }
    if (!_shotsReady) {
      showFyToast(
        context,
        '请先拍齐接机 5 张留证：$_missingShots',
        tone: FyTone.danger,
      );
      return;
    }
    if (_position.isEmpty) {
      showFyToast(context, '请选择录入位置', tone: FyTone.danger);
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await _api.createOrder({
        'position': _position,
        'order_number': _orderNumberController.text,
        'intake_token': _intakeToken,
        'customer_name': _nameController.text.trim(),
        if (_gender.isNotEmpty) 'gender': _gender,
        'customer_phone': _phoneController.text.trim(),
        if (_backupPhoneController.text.isNotEmpty)
          'backup_phone': _backupPhoneController.text.trim(),
        if (_collegeController.text.isNotEmpty)
          'college': _collegeController.text.trim(),
        if (_dormController.text.isNotEmpty)
          'dormitory': _dormController.text.trim(),
        if (_studentIdController.text.isNotEmpty)
          'student_id': _studentIdController.text.trim(),
        if (_qqController.text.isNotEmpty)
          'customer_qq': _qqController.text.trim(),
        'device_type': _deviceType,
        if (_deviceModelController.text.isNotEmpty)
          'device_model': _deviceModelController.text.trim(),
        if (_bootPasswordController.text.isNotEmpty)
          'login_password': _bootPasswordController.text,
        if (_accessoriesController.text.isNotEmpty)
          'accessories': _accessoriesController.text.trim(),
        if (_damageController.text.isNotEmpty)
          'existing_damage': _damageController.text.trim(),
        if (_outOfWarranty >= 0) 'confirmed_out_of_warranty': _outOfWarranty,
        'service_type': _serviceTypes.toList(),
        if (_allowReinstall.isNotEmpty) 'allow_system_reinstall': _allowReinstall,
        if (_allowFormat.isNotEmpty) 'allow_disk_format': _allowFormat,
        'problem_description': _problemController.text.trim(),
        if (_importantDataController.text.isNotEmpty)
          'important_data': _importantDataController.text.trim(),
        if (_repairNotesController.text.isNotEmpty)
          'repair_notes': _repairNotesController.text.trim(),
        if (_notesController.text.isNotEmpty)
          'notes': _notesController.text.trim(),
      });
      if (!mounted) return;
      if (!res.success) {
        showFyToast(context, res.message ?? '提交失败', tone: FyTone.danger);
        return;
      }

      // 提交成功后上传接机留证 5 张
      final orderId = int.tryParse(res.data?['id']?.toString() ?? '') ?? 0;
      final orderNo = (res.data?['order_no'] ?? res.data?['order_number'] ?? '')
          .toString();
      if (orderId > 0) {
        final failures = <String>[];
        for (var i = 0; i < _intakeShots.length; i++) {
          final shot = _intakeShots[i];
          if (shot == null) continue;
          final upload = await _api.uploadEvidenceFile(
            orderId,
            OverhaulConstants.nodeIntake,
            shot,
            note: '接机强制留证-${OverhaulConstants.intakeShotLabels[i]}',
          );
          if (!upload.success) {
            failures.add(
              '${OverhaulConstants.intakeShotLabels[i]} ${upload.message ?? '上传失败'}',
            );
          }
        }
        if (!mounted) return;
        if (failures.isNotEmpty) {
          showFyToast(
            context,
            '工单 $orderNo 已创建，但留证部分失败：${failures.join('；')}',
            tone: FyTone.warn,
          );
        } else {
          showFyToast(context, '工单 $orderNo 已创建，5 张接机留证已上传', tone: FyTone.ok);
        }
      } else {
        showFyToast(context, '工单已创建', tone: FyTone.ok);
      }

      // 重置表单（「添加下一个」保留录入位置）并清除草稿
      final keepPosition = _position;
      await _clearDraft();
      if (!mounted) return;
      setState(() {
        _resetFormFields();
        _draftRestored = false;
        _position = addNext ? keepPosition : '';
        _resetToken();
        _syncOrderNumber();
      });
      await _refreshNumbers();
      if (addNext) _focusName();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  final ScrollController _scroll = ScrollController();

  /// 「提交并添加下一个」后回到表单顶部（姓名栏），收起键盘。
  /// fy 的 FyField 不暴露内部 TextField 的 FocusNode，无法直接聚焦姓名栏。
  void _focusName() {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Fy.mech,
      );
    }
  }

  // ===== UI =====

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'INTAKE',
      title: '接机录入 · 1/4 号位',
      body: FyBody(
        maxWidth: 720,
        controller: _scroll,
        children: [
          if (_intakeClosed != null) ...[
            OverhaulLockedNotice(reason: _intakeClosed!),
            const SizedBox(height: 6),
            FyMono('如需恢复开单，请在管理后台解锁当前活动。', size: 11),
          ],
          if (_draftRestored) ...[
            FyNotice(
              '已恢复上次未提交的接机草稿；照片不会保存，请重新拍摄 5 张接机留证。',
              onTap: _discardDraft,
              actionLabel: '清空草稿',
            ),
          ],
          _buildNumberBoard(),
          _buildPositionSection(),
          _buildOwnerSection(),
          _buildDeviceSection(),
          _buildServiceSection(),
          _buildConsentSection(),
          _buildEvidenceSection(),
          _buildNotesSection(),
          FyMono('维修流程提示：本机维修过程将拍照留存，取机时可向工作人员索取查看。', size: 11),
          const SizedBox(height: 14),
          FyButton(
            _submitting ? '提交中...' : '提交订单',
            large: true,
            expand: true,
            busy: _submitting,
            onPressed: _submitting ? null : () => _submit(),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FyButton(
                  '提交并添加下一个',
                  kind: FyButtonKind.ghost,
                  expand: true,
                  onPressed: _submitting ? null : () => _submit(addNext: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FyButton(
                  '重置表单',
                  kind: FyButtonKind.ghost,
                  expand: true,
                  onPressed: () {
                    setState(() {
                      _resetFormFields();
                      _position = '';
                      _resetToken();
                      _syncOrderNumber();
                    });
                    _clearDraft();
                    _refreshNumbers();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _gap() => const SizedBox(height: 14);

  /// 双工位发号板：FyStat 大数字（奇数 / 偶数）
  Widget _buildNumberBoard() {
    return FySection(
      en: 'NUMBERS',
      cn: '双工位发号',
      first: true,
      children: [
        FyPanel(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FyStat(
                  _oddNumber,
                  '1号位 · 奇数',
                  accent: _position == '1',
                ),
              ),
              Expanded(
                child: FyStat(
                  _evenNumber,
                  '4号位 · 偶数',
                  accent: _position == '4',
                ),
              ),
            ],
          ),
        ),
        FyMono('1号位负责 0001, 0003, 0005... · 4号位负责 0002, 0004, 0006...', size: 11),
      ],
    );
  }

  Widget _buildPositionSection() {
    return FySection(
      en: 'POSITION',
      cn: '录入位置',
      children: [
        FySelect(
          label: '录入位置 *',
          options: const ['1号位 (单号)', '4号位 (双号)'],
          value: _position == '1'
              ? '1号位 (单号)'
              : _position == '4'
              ? '4号位 (双号)'
              : '请选择',
          error: _errors['position'],
          onChanged: (v) {
            setState(() {
              _position = v == '1号位 (单号)' ? '1' : (v == '4号位 (双号)' ? '4' : '');
              _errors.remove('position');
              _syncOrderNumber();
              _scheduleDraftSave();
            });
          },
        ),
        _gap(),
        FyField(
          controller: _orderNumberController,
          label: '维修编号（自动发号）',
          enabled: false,
        ),
      ],
    );
  }

  Widget _buildOwnerSection() {
    return FySection(
      en: 'OWNER',
      cn: '机主信息',
      children: [
        FyField(
          controller: _nameController,
          label: '姓名 *',
          error: _errors['name'],
          onChanged: (_) {
            _clearError('name');
            _scheduleDraftSave();
          },
        ),
        _gap(),
        _chipGroup('性别', [
          for (final option in const ['男', '女'])
            FyChip(
              option,
              selected: _gender == option,
              onTap: (selected) {
                setState(() {
                  _gender = selected ? option : '';
                  _scheduleDraftSave();
                });
              },
            ),
        ]),
        _gap(),
        FyField(
          controller: _phoneController,
          label: '手机号 *',
          keyboardType: TextInputType.phone,
          error: _errors['phone'],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          onChanged: (_) {
            _clearError('phone');
            _scheduleDraftSave();
          },
        ),
        _gap(),
        FyField(
          controller: _backupPhoneController,
          label: '备用联系人手机号',
          keyboardType: TextInputType.phone,
          error: _errors['backup_phone'],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          onChanged: (_) {
            _clearError('backup_phone');
            _scheduleDraftSave();
          },
        ),
        _gap(),
        FyField(
          controller: _collegeController,
          label: '就读学院',
          onChanged: (_) => _scheduleDraftSave(),
        ),
        _gap(),
        FyField(
          controller: _dormController,
          label: '居住宿舍',
          onChanged: (_) => _scheduleDraftSave(),
        ),
        _gap(),
        FyField(
          controller: _studentIdController,
          label: '学号',
          onChanged: (_) => _scheduleDraftSave(),
        ),
        _gap(),
        FyField(
          controller: _qqController,
          label: 'QQ号码',
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => _scheduleDraftSave(),
        ),
      ],
    );
  }

  Widget _buildDeviceSection() {
    return FySection(
      en: 'DEVICE',
      cn: '设备信息',
      children: [
        FySelect(
          label: '设备类型 *',
          options: OverhaulConstants.deviceTypeOptions,
          value: _deviceType.isEmpty ? '请选择' : _deviceType,
          error: _errors['device_type'],
          onChanged: (v) {
            setState(() {
              _deviceType = OverhaulConstants.deviceTypeOptions.contains(v)
                  ? v
                  : '';
              _errors.remove('device_type');
              _scheduleDraftSave();
            });
          },
        ),
        _gap(),
        FyField(
          controller: _deviceModelController,
          label: '品牌与型号',
          onChanged: (_) => _scheduleDraftSave(),
        ),
        _gap(),
        FyField(
          controller: _bootPasswordController,
          label: '开机密码',
          onChanged: (_) => _scheduleDraftSave(),
        ),
        _gap(),
        FyField(
          controller: _accessoriesController,
          label: '外带附件',
          hint: '如：电源线、鼠标、键盘等',
          maxLines: 2,
          maxLength: 200,
          onChanged: (_) => _scheduleDraftSave(),
        ),
        _gap(),
        FyField(
          controller: _damageController,
          label: '已存在的外观及硬件损坏与缺陷',
          maxLines: 2,
          maxLength: 200,
          onChanged: (_) => _scheduleDraftSave(),
        ),
        _gap(),
        _chipGroup('设备保修状态 *', [
          for (final option in const ['已过保', '仍在保修期内'])
            FyChip(
              option,
              selected: _outOfWarranty == (option == '已过保' ? 1 : 0),
              onTap: (selected) {
                setState(() {
                  _outOfWarranty = selected ? (option == '已过保' ? 1 : 0) : -1;
                  _scheduleDraftSave();
                });
              },
            ),
        ]),
      ],
    );
  }

  Widget _buildServiceSection() {
    return FySection(
      en: 'SERVICE',
      cn: '服务项目',
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: OverhaulConstants.serviceTypeOptions
              .map(
                (t) => FyChip(
                  t,
                  selected: _serviceTypes.contains(t),
                  onTap: (selected) {
                    setState(() {
                      selected
                          ? _serviceTypes.add(t)
                          : _serviceTypes.remove(t);
                      _scheduleDraftSave();
                    });
                  },
                ),
              )
              .toList(),
        ),
      ],
    );
  }

  Widget _buildConsentSection() {
    return FySection(
      en: 'CONSENT',
      cn: '授权与数据',
      children: [
        _chipGroup('维修中有必要时是否可以采用系统重装', [
          for (final option in const ['是', '否'])
            FyChip(
              option,
              selected: _allowReinstall == option,
              onTap: (selected) {
                setState(() {
                  _allowReinstall = selected ? option : '';
                  _scheduleDraftSave();
                });
              },
            ),
        ]),
        _gap(),
        _chipGroup('系统重装操作时是否可以清空硬盘', [
          for (final option in const ['是', '否'])
            FyChip(
              option,
              selected: _allowFormat == option,
              onTap: (selected) {
                setState(() {
                  _allowFormat = selected ? option : '';
                  _scheduleDraftSave();
                });
              },
            ),
        ]),
        _gap(),
        FyField(
          controller: _problemController,
          label: '故障描述 *',
          hint: '请详细描述设备故障现象...',
          maxLines: 3,
          maxLength: 500,
          error: _errors['problem'],
          onChanged: (_) {
            _clearError('problem');
            _scheduleDraftSave();
          },
        ),
        _gap(),
        FyField(
          controller: _importantDataController,
          label: '需要进行备份的重要数据',
          maxLines: 2,
          maxLength: 200,
          onChanged: (_) => _scheduleDraftSave(),
        ),
        _gap(),
        FyField(
          controller: _repairNotesController,
          label: '对于故障或维修要求的补充描述',
          maxLines: 2,
          maxLength: 200,
          onChanged: (_) => _scheduleDraftSave(),
        ),
      ],
    );
  }

  Widget _buildEvidenceSection() {
    return FySection(
      en: 'EVIDENCE',
      cn: '接机强制留证（恰好 5 张）',
      children: [
        FyMono(
          '必须且仅拍摄：A/B/C/D 四个面 + 开机正常画面，用于记录接机初始状态。未拍齐无法提交订单。',
          size: 11,
        ),
        _gap(),
        ...List.generate(
          OverhaulConstants.intakeShotLabels.length,
          (i) => _IntakeShotTile(
            label: OverhaulConstants.intakeShotLabels[i],
            file: _intakeShots[i],
            onTap: () => _pickShot(i),
          ),
        ),
      ],
    );
  }

  Widget _buildNotesSection() {
    return FySection(
      en: 'NOTES',
      cn: '备注',
      children: [
        FyField(
          controller: _notesController,
          label: '其他需要说明的情况',
          maxLines: 2,
          maxLength: 200,
          onChanged: (_) => _scheduleDraftSave(),
        ),
      ],
    );
  }

  /// 一组单选 FyChip
  Widget _chipGroup(String label, List<Widget> chips) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: FyType.text(14, weight: 500, color: FyColors.of(context).ink2)),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 10, children: chips),
      ],
    );
  }
}

/// 5 拍留证条目：本地暂存拍摄文件，提交建单后统一上传（单号生成前无法直传）。
class _IntakeShotTile extends StatelessWidget {
  const _IntakeShotTile({
    required this.label,
    required this.file,
    required this.onTap,
  });

  final String label;
  final dynamic file; // XFile?
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final taken = file != null;
    return FyPressRow(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
      child: Row(
        children: [
          Icon(
            taken ? Icons.check : Icons.photo_camera_outlined,
            size: 18,
            color: taken ? c.ok : c.dim,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: FyType.text(14, weight: 500, color: c.ink),
            ),
          ),
          FyTag(
            taken ? '已拍摄' : '待拍摄',
            tone: taken ? FyTone.ok : FyTone.neutral,
          ),
        ],
      ),
    );
  }
}
