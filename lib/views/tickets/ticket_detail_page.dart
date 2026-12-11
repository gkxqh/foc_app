import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/constants/ticket_status.dart';
import '../../core/network/api_client.dart';
import '../../fy/fy.dart';
import '../../models/ticket_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/dev_options_provider.dart';
import '../../providers/ticket_provider.dart';
import '../common/image_preview.dart';
import 'give_order_page.dart';

/// 工单详情整页：顶栏（转单入口）+ [TicketDetailView] 内容体。
/// 宽屏双栏的右栏直接嵌 [TicketDetailView]，不经过本页。
class TicketDetailPage extends StatefulWidget {
  const TicketDetailPage({super.key, required this.ticket});

  final TicketModel ticket;

  @override
  State<TicketDetailPage> createState() => _TicketDetailPageState();
}

class _TicketDetailPageState extends State<TicketDetailPage> {
  // 顶栏转单入口依赖最新状态；内容体状态变化经 onChanged 镜像过来
  late TicketModel _current;

  @override
  void initState() {
    super.initState();
    _current = widget.ticket;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final ticket = _current;
    final canShareTranscode =
        auth.isTechnician &&
        !ticket.isFinished &&
        (ticket.transcode?.isNotEmpty ?? false);

    return FyPage(
      en: 'TICKET',
      title: '工单详情',
      actions: [
        // 转单码 = 工单号 + 服务端下发的 6 位 tvcode（与小程序原版一致）；
        // 服务端会校验 tvcode，未获取到时隐藏入口而非伪造
        if (canShareTranscode)
          FyIconButton(
            icon: Icons.qr_code,
            label: '生成转单凭证',
            onTap: () => pushFyPage(
              context,
              GiveOrderPage(
                transcodeToShare: '${ticket.id}${ticket.transcode}',
              ),
            ),
          ),
      ],
      body: TicketDetailView(
        ticket: widget.ticket,
        onChanged: (next) {
          if (next.repairStatus != _current.repairStatus ||
              next.completeImageUrl != _current.completeImageUrl) {
            setState(() => _current = next);
          }
        },
      ),
    );
  }
}

/// 工单详情内容体：步骤条、状态、故障与联系信息、凭证，以及按状态机开放的
/// 底部操作。双栏模式下由宿主给 [controller]；状态流转经 [onChanged] 上报，
/// 操作终结（结束/取消）走 [onFinished] 而不是自己 pop。
class TicketDetailView extends StatefulWidget {
  const TicketDetailView({
    super.key,
    required this.ticket,
    this.controller,
    this.onChanged,
    this.onFinished,
  });

  final TicketModel ticket;
  final ScrollController? controller;
  final ValueChanged<TicketModel>? onChanged;
  final VoidCallback? onFinished;

  @override
  State<TicketDetailView> createState() => _TicketDetailViewState();
}

class _TicketDetailViewState extends State<TicketDetailView> {
  late TicketModel _ticket;
  bool _isUploadingCompleteImg = false;
  bool _isActionBusy = false; // 确认/结束/关闭/取消等操作的防重标志

  @override
  void initState() {
    super.initState();
    _ticket = widget.ticket;
  }

  // 联系方式展示值：qq_number 存储格式为 "联系方式类型|号码"，展示时去掉类型前缀
  String? get _plainPhone {
    final p = _ticket.phone;
    return (p == null || p.isEmpty) ? null : p;
  }

  String? get _plainQq {
    final q = _ticket.qqNumber;
    if (q == null || q.isEmpty) return null;
    final parts = q.split('|');
    return parts.length > 1 ? parts.sublist(1).join('|') : q;
  }

  void _copyToClipboard(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    HapticFeedback.selectionClick();
    showFyToast(context, '$label已复制：$value', tone: FyTone.ok);
  }

  /// 状态变化同步给宿主（整页顶栏的转单入口）
  void _updateTicket(TicketModel next) {
    setState(() => _ticket = next);
    widget.onChanged?.call(next);
  }

  // 操作等效「离开详情」：整页模式 pop，双栏嵌入模式回调宿主刷新列表
  void _finish() {
    if (widget.onFinished != null) {
      widget.onFinished!();
    } else {
      Navigator.pop(context);
    }
  }

  int _getStepIndex(String status) {
    switch (status) {
      case 'Pending':
        return 0;
      case 'Repairing':
        return 1;
      case 'UserConfirming':
      case 'TechConfirming':
        return 2;
      case 'Done':
      case 'Closed':
      case 'Canceled':
        return 3;
      default:
        return 0;
    }
  }

  // 选择图片来源：拍照或相册，返回 null 表示用户取消
  Future<ImageSource?> _pickImageSource() {
    return showFySheet<ImageSource>(
      context,
      en: 'IMAGE',
      title: '上传维修凭证',
      children: [
        FyPressRow(
          onTap: () => Navigator.pop(context, ImageSource.camera),
          child: Row(
            children: [
              const Icon(Icons.photo_camera_outlined, size: 20),
              const SizedBox(width: 12),
              Text('拍照', style: FyType.text(15, weight: 600)),
            ],
          ),
        ),
        FyPressRow(
          onTap: () => Navigator.pop(context, ImageSource.gallery),
          child: Row(
            children: [
              const Icon(Icons.photo_outlined, size: 20),
              const SizedBox(width: 12),
              Text('从相册选择', style: FyType.text(15, weight: 600)),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _uploadCompleteImage() async {
    final source = await _pickImageSource();
    if (source == null || !mounted) return;

    final picker = ImagePicker();
    final XFile? file;
    try {
      file = await picker.pickImage(source: source, imageQuality: 80);
    } catch (_) {
      // 相机/相册权限被拒等场景：image_picker 会抛出异常而非返回 null
      if (!mounted) return;
      showFyToast(
        context,
        source == ImageSource.camera ? '无法打开相机，请检查相机权限设置' : '无法打开相册，请检查权限设置',
        tone: FyTone.danger,
      );
      return;
    }
    if (file == null) return;

    setState(() => _isUploadingCompleteImg = true);
    final res = await ApiClient().uploadImage(file);

    if (!mounted) return;

    if (res.success && res.data != null) {
      final ticketProvider = context.read<TicketProvider>();
      final ok = await ticketProvider.setCompleteImage(_ticket.id, res.data!);
      if (!mounted) return;
      if (ok) {
        _updateTicket(_ticket.copyWith(completeImageUrl: res.data));
        if (!mounted) return;
        showFyToast(context, '维修凭证上传成功', tone: FyTone.ok);
      } else {
        // 图片已上传但未关联到工单，必须明确告知，否则技术员以为凭证已生效
        showFyToast(context, '凭证上传成功但关联工单失败，请重新上传', tone: FyTone.warn);
      }
    } else {
      if (!mounted) return;
      showFyToast(context, res.message ?? '图片上传失败', tone: FyTone.danger);
    }
    if (mounted) setState(() => _isUploadingCompleteImg = false);
  }

  /// 技术员未上传维修凭证时弹窗引导上传；返回 false 表示不具备继续确认的条件
  Future<bool> _ensureCompleteImageUploaded() async {
    if (_ticket.completeImageUrl != null &&
        _ticket.completeImageUrl!.isNotEmpty) {
      return true;
    }
    // 未上传凭证：仅弹出提示要求上传，不自动进入拍照
    final goUpload = await showFyConfirm(
      context,
      en: 'EVIDENCE',
      title: '请先上传维修凭证',
      body: '确认完成前，需要先上传维修完成凭证图片。',
      confirmText: '去上传',
      cancelText: '我知道了',
    );
    if (goUpload && mounted) {
      _uploadCompleteImage();
    }
    return false;
  }

  Future<void> _confirmTicket(bool isTech) async {
    if (isTech && !await _ensureCompleteImageUploaded()) return;
    if (!mounted) return;

    final newStatus = isTech ? 'UserConfirming' : 'TechConfirming';

    final ok = await showFyConfirm(
      context,
      en: 'CONFIRM',
      title: '确认完成维修？',
      body: '只有用户与技术员双方确认后，工单才会正式关闭。',
    );

    if (!ok) return;
    if (!mounted || _isActionBusy) return;
    setState(() => _isActionBusy = true);

    final ticketProvider = context.read<TicketProvider>();
    final success = await ticketProvider.changeTicketStatus(
      _ticket.id,
      newStatus,
    );

    if (!mounted) return;
    setState(() => _isActionBusy = false);

    if (success) {
      _updateTicket(_ticket.copyWith(repairStatus: newStatus));
      showFyToast(context, '已提交完成确认', tone: FyTone.ok);
    } else {
      showFyToast(context, '操作失败', tone: FyTone.danger);
    }
  }

  Future<void> _completeDirectly() async {
    if (_isActionBusy) return;
    final ok = await showFyConfirm(
      context,
      en: 'DIRECT FINISH',
      title: '直接结束工单？',
      body: '工单将立即置为已完成，跳过用户确认。建议确认用户已知晓维修结果，并已上传维修凭证。',
      confirmText: '结束工单',
    );
    if (!ok || !mounted || _isActionBusy) return;
    setState(() => _isActionBusy = true);

    final ticketProvider = context.read<TicketProvider>();
    final okDone = await ticketProvider.completeTicket(_ticket.id);
    if (!mounted) return;
    setState(() => _isActionBusy = false);
    if (okDone) {
      showFyToast(context, '工单已结束', tone: FyTone.ok);
      _finish();
    } else {
      showFyToast(context, '操作失败，请稍后重试', tone: FyTone.danger);
    }
  }

  // 技术员在「等待技术员确认」(TechConfirming) 的最终确认，对齐小程序 completeTheTicket
  Future<void> _completeTicket() async {
    if (_isActionBusy) return;
    if (!await _ensureCompleteImageUploaded()) return;
    if (!mounted) return;
    final ok = await showFyConfirm(
      context,
      en: 'FINISH',
      title: '确认维修完成？',
      body: '用户已确认维修完成，确认后工单将正式结束。',
      confirmText: '确认完成',
    );
    if (!ok || !mounted || _isActionBusy) return;
    setState(() => _isActionBusy = true);

    final ticketProvider = context.read<TicketProvider>();
    final okDone = await ticketProvider.completeTicket(_ticket.id);
    if (!mounted) return;
    setState(() => _isActionBusy = false);
    if (okDone) {
      showFyToast(context, '工单已完成', tone: FyTone.ok);
      _finish();
    } else {
      showFyToast(context, '操作失败，请稍后重试', tone: FyTone.danger);
    }
  }

  // 技术员强制关闭异常工单（Closed），与小程序 closeTheTicket 对齐
  Future<void> _forceCloseTicket() async {
    if (_isActionBusy) return;
    final ok = await showFyConfirm(
      context,
      en: 'FORCE CLOSE',
      title: '强制关闭工单',
      body: '确认强制关闭工单吗？该功能仅在异常情况下使用。',
      confirmText: '强制关闭',
      danger: true,
    );

    if (!ok || !mounted || _isActionBusy) return;
    setState(() => _isActionBusy = true);

    final ticketProvider = context.read<TicketProvider>();
    final success = await ticketProvider.changeTicketStatus(
      _ticket.id,
      'Closed',
    );
    if (!mounted) return;
    setState(() => _isActionBusy = false);
    if (success) {
      _updateTicket(_ticket.copyWith(repairStatus: 'Closed'));
      showFyToast(context, '工单已强制关闭', tone: FyTone.ok);
    } else {
      showFyToast(context, '操作失败，请稍后重试', tone: FyTone.danger);
    }
  }

  Future<void> _cancelTicket() async {
    final ok = await showFyConfirm(
      context,
      en: 'CANCEL',
      title: '取消报修工单？',
      body: '确定要取消此工单吗？',
      confirmText: '取消工单',
      danger: true,
    );

    if (!ok || !mounted || _isActionBusy) return;
    setState(() => _isActionBusy = true);

    final ticketProvider = context.read<TicketProvider>();
    final success = await ticketProvider.changeTicketStatus(
      _ticket.id,
      'Canceled',
    );
    if (!mounted) return;
    setState(() => _isActionBusy = false);
    if (success) {
      showFyToast(context, '工单已取消', tone: FyTone.ok);
      _finish();
    } else {
      showFyToast(context, '取消失败，请稍后重试', tone: FyTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final auth = context.watch<AuthProvider>();
    final isTech = auth.isTechnician;
    // 「无需确认直接结束工单」默认隐藏，仅在开发者选项中开启后显示
    final directFinishEnabled = context
        .watch<DevOptionsProvider>()
        .directFinishEnabled;
    final stepIndex = _getStepIndex(_ticket.repairStatus);
    final abnormal =
        _ticket.repairStatus == 'Canceled' || _ticket.repairStatus == 'Closed';
    final hasCompleteImage =
        _ticket.completeImageUrl != null &&
        _ticket.completeImageUrl!.isNotEmpty;
    final hasPurchaseDate =
        _ticket.purchaseDate != null && _ticket.purchaseDate!.isNotEmpty;

    return ListView(
      controller: widget.controller,
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        32 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        // 步骤条（取消/关闭走异常红终态）
        FyPanel(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
          child: FySteps(
            labels: [
              '电脑报修',
              '技术员接单',
              if (_ticket.repairStatus == 'UserConfirming')
                '用户确认'
              else if (_ticket.repairStatus == 'TechConfirming')
                '技术员确认'
              else
                '维修确认',
              if (_ticket.repairStatus == 'Canceled')
                '已取消'
              else if (_ticket.repairStatus == 'Closed')
                '已关闭'
              else
                '工单完成',
            ],
            current: stepIndex,
            abnormalLast: abnormal,
          ),
        ),
        const SizedBox(height: 12),

        // 状态行：当前状态 + 创建时间，左旗用状态语义色
        FyNotice(
          '当前状态：${ticketStatusLabel(_ticket.repairStatus)} · 创建于 ${_ticket.createTime}',
          tone: ticketStatusTone(_ticket.repairStatus),
        ),
        const SizedBox(height: 12),

        // 线下集中维修：待接单时用户出示二维码，技术员「扫码接单」扫描即可接单
        if (!isTech &&
            _ticket.campus == '线下' &&
            _ticket.repairStatus == 'Pending' &&
            _ticket.claimQrPayload != null) ...[
          _buildOfflineClaimQrCard(c),
          const SizedBox(height: 12),
        ],

        // 故障详情
        FyPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FyTag(_ticket.campus, tone: FyTone.info),
                  FyTag(_ticket.computerBrand, tone: FyTone.work),
                  Text(
                    _ticket.faultType,
                    style: FyType.disp(17, weight: 700, color: c.ink),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FyKV('设备类型', _ticket.deviceType),
              FyKV('设备品牌', _ticket.computerBrand),
              if (_ticket.model != null && _ticket.model!.isNotEmpty)
                FyKV('设备型号', _ticket.model!),
              FyKV(
                '保修状态',
                _ticket.warrantyStatus == 'under'
                    ? '在保'
                    : _ticket.warrantyStatus == 'expired'
                    ? '过保'
                    : '未知',
              ),
              FyKV('设备问题', _ticket.faultType, last: !hasPurchaseDate),
              if (hasPurchaseDate)
                FyKV('购买日期', _ticket.purchaseDate!, last: true),
              const SizedBox(height: 10),
              Text('故障描述：', style: FyType.text(13, color: c.dim)),
              const SizedBox(height: 4),
              Text(
                _ticket.repairDescription,
                style: FyType.text(14, color: c.ink, height: 1.5),
              ),
              if (_ticket.repairImageUrl.isNotEmpty) ...[
                const SizedBox(height: 12),
                _TicketImage(
                  imageUrl: _ticket.repairImageUrl,
                  onTap: () =>
                      showImagePreview(context, _ticket.repairImageUrl),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 联系方式
        FyPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FyEyebrow('CONTACT', slash: true),
              const SizedBox(height: 8),
              _contactRow(context, '机主昵称', _ticket.ownerNickname, first: true),
              _contactRow(context, '联系电话', _plainPhone),
              _contactRow(context, 'QQ号', _plainQq),
            ],
          ),
        ),

        // 维修完成凭证 (如果已上传)
        if (hasCompleteImage) ...[
          const SizedBox(height: 12),
          FyPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FyEyebrow('EVIDENCE', slash: true),
                const SizedBox(height: 4),
                Text(
                  '技术员维修完成凭证',
                  style: FyType.disp(15, weight: 700, color: c.ink),
                ),
                const SizedBox(height: 12),
                _TicketImage(
                  imageUrl: _ticket.completeImageUrl!,
                  onTap: () =>
                      showImagePreview(context, _ticket.completeImageUrl!),
                ),
              ],
            ),
          ),
        ],

        // 底部操作区：各操作按钮按工单状态开放，防止绕过状态机
        if (!_ticket.isFinished) ...[
          const SizedBox(height: 24),
          if (isTech) ...[
            FyButton(
              hasCompleteImage ? '重新上传维修凭证' : '上传维修完成凭证图片',
              kind: FyButtonKind.ghost,
              expand: true,
              icon: Icons.add_a_photo_outlined,
              busy: _isUploadingCompleteImg,
              onPressed: _isUploadingCompleteImg ? null : _uploadCompleteImage,
            ),
            if (_ticket.repairStatus == 'Repairing') ...[
              const SizedBox(height: 10),
              FyButton(
                '请求用户确认完成',
                expand: true,
                icon: Icons.check_circle_outline,
                onPressed: () => _confirmTicket(true),
              ),
              if (directFinishEnabled) ...[
                const SizedBox(height: 10),
                FyButton(
                  '无需确认直接结束工单',
                  kind: FyButtonKind.ghost,
                  expand: true,
                  onPressed: _completeDirectly,
                ),
              ],
            ],
            if (_ticket.repairStatus == 'TechConfirming') ...[
              const SizedBox(height: 10),
              FyButton(
                '确认维修完成',
                expand: true,
                icon: Icons.check_circle_outline,
                onPressed: _completeTicket,
              ),
            ],
            if (_ticket.repairStatus == 'UserConfirming') ...[
              const SizedBox(height: 10),
              const FyButton('等待用户确认', expand: true),
              // 用户长期不确认时技术员可跳过等待直接结束（服务端 complete 允许该状态）
              if (directFinishEnabled) ...[
                const SizedBox(height: 10),
                FyButton(
                  '无需确认直接结束工单',
                  kind: FyButtonKind.ghost,
                  expand: true,
                  onPressed: _completeDirectly,
                ),
              ],
            ],
            const SizedBox(height: 10),
            FyButton(
              '强制关闭工单',
              kind: FyButtonKind.danger,
              expand: true,
              onPressed: _forceCloseTicket,
            ),
          ] else ...[
            // 用户在「维修中」或「等待用户确认」时均可发起确认，置为等待技术员确认
            if (_ticket.repairStatus == 'Repairing' ||
                _ticket.repairStatus == 'UserConfirming')
              FyButton(
                '确认电脑维修完成',
                expand: true,
                icon: Icons.verified_outlined,
                onPressed: () => _confirmTicket(false),
              ),
            if (_ticket.repairStatus == 'TechConfirming') ...[
              const SizedBox(height: 10),
              const FyButton('等待技术员确认', expand: true),
            ],
            if (_ticket.repairStatus == 'Pending') ...[
              const SizedBox(height: 10),
              FyButton(
                '取消报修',
                kind: FyButtonKind.danger,
                expand: true,
                onPressed: _cancelTicket,
              ),
            ],
          ],
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  /// 联系方式行：有值时整行可点复制，空值显示「未预留」
  Widget _contactRow(
    BuildContext context,
    String label,
    String? value, {
    bool first = false,
  }) {
    final hasValue = value != null && value.isNotEmpty;
    return FyPressRow(
      accentBar: false,
      topLine: !first,
      onTap: hasValue ? () => _copyToClipboard(label, value) : null,
      padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 10),
      child: Row(
        children: [
          Text(label, style: FyType.text(14, color: FyColors.of(context).dim)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              hasValue ? value : '未预留',
              textAlign: TextAlign.right,
              style: FyType.mono(13, color: FyColors.of(context).ink),
            ),
          ),
          if (hasValue) ...[
            const SizedBox(width: 8),
            Icon(
              Icons.copy_outlined,
              size: 16,
              color: FyColors.of(context).dim,
            ),
          ],
        ],
      ),
    );
  }

  /// 线下集中维修的现场接单二维码：内容与技术员「扫码接单」识别的
  /// 服务端 qrcode_url 同构（[give];单号;order_hash），接单后凭据轮换自动失效
  Widget _buildOfflineClaimQrCard(FyColors c) {
    final payload = _ticket.claimQrPayload!;
    return FyPanel(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.qr_code, size: 18, color: c.mark),
              const SizedBox(width: 6),
              Text(
                '现场接单二维码',
                style: FyType.disp(15, weight: 700, color: c.ink),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '向现场技术员出示此码，扫码即可接单；工单被接单后二维码自动失效',
            textAlign: TextAlign.center,
            style: FyType.text(12, color: c.dim, height: 1.5),
          ),
          const SizedBox(height: 14),
          // QR 底恒白保证可扫
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(12),
            child: QrImageView(
              data: payload,
              version: QrVersions.auto,
              size: 200,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: Color(0xFF17181C),
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Color(0xFF17181C),
              ),
            ),
          ),
          const SizedBox(height: 10),
          // 扫码失败时的兜底：复制接单码发给技术员，走「手动输码」同样可接单
          FyButton(
            '复制接单码',
            kind: FyButtonKind.ghost,
            icon: Icons.copy_outlined,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: payload));
              HapticFeedback.selectionClick();
              showFyToast(context, '接单码已复制，可发给技术员手动输码', tone: FyTone.ok);
            },
          ),
        ],
      ),
    );
  }
}

/// 工单图片：定高 180，加载失败时用斜线纹占位。
class _TicketImage extends StatelessWidget {
  const _TicketImage({required this.imageUrl, required this.onTap});

  final String imageUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        height: 180,
        width: double.infinity,
        child: CachedNetworkImage(
          imageUrl: imageUrl,
          fit: BoxFit.cover,
          errorWidget: (context, url, error) => FyHatch(
            child: Center(child: FyMono('图片加载失败', size: 12, color: c.dim)),
          ),
          placeholder: (context, url) => FyHatch(color: c.rule, alpha: 0.5),
        ),
      ),
    );
  }
}
