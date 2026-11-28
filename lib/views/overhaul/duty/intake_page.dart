import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/network/api_client.dart' show ApiResponse;
import '../../../services/overhaul_api_service.dart';
import '../../common/app_snackbar.dart';

/// 1/4 号位接机录入：双工位发号（1号位奇数号 / 4号位偶数号）+
/// 完整开单表单 + 接机强制 5 张留证（A/B/C/D 面 + 开机画面，未拍齐禁提交）。
/// intake_token 幂等防重复提交；支持「提交并添加下一个」连续录单。
class IntakePage extends StatefulWidget {
  const IntakePage({super.key});

  @override
  State<IntakePage> createState() => _IntakePageState();
}

class _IntakePageState extends State<IntakePage> {
  final _api = OverhaulApiService();
  final _formKey = GlobalKey<FormState>();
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

  @override
  void initState() {
    super.initState();
    _resetToken();
    _refreshNumbers();
  }

  @override
  void dispose() {
    _nameFocus.dispose();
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

  Future<void> _submit({bool addNext = false}) async {
    if (_submitting) return;
    if (_intakeClosed != null) {
      showAppSnackBar(context, _intakeClosed!, type: SnackBarType.error);
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (!_shotsReady) {
      showAppSnackBar(
        context,
        '请先拍齐接机 5 张留证：$_missingShots',
        type: SnackBarType.error,
      );
      return;
    }
    if (_position.isEmpty) {
      showAppSnackBar(context, '请选择录入位置', type: SnackBarType.error);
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
        showAppSnackBar(context, res.message ?? '提交失败', type: SnackBarType.error);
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
          showAppSnackBar(
            context,
            '工单 $orderNo 已创建，但留证部分失败：${failures.join('；')}',
            type: SnackBarType.warning,
          );
        } else {
          showAppSnackBar(context, '工单 $orderNo 已创建，5 张接机留证已上传',
              type: SnackBarType.success);
        }
      } else {
        showAppSnackBar(context, '工单已创建', type: SnackBarType.success);
      }

      // 重置表单（「添加下一个」保留录入位置）
      final keepPosition = _position;
      setState(() {
        _formKey.currentState?.reset();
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
        _intakeShots
            .setAll(0, List<XFile?>.filled(5, null));
        _position = addNext ? keepPosition : '';
        _resetToken();
      });
      await _refreshNumbers();
      if (addNext) _focusName();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  final FocusNode _nameFocus = FocusNode();

  void _focusName() {
    FocusScope.of(context).requestFocus(_nameFocus);
  }

  @override
  Widget build(BuildContext context) {
    // 嵌入值班工作台:不带 Scaffold/AppBar,顶栏由工作台统一提供
    return Stack(
      children: [
        Form(
          key: _formKey,
          child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            if (_intakeClosed != null)
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                decoration: BoxDecoration(
                  color: AppTheme.errorRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '开单入口已关闭',
                      style: AppText.titleSm.copyWith(
                        color: AppTheme.errorRed,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      _intakeClosed!,
                      style: AppText.caption.copyWith(
                        color: AppTheme.errorRed,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '如需恢复开单，请在管理后台解锁当前活动。',
                      style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            // 双工位发号板
            Row(
              children: [
                Expanded(child: _NumberPanel(label: '1号位 (单号)', seq: '负责 0001, 0003, 0005...', number: _oddNumber, color: AppTheme.primaryBlue)),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: _NumberPanel(label: '4号位 (双号)', seq: '负责 0002, 0004, 0006...', number: _evenNumber, color: AppTheme.accentColor)),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            // 录入位置
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _position.isEmpty ? null : _position,
                      decoration: const InputDecoration(
                        labelText: '录入位置 *',
                      ),
                      items: const [
                        DropdownMenuItem(value: '1', child: Text('1号位 (单号)')),
                        DropdownMenuItem(value: '4', child: Text('4号位 (双号)')),
                      ],
                      onChanged: (v) {
                        setState(() {
                          _position = v ?? '';
                          _syncOrderNumber();
                        });
                      },
                      validator: (v) => (v == null || v.isEmpty) ? '请选择录入位置' : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _orderNumberController,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: '维修编号（自动发号）',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _FormSection(title: '机主个人基本信息', children: [
              TextFormField(
                controller: _nameController,
                focusNode: _nameFocus,
                decoration: const InputDecoration(labelText: '姓名 *'),
                textInputAction: TextInputAction.next,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请输入姓名' : null,
              ),
              _ChoiceRow(
                label: '性别',
                options: const ['男', '女'],
                value: _gender,
                onChanged: (v) => setState(() => _gender = v ?? ''),
              ),
              TextFormField(
                controller: _phoneController,
                decoration: const InputDecoration(labelText: '手机号 *'),
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(11),
                ],
                // 与服务端 ^1[3-9]\d{9}$ 校验一致，现场即时反馈避免提交后才报错
                validator: (v) => RegExp(r'^1[3-9]\d{9}$').hasMatch(v ?? '')
                    ? null
                    : '请输入正确的手机号',
              ),
              TextFormField(
                controller: _backupPhoneController,
                decoration: const InputDecoration(labelText: '备用联系人手机号'),
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(11),
                ],
                validator: (v) {
                  final text = v?.trim() ?? '';
                  if (text.isEmpty) return null;
                  return RegExp(r'^1[3-9]\d{9}$').hasMatch(text)
                      ? null
                      : '请输入正确的备用联系人手机号';
                },
              ),
              TextFormField(
                controller: _collegeController,
                decoration: const InputDecoration(labelText: '就读学院'),
                textInputAction: TextInputAction.next,
              ),
              TextFormField(
                controller: _dormController,
                decoration: const InputDecoration(labelText: '居住宿舍'),
                textInputAction: TextInputAction.next,
              ),
              TextFormField(
                controller: _studentIdController,
                decoration: const InputDecoration(labelText: '学号'),
                textInputAction: TextInputAction.next,
              ),
              TextFormField(
                controller: _qqController,
                decoration: const InputDecoration(labelText: 'QQ号码'),
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            ]),
            _FormSection(title: '待修电脑基本信息', children: [
              DropdownButtonFormField<String>(
                initialValue: _deviceType.isEmpty ? null : _deviceType,
                decoration: const InputDecoration(labelText: '设备类型 *'),
                items: OverhaulConstants.deviceTypeOptions
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) => setState(() => _deviceType = v ?? ''),
                validator: (v) => (v == null || v.isEmpty) ? '请选择设备类型' : null,
              ),
              TextFormField(
                controller: _deviceModelController,
                decoration: const InputDecoration(labelText: '品牌与型号'),
                textInputAction: TextInputAction.next,
              ),
              TextFormField(
                controller: _bootPasswordController,
                decoration: const InputDecoration(labelText: '开机密码'),
                textInputAction: TextInputAction.next,
              ),
              TextFormField(
                controller: _accessoriesController,
                decoration: const InputDecoration(
                  labelText: '外带附件',
                  hintText: '如：电源线、鼠标、键盘等',
                  alignLabelWithHint: true,
                ),
                maxLines: 2,
                maxLength: 200,
              ),
              TextFormField(
                controller: _damageController,
                decoration: const InputDecoration(
                  labelText: '已存在的外观及硬件损坏与缺陷',
                  alignLabelWithHint: true,
                ),
                maxLines: 2,
                maxLength: 200,
              ),
              _ChoiceRow(
                label: '设备保修状态 *',
                options: const ['已过保', '仍在保修期内'],
                value: _outOfWarranty == 1
                    ? '已过保'
                    : (_outOfWarranty == 0 ? '仍在保修期内' : ''),
                onChanged: (v) => setState(
                  () => _outOfWarranty = v == '已过保' ? 1 : (v == null ? -1 : 0),
                ),
              ),
            ]),
            _FormSection(title: '所需服务', children: [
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
              _ChoiceRow(
                label: '维修中有必要时是否可以采用系统重装',
                options: const ['是', '否'],
                value: _allowReinstall,
                onChanged: (v) => setState(() => _allowReinstall = v ?? ''),
              ),
              _ChoiceRow(
                label: '系统重装操作时是否可以清空硬盘',
                options: const ['是', '否'],
                value: _allowFormat,
                onChanged: (v) => setState(() => _allowFormat = v ?? ''),
              ),
              TextFormField(
                controller: _problemController,
                decoration: const InputDecoration(
                  labelText: '故障描述 *',
                  hintText: '请详细描述设备故障现象...',
                  alignLabelWithHint: true,
                ),
                maxLines: 3,
                maxLength: 500,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请填写故障描述' : null,
              ),
              TextFormField(
                controller: _importantDataController,
                decoration: const InputDecoration(
                  labelText: '需要进行备份的重要数据',
                  alignLabelWithHint: true,
                ),
                maxLines: 2,
                maxLength: 200,
              ),
              TextFormField(
                controller: _repairNotesController,
                decoration: const InputDecoration(
                  labelText: '对于故障或维修要求的补充描述',
                  alignLabelWithHint: true,
                ),
                maxLines: 2,
                maxLength: 200,
              ),
            ]),
            // 接机强制留证
            _FormSection(
              title: '接机强制留证（恰好 5 张）',
              children: [
                Text(
                  '必须且仅拍摄：A/B/C/D 四个面 + 开机正常画面，用于记录接机初始状态。未拍齐无法提交订单。',
                  style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                SizedBox(height: AppSpacing.md),
                ...List.generate(
                  OverhaulConstants.intakeShotLabels.length,
                  (i) => _IntakeShotTile(
                    label: OverhaulConstants.intakeShotLabels[i],
                    file: _intakeShots[i],
                    onTap: () => _pickShot(i),
                  ),
                ),
              ],
            ),
            _FormSection(title: '备注', children: [
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: '其他需要说明的情况',
                  alignLabelWithHint: true,
                ),
                maxLines: 2,
                maxLength: 200,
              ),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(
                '维修流程提示：本机维修过程将拍照留存，取机时可向工作人员索取查看。',
                style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
            ElevatedButton(
              onPressed: _submitting ? null : () => _submit(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryBlue,
              ),
              child: Text(_submitting ? '提交中...' : '提交订单'),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton(
              onPressed: () {
                setState(() {
                  _formKey.currentState?.reset();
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
                  _position = '';
                  _resetToken();
                });
                _refreshNumbers();
              },
              child: Text('重置表单'),
            ),
            const SizedBox(height: AppSpacing.xxxl),
          ],
        ),
        ),
        // 原 Scaffold FAB:嵌入后改为页内悬浮按钮
        Positioned(
          right: AppSpacing.lg,
          bottom: AppSpacing.lg,
          child: FloatingActionButton.extended(
            heroTag: 'intake_next',
            onPressed: _submitting ? null : () => _submit(addNext: true),
            icon: const Icon(Icons.playlist_add_rounded),
            label: const Text('提交并添加下一个'),
          ),
        ),
      ],
    );
  }
}

class _NumberPanel extends StatelessWidget {
  const _NumberPanel({
    required this.label,
    required this.seq,
    required this.number,
    required this.color,
  });

  final String label;
  final String seq;
  final String number;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.titleSm.copyWith(color: color)),
          const SizedBox(height: 2),
          Text(seq, style: AppText.micro.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: AppSpacing.xs),
          Text(number, style: AppText.heading.copyWith(color: color)),
        ],
      ),
    );
  }
}

class _FormSection extends StatelessWidget {
  const _FormSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppText.title),
              SizedBox(height: AppSpacing.md),
              ...children.map(
                (w) => Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: w,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final List<String> options;
  final String value;
  final void Function(String?) onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: AppSpacing.xs),
        RadioGroup<String>(
          groupValue: value.isEmpty ? null : value,
          onChanged: onChanged,
          child: Row(
            children: options
                .map(
                  (option) => Expanded(
                    child: RadioListTile<String>(
                      title: Text(option, style: AppText.body),
                      value: option,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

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
    final taken = file != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(
            color: taken
                ? AppTheme.accentColor.withValues(alpha: 0.4)
                : Colors.black12,
          ),
        ),
        leading: Icon(
          taken ? Icons.check_circle_rounded : Icons.camera_alt_rounded,
          color: taken ? AppTheme.accentColor : Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
        ),
        title: Text(label, style: AppText.body),
        trailing: Text(
          taken ? '已拍摄' : '待拍摄',
          style: AppText.captionSm.copyWith(
            color: taken ? AppTheme.accentColor : Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
          ),
        ),
      ),
    );
  }
}
