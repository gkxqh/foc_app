import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../fy/fy.dart';
import '../../../providers/overhaul_provider.dart';
import '../../../services/overhaul_api_service.dart';

/// 扫二维码领取工单：对准 6 号位屏幕上的领取二维码，
/// 或手动粘贴完整链接 / 领取码。成功后回到工作台刷新。
class TechScanClaimPage extends StatefulWidget {
  const TechScanClaimPage({super.key});

  @override
  State<TechScanClaimPage> createState() => _TechScanClaimPageState();
}

class _TechScanClaimPageState extends State<TechScanClaimPage> {
  final MobileScannerController _controller = MobileScannerController();
  final _manualController = TextEditingController();
  bool _submitting = false;
  bool _handled = false;
  String? _error;
  String? _lastInvalidRaw;
  DateTime? _lastInvalidAt;

  @override
  void dispose() {
    _controller.dispose();
    _manualController.dispose();
    super.dispose();
  }

  Future<void> _claim(String raw) async {
    if (_submitting) return;
    final token = OverhaulConstants.extractClaimToken(raw);
    if (token == null) {
      setState(() {
        _lastInvalidRaw = raw;
        _lastInvalidAt = DateTime.now();
        _handled = false;
        _error = '这不是领取二维码，请对准 6 号位出示的二维码，或在下方粘贴领取码。';
      });
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await OverhaulApiService().claimOrder(token);
      if (!mounted) return;
      if (res.success) {
        _handled = true;
        HapticFeedback.mediumImpact();
        if (mounted) {
          final navigator = Navigator.of(context);
          await context.read<OverhaulProvider>().loadTechOrders(force: true);
          if (!mounted) return;
          // 轻提示走全局 Overlay：pop 后仍可见
          showFyToast(context, '领取成功', tone: FyTone.ok);
          navigator.pop(true);
        }
      } else {
        HapticFeedback.heavyImpact();
        setState(() {
          _error = res.message ?? '领取失败，请重试';
          _handled = false; // 失败后允许继续扫码
        });
        _controller.start();
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPage(
      en: 'CLAIM',
      title: '扫二维码领取',
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: (capture) {
                    if (_handled || _submitting) return;
                    final code = capture.barcodes.firstOrNull;
                    final raw = code?.rawValue;
                    if (raw != null && raw.isNotEmpty) {
                      if (_lastInvalidRaw == raw &&
                          _lastInvalidAt != null &&
                          DateTime.now().difference(_lastInvalidAt!) <
                              const Duration(seconds: 2)) {
                        return;
                      }
                      _handled = true;
                      _claim(raw);
                    }
                  },
                ),
                // 取景框
                IgnorePointer(
                  child: Center(
                    child: Container(
                      width: 240,
                      height: 240,
                      decoration: BoxDecoration(
                        border: Border.all(color: c.paper.withValues(alpha: 0.7), width: 2),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 16,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      color: c.ink,
                      child: Text(
                        '对准 6 号位屏幕上的领取二维码',
                        style: FyType.text(13, color: c.paper),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 粘贴领取码面板
          Container(
            decoration: BoxDecoration(
              color: c.panel,
              border: Border(top: BorderSide(color: c.rule)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FyField(
                  controller: _manualController,
                  label: '或粘贴领取码 / 二维码链接',
                  hint: '完整链接或领取码',
                ),
                const SizedBox(height: 12),
                FyButton(
                  '领取',
                  large: true,
                  expand: true,
                  busy: _submitting,
                  onPressed: _submitting ? null : () => _claim(_manualController.text),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  FyMsg(_error!),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
