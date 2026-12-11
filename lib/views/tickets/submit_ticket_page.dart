import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../../fy/fy.dart';
import '../../models/ticket_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/ticket_provider.dart';
import '../common/image_preview.dart';
import 'ticket_detail_page.dart';

/// 报修表单：设备信息、故障描述、联系方式、故障图。仅在阅读完报修须知后可达。
class SubmitTicketPage extends StatefulWidget {
  const SubmitTicketPage({super.key});

  @override
  State<SubmitTicketPage> createState() => _SubmitTicketPageState();
}

class _SubmitTicketPageState extends State<SubmitTicketPage> {
  final _descriptionController = TextEditingController();
  final _phoneController = TextEditingController();
  final _contactNumberController = TextEditingController();
  final _modelController = TextEditingController();

  String _purchaseDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
  String _deviceType = ApiConstants.deviceTypes.first;
  String _brand = ApiConstants.brands.first;
  String _faultType = ApiConstants.problemTypes.first;
  String _campus = ApiConstants.campuses.first;
  String _contactType = ApiConstants.contactTypes.first;
  String _warrantyStatus = 'unknown'; // expired, under, unknown
  int _duoCampus = 0; // 是否接受跨校区维修（服务端工单记录该意愿）
  bool _isOffline = false;

  // 提交时校验；错误文案显示在对应字段下
  String? _descriptionError;
  String? _phoneError;
  String? _contactNumberError;

  final List<String> _uploadedImageUrls = [];
  bool _isUploadingImage = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().user;
    if (user != null) {
      _phoneController.text = user.phone;
      if (user.campus.isNotEmpty &&
          ApiConstants.campuses.contains(user.campus)) {
        _campus = user.campus;
      }
      if (user.qq != null && user.qq!.isNotEmpty) {
        _contactNumberController.text = user.qq!;
      }
    }
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _phoneController.dispose();
    _contactNumberController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  Future<void> _pickPurchaseDate() async {
    final picked = await showFyDatePicker(
      context,
      initial: DateTime.tryParse(_purchaseDate) ?? DateTime.now(),
      first: DateTime(2010),
      last: DateTime.now(),
    );
    if (picked == null || !mounted) return;
    setState(() => _purchaseDate = DateFormat('yyyy-MM-dd').format(picked));
  }

  Future<void> _pickAndUploadImage() async {
    final picker = ImagePicker();
    final XFile? pickedFile;
    try {
      pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );
    } catch (_) {
      // 相册权限被拒等场景：image_picker 会抛出异常而非返回 null
      if (!mounted) return;
      showFyToast(context, '无法打开相册，请检查相册权限设置', tone: FyTone.danger);
      return;
    }

    if (pickedFile == null) return;

    setState(() => _isUploadingImage = true);

    final res = await ApiClient().uploadImage(pickedFile);

    if (!mounted) return;

    setState(() => _isUploadingImage = false);

    if (res.success && res.data != null && res.data!.isNotEmpty) {
      setState(() => _uploadedImageUrls.add(res.data!));
      showFyToast(context, '图片上传成功', tone: FyTone.ok);
    } else {
      showFyToast(context, res.message ?? '图片上传失败', tone: FyTone.danger);
    }
  }

  bool _validate() {
    final description = _descriptionController.text.trim();
    final phone = _phoneController.text.trim();
    final contactNumber = _contactNumberController.text.trim();
    setState(() {
      _descriptionError = description.isEmpty ? '请填写问题描述' : null;
      _phoneError = !RegExp(r'^\d{11}$').hasMatch(phone) ? '请输入11位手机号' : null;
      _contactNumberError = contactNumber.isEmpty ? '请输入联系账号' : null;
    });
    return _descriptionError == null &&
        _phoneError == null &&
        _contactNumberError == null;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_validate()) return;

    final ok = await showFyConfirm(
      context,
      en: 'SUBMIT',
      title: '确认提交报修？',
      body: '工单提交后不可更改；飞扬维修技术员将根据您预留的信息与您联系。',
      confirmText: '确认提交',
    );

    if (!ok) return;
    if (!mounted || _isSubmitting) return;
    setState(() => _isSubmitting = true);

    final ticketProvider = context.read<TicketProvider>();
    final auth = context.read<AuthProvider>();

    final finalImageUrl = _uploadedImageUrls.isNotEmpty
        ? _uploadedImageUrls.first
        : ApiConstants.defaultTicketImage;
    // 注意：后端 /v1/ticket/create 的 image 为单值字段，多图仅有第一张生效（与小程序原版一致）

    final success = await ticketProvider.submitTicket(
      uid: auth.user?.uid,
      userNick: auth.user?.nickname,
      purchaseDate: _purchaseDate,
      phone: _phoneController.text.trim(),
      deviceType: _deviceType,
      computerBrand: _brand,
      description: _descriptionController.text.trim(),
      imageUrl: finalImageUrl,
      faultType: _faultType,
      qqOrContact: '$_contactType|${_contactNumberController.text.trim()}',
      campus: _isOffline ? '线下' : _campus,
      duoCampus: _duoCampus,
      warrantyStatus: _warrantyStatus,
      model: _modelController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (success) {
      HapticFeedback.mediumImpact();
      showFyToast(context, '报修工单提交成功！', tone: FyTone.ok);
      if (auth.user != null) {
        if (_isOffline) {
          // 线下维修：用户现场就要出示接单二维码，等列表刷新后直达新工单详情；
          // 定位失败（网络异常等）时退回普通流程，可稍后在工单列表打开
          await ticketProvider.fetchTickets(
            role: auth.user!.role,
            uid: auth.user!.uid,
          );
          if (!mounted) return;
          final newTicket = _newestPendingOfflineTicket(ticketProvider);
          if (!mounted) return;
          if (newTicket != null) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => TicketDetailPage(ticket: newTicket),
              ),
            );
            return;
          }
        } else {
          ticketProvider.fetchTickets(
            role: auth.user!.role,
            uid: auth.user!.uid,
          );
        }
      }
      Navigator.pop(context);
    } else {
      showFyToast(
        context,
        ticketProvider.lastActionError ?? '提交失败，请稍后重试',
        tone: FyTone.danger,
      );
    }
  }

  /// 刷新后的工单列表按单号倒序，取最近一张待接单的线下工单即本次新提交的单
  TicketModel? _newestPendingOfflineTicket(TicketProvider provider) {
    for (final t in provider.activeTickets) {
      if (t.campus == '线下' &&
          t.repairStatus == 'Pending' &&
          t.claimQrPayload != null) {
        return t;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPage(
      en: 'SUBMIT',
      title: '提交设备报修',
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              32 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              FyPanel(
                child: _group('DEVICE', '基本设备信息', [
                  FySelect(
                    label: '设备类型',
                    options: ApiConstants.deviceTypes,
                    value: _deviceType,
                    onChanged: (v) => setState(() => _deviceType = v),
                  ),
                  const SizedBox(height: 16),
                  FySelect(
                    label: '设备品牌',
                    options: ApiConstants.brands,
                    value: _brand,
                    onChanged: (v) => setState(() => _brand = v),
                  ),
                  const SizedBox(height: 16),
                  FyField(
                    controller: _modelController,
                    label: '具体型号 (选填)',
                    hint: '如联想小新Pro 16 / 华硕天选7 Pro Max',
                  ),
                  const SizedBox(height: 16),
                  FySelect(
                    label: '在保状态',
                    options: const ['过保', '在保', '未知'],
                    value: switch (_warrantyStatus) {
                      'expired' => '过保',
                      'under' => '在保',
                      _ => '未知',
                    },
                    onChanged: (v) => setState(() {
                      _warrantyStatus = switch (v) {
                        '过保' => 'expired',
                        '在保' => 'under',
                        _ => 'unknown',
                      };
                    }),
                  ),
                  const SizedBox(height: 16),
                  _dateField(context),
                ]),
              ),
              const SizedBox(height: 14),
              FyPanel(
                child: _group('FAULT', '故障与送修信息', [
                  FySelect(
                    label: '问题类型',
                    options: ApiConstants.problemTypes,
                    value: _faultType,
                    onChanged: (v) => setState(() => _faultType = v),
                  ),
                  const SizedBox(height: 8),
                  _switchRow(
                    '是否线下接单',
                    '参加社团大型线下集中维修时勾选，提交后可出示现场接单二维码',
                    _isOffline,
                    (v) => setState(() => _isOffline = v),
                  ),
                  _switchRow(
                    '接受跨校区维修',
                    '开启后其他校区的技术员也可处理您的工单，通常维修更快',
                    _duoCampus == 1,
                    (v) => setState(() => _duoCampus = v ? 1 : 0),
                  ),
                  if (!_isOffline) ...[
                    const SizedBox(height: 8),
                    FySelect(
                      label: '所在校区',
                      options: ApiConstants.campuses,
                      value: _campus,
                      onChanged: (v) => setState(() => _campus = v),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FyField(
                    controller: _descriptionController,
                    label: '问题详细描述',
                    hint: '请详述设备故障表现（如开机黑屏、风扇狂转、无法进入系统等）',
                    maxLines: 4,
                    error: _descriptionError,
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              FyPanel(
                child: _group('CONTACT', '联系方式', [
                  FyField(
                    controller: _phoneController,
                    label: '联系电话',
                    hint: '11 位手机号',
                    keyboardType: TextInputType.phone,
                    error: _phoneError,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 联系类型的选择器壳比字段矮一截：顶部对齐字段名行
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '联系类型',
                              style: FyType.text(
                                14,
                                weight: 500,
                                color: c.ink2,
                              ),
                            ),
                            const SizedBox(height: 8),
                            FyFieldBox(
                              onTap: () async {
                                final picked = await showFySheet<String>(
                                  context,
                                  en: 'SELECT',
                                  title: '联系类型',
                                  children: [
                                    for (final option
                                        in ApiConstants.contactTypes)
                                      FyPressRow(
                                        current: option == _contactType,
                                        onTap: () =>
                                            Navigator.of(context).pop(option),
                                        child: Text(
                                          option,
                                          style: FyType.text(
                                            15,
                                            weight: option == _contactType
                                                ? 600
                                                : 400,
                                            color: c.ink,
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                                if (picked != null) {
                                  setState(() => _contactType = picked);
                                }
                              },
                              child: Text(
                                _contactType,
                                style: FyType.text(15, color: c.ink),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: FyField(
                          controller: _contactNumberController,
                          label: '联系账号',
                          hint: '输入$_contactType',
                          error: _contactNumberError,
                        ),
                      ),
                    ],
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              FyPanel(
                child: _group('PHOTO', '故障图片', [
                  Text(
                    '上传故障画面、外观损坏等照片有助于技术员提前准备工具（目前支持 1 张，工单将使用第一张）。',
                    style: FyType.text(12, color: c.dim, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final url in _uploadedImageUrls)
                        _imageTile(context, url),
                      if (_uploadedImageUrls.isEmpty) _uploadTile(context),
                    ],
                  ),
                ]),
              ),
              const SizedBox(height: 24),
              FyButton(
                '确认提交工单',
                large: true,
                expand: true,
                busy: _isSubmitting,
                onPressed: _isSubmitting ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 购买时间：只读外壳，点开日期滚轮。
  Widget _dateField(BuildContext context) {
    final c = FyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('购买时间', style: FyType.text(14, weight: 500, color: c.ink2)),
        const SizedBox(height: 8),
        FyFieldBox(
          onTap: _pickPurchaseDate,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _purchaseDate,
                  style: FyType.mono(15, color: c.ink),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.calendar_today_outlined, size: 18, color: c.dim),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '用于判断保修状态，点击选择日期',
          style: FyType.text(12, color: c.dim, height: 1.4),
        ),
      ],
    );
  }

  /// 分组：黄色眉标 + 内容。
  Widget _group(String en, String cn, List<Widget> children) {
    final c = FyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(width: 14, height: 3, color: c.mark),
            const SizedBox(width: 8),
            FyEyebrow(en),
            const SizedBox(width: 10),
            Text(cn, style: FyType.disp(15, weight: 700, color: c.ink)),
          ],
        ),
        const SizedBox(height: 16),
        ...children,
      ],
    );
  }

  /// 开关行：标题 + 说明在左，开关在右。
  Widget _switchRow(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    final c = FyColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: FyType.text(14, weight: 600, color: c.ink)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: FyType.text(12, color: c.dim, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FySwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _imageTile(BuildContext context, String url) {
    final c = FyColors.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: () => showImagePreview(context, url),
          child: SizedBox(
            width: 80,
            height: 80,
            child: CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => Container(
                width: 80,
                height: 80,
                color: c.panel2,
                child: Icon(Icons.broken_image_outlined, color: c.dim),
              ),
            ),
          ),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: GestureDetector(
            onTap: () => setState(() => _uploadedImageUrls.remove(url)),
            child: Container(
              decoration: BoxDecoration(
                color: c.danger,
                shape: BoxShape.circle,
              ),
              padding: const EdgeInsets.all(2),
              child: Icon(Icons.close, size: 14, color: c.onAccent),
            ),
          ),
        ),
      ],
    );
  }

  Widget _uploadTile(BuildContext context) {
    final c = FyColors.of(context);
    return GestureDetector(
      onTap: _isUploadingImage ? null : _pickAndUploadImage,
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(border: Border.all(color: c.rule)),
        child: _isUploadingImage
            ? const Padding(padding: EdgeInsets.all(20), child: FyProgress())
            : Icon(Icons.add_a_photo_outlined, color: c.dim),
      ),
    );
  }
}
