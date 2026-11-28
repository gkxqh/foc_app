import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/overhaul_provider.dart';
import '../../../services/overhaul_api_service.dart';
import '../../common/app_snackbar.dart';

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
          final messenger = ScaffoldMessenger.of(context);
          final navigator = Navigator.of(context);
          await context.read<OverhaulProvider>().loadTechOrders(force: true);
          showAppSnackBarOn(messenger, '领取成功', type: SnackBarType.success);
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
    return Scaffold(
      appBar: AppBar(title: Text('扫二维码领取')),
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
                        border: Border.all(color: Colors.white70, width: 2),
                        borderRadius: BorderRadius.circular(AppRadius.card),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: AppSpacing.lg,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: const Text(
                        '对准 6 号位屏幕上的领取二维码',
                        style: TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.modal),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _manualController,
                  decoration: const InputDecoration(
                    labelText: '或粘贴领取码 / 二维码链接',
                    hintText: '完整链接或领取码',
                  ),
                  autocorrect: false,
                ),
                const SizedBox(height: AppSpacing.md),
                ElevatedButton(
                  onPressed: _submitting
                      ? null
                      : () => _claim(_manualController.text),
                  child: Text(_submitting ? '领取中...' : '领取'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _error!,
                    style: AppText.caption.copyWith(color: AppTheme.errorRed),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
