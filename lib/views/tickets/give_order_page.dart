import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../fy/fy.dart';
import '../../providers/auth_provider.dart';
import '../../providers/ticket_provider.dart';

/// 技术员接单的第二入口，两种模式：
/// - 转单凭证（[transcodeToShare] 非空）：展示当前工单的转单码供其他技术员
///   扫码或手动输入接单；
/// - 手动接单：粘贴/输入他人提供的转单码接单。
class GiveOrderPage extends StatefulWidget {
  const GiveOrderPage({super.key, this.transcodeToShare});

  final String? transcodeToShare;

  @override
  State<GiveOrderPage> createState() => _GiveOrderPageState();
}

class _GiveOrderPageState extends State<GiveOrderPage> {
  final _codeController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      showFyToast(context, '请填写完整的转单码', tone: FyTone.warn);
      return;
    }
    if (_submitting) return;
    setState(() => _submitting = true);

    final ticketProvider = context.read<TicketProvider>();
    final err = await ticketProvider.transferTicket(code);

    if (!mounted) return;
    if (err == null) {
      HapticFeedback.mediumImpact();
      showFyToast(context, '接单成功！', tone: FyTone.ok);
      final auth = context.read<AuthProvider>();
      final user = auth.user;
      if (user != null) {
        await ticketProvider.fetchTickets(role: user.role, uid: user.uid);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } else {
      setState(() => _submitting = false);
      showFyToast(context, '接单失败: $err', tone: FyTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final share = widget.transcodeToShare;
    if (share != null) return _sharePage(context, share);
    return _manualPage(context);
  }

  Widget _sharePage(BuildContext context, String transcode) {
    return FyPage(
      en: 'TRANSFER',
      title: '转单凭证',
      body: FyBody(
        children: [
          Text(
            '请其他技术员扫码或输入转单码接单',
            style: FyType.text(
              14,
              color: FyColors.of(context).dim,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          // QR 底恒白保证可扫
          Center(
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(
                data: transcode,
                version: QrVersions.auto,
                size: 220,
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
          ),
          const SizedBox(height: 16),
          FyPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FyEyebrow('CODE', slash: true),
                const SizedBox(height: 8),
                SelectableText(
                  '转单码：$transcode',
                  style: FyType.mono(14, color: FyColors.of(context).ink),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FyButton(
            '复制转单码',
            kind: FyButtonKind.ghost,
            expand: true,
            icon: Icons.copy_outlined,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: transcode));
              HapticFeedback.selectionClick();
              showFyToast(context, '转单码已复制到剪贴板', tone: FyTone.ok);
            },
          ),
        ],
      ),
    );
  }

  Widget _manualPage(BuildContext context) {
    return FyPage(
      en: 'MANUAL CLAIM',
      title: '手动接单',
      body: FyBody(
        children: [
          Text(
            '如需接收其他技术员转让的工单，请在下方粘贴或输入转单码：',
            style: FyType.text(
              14,
              color: FyColors.of(context).dim,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          FyField(
            label: '转单码',
            hint: '单号',
            controller: _codeController,
            textInputAction: TextInputAction.done,
            enabled: !_submitting,
          ),
          const SizedBox(height: 20),
          FyButton(
            '确认接单',
            expand: true,
            busy: _submitting,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}
