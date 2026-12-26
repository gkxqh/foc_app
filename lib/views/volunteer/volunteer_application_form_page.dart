import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../models/volunteer_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/volunteer_service.dart';
import 'volunteer_common.dart';

/// 新建/编辑个人申请草稿（非活动申报）。保存后由详情页提交审批。
class VolunteerApplicationFormPage extends StatefulWidget {
  const VolunteerApplicationFormPage({super.key, this.application});

  final VolunteerApplication? application;

  @override
  State<VolunteerApplicationFormPage> createState() =>
      _VolunteerApplicationFormPageState();
}

class _VolunteerApplicationFormPageState
    extends State<VolunteerApplicationFormPage> {
  final _service = VolunteerService.instance;
  final _activity = TextEditingController();
  final _dateController = TextEditingController();
  final _points = TextEditingController();
  final _basis = TextEditingController();
  List<String> _categories = const [];
  List<String> _departments = const [];
  String _category = '';
  String _department = '';
  String _date = '';
  bool _loading = true;
  bool _saving = false;
  String _error = '';

  bool get _isEdit => widget.application != null;

  @override
  void initState() {
    super.initState();
    final a = widget.application;
    if (a != null) {
      _activity.text = a.activity;
      _points.text = fmtPoints(a.points);
      _basis.text = a.basis;
      _category = a.category;
      _department = a.department;
      _date = a.completedOn;
      _dateController.text = _date;
    }
    _init();
  }

  Future<void> _init() async {
    final auth = context.read<AuthProvider>();
    bindVolunteerAuth(auth);
    final res = await _service.me();
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _loading = false;
        _error = resultMessage(res, fallback: '加载表单选项失败');
      });
      return;
    }
    final me = res.data!;
    _categories = me.categories;
    _departments = me.departments;
    if (_date.isEmpty) _date = dateOnly(DateTime.now());
    _dateController.text = _date;
    if (_category.isEmpty && _categories.isNotEmpty) {
      _category = _categories.first;
    }
    if (_department.isEmpty) {
      _department = _departments.contains(me.user.department)
          ? me.user.department
          : (_departments.isNotEmpty ? _departments.first : '');
    }
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _activity.dispose();
    _dateController.dispose();
    _points.dispose();
    _basis.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final initial = DateTime.tryParse(_date) ?? DateTime.now();
    final picked = await showFyDatePicker(
      context,
      initial: initial,
      first: DateTime(2020, 1, 1),
      last: DateTime.now().add(const Duration(days: 366)),
    );
    if (picked != null && mounted) {
      setState(() {
        _date = dateOnly(picked);
        _dateController.text = _date;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final activity = _activity.text.trim();
    final basis = _basis.text.trim();
    final points = double.tryParse(_points.text.trim()) ?? 0;
    if (activity.isEmpty) {
      volunteerToast(context, '请填写贡献事项', error: true);
      return;
    }
    if (_category.isEmpty) {
      volunteerToast(context, '请选择贡献类别', error: true);
      return;
    }
    if (_department.isEmpty) {
      volunteerToast(context, '请选择业务部门', error: true);
      return;
    }
    if (basis.isEmpty) {
      volunteerToast(context, '请填写计分依据', error: true);
      return;
    }
    final body = {
      'activity': activity,
      'category': _category,
      'department': _category == '修机贡献' ? '维修部' : _department,
      'completedOn': _date,
      'points': points,
      'basis': basis,
    };
    setState(() => _saving = true);
    final res = _isEdit
        ? await _service.updateApplication(widget.application!.id, body)
        : await _service.createApplication(body);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!res.ok) {
      volunteerToast(context, resultMessage(res), error: true);
      return;
    }
    Navigator.of(context).pop(res.data);
  }

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: _isEdit ? 'EDIT APPLICATION' : 'NEW APPLICATION',
      title: _isEdit ? '编辑草稿' : '新建申请',
      body: _loading
          ? const FyBody(children: [FySkeleton(height: 220)])
          : _error.isNotEmpty
          ? volunteerError(_init, _error)
          : FyBody(
              children: [
                FyPanel(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FyField(
                        controller: _activity,
                        label: '贡献事项',
                        hint: '如：参加迎新志愿活动',
                        maxLength: 500,
                      ),
                      const SizedBox(height: 14),
                      FySelect(
                        label: '贡献类别',
                        options: _categories,
                        value: _category,
                        onChanged: (v) => setState(() => _category = v),
                      ),
                      const SizedBox(height: 14),
                      FySelect(
                        label: '业务部门',
                        options: _departments,
                        value: _department,
                        onChanged: (v) => setState(() => _department = v),
                      ),
                      const SizedBox(height: 14),
                      FyPressRow(
                        onTap: _pickDate,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: FyField(
                          controller: _dateController,
                          enabled: false,
                          label: '完成日期',
                          helper: '点击选择日期',
                        ),
                      ),
                      const SizedBox(height: 14),
                      FyField(
                        controller: _points,
                        label: '申报分值',
                        hint: '如 2 或 0.5',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        helper: '修机贡献的部门固定为维修部；提交时须附证明照片。',
                      ),
                      const SizedBox(height: 14),
                      FyField(
                        controller: _basis,
                        label: '计分依据',
                        hint: '说明事项内容与对应规则条款',
                        maxLines: 4,
                        maxLength: 3000,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                FyButton(
                  _isEdit ? '保存修改' : '保存草稿',
                  icon: Icons.save_outlined,
                  expand: true,
                  busy: _saving,
                  onPressed: _save,
                ),
              ],
            ),
    );
  }
}
