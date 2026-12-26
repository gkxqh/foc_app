import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../fy/fy.dart';
import '../../providers/auth_provider.dart';
import '../../services/fy_qr_login_service.dart';

/// 登录页「扫码」页签内嵌的统一飞扬账号扫码面板（与 IdP 登录页同通道）。
/// 出码后轮询 `?route=qr/poll`；扫码方确认后由 AuthProvider 凭 poll_token
/// 换 JWT 完成登录，成功后回调 [onLoggedIn]（由登录页统一收尾）。
class FyQrLoginPanel extends StatefulWidget {
  const FyQrLoginPanel({
    super.key,
    required this.onLoggedIn,
    this.service,
    this.pollInterval,
  });

  final VoidCallback onLoggedIn;

  /// 测试注入；为空时使用真实 IdP 服务
  final FyQrLoginService? service;

  /// 轮询间隔（测试可缩短）
  final Duration? pollInterval;

  @override
  State<FyQrLoginPanel> createState() => _FyQrLoginPanelState();
}

class _FyQrLoginPanelState extends State<FyQrLoginPanel> {
  late final FyQrLoginService _service =
      widget.service ?? FyQrLoginService();

  FyQrSession? _session;
  bool _creating = false;
  String? _createError;
  FyQrPollStatus _status = FyQrPollStatus.pending;
  bool _finishing = false;
  int _secondsLeft = 0;
  Timer? _pollTimer;
  Timer? _countdown;

  static String _platformLabel() {
    if (kIsWeb) return 'Web 登录页';
    if (Platform.isAndroid) return 'Android 手机';
    if (Platform.isIOS) return 'iPhone / iPad';
    if (Platform.isMacOS) return 'macOS 桌面版';
    if (Platform.isWindows) return 'Windows 桌面版';
    if (Platform.isLinux) return 'Linux 桌面版';
    return Platform.operatingSystem;
  }

  @override
  void initState() {
    super.initState();
    _createSession();
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }

  void _stopTimers() {
    _pollTimer?.cancel();
    _countdown?.cancel();
    _pollTimer = null;
    _countdown = null;
  }

  Future<void> _createSession() async {
    _stopTimers();
    setState(() {
      _creating = true;
      _createError = null;
      _status = FyQrPollStatus.pending;
      _finishing = false;
      _session = null;
    });
    final session = await _service.createSession(platform: _platformLabel());
    if (!mounted) return;
    if (session == null) {
      setState(() {
        _creating = false;
        _createError = _service.lastError ?? '二维码生成失败，请检查网络后重试';
      });
      return;
    }
    setState(() {
      _session = session;
      _creating = false;
      _secondsLeft = session.expiresIn.inSeconds;
    });
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_secondsLeft <= 1) {
        _stopTimers();
        setState(() {
          _secondsLeft = 0;
          _status = FyQrPollStatus.expired;
        });
        return;
      }
      setState(() => _secondsLeft -= 1);
    });
    _pollTimer = Timer.periodic(
      widget.pollInterval ?? const Duration(seconds: 2),
      (_) => _pollOnce(),
    );
  }

  Future<void> _pollOnce() async {
    final session = _session;
    if (session == null || _finishing) return;
    final result = await _service.poll(session);
    if (!mounted || _finishing) return;
    switch (result.status) {
      case FyQrPollStatus.pending:
        break;
      case FyQrPollStatus.confirmed:
        _stopTimers();
        setState(() => _finishing = true);
        final err = await context.read<AuthProvider>().loginWithFyQr(
          pollToken: session.pollToken,
        );
        if (!mounted) return;
        if (err == null) {
          widget.onLoggedIn();
        } else {
          setState(() {
            _finishing = false;
            _createError = err;
            _status = FyQrPollStatus.error;
          });
        }
      case FyQrPollStatus.expired:
      case FyQrPollStatus.cancelled:
      case FyQrPollStatus.consumed:
        _stopTimers();
        setState(() => _status = result.status);
      case FyQrPollStatus.error:
        // 瞬时网络错误不打断轮询，下一轮再试
        break;
    }
  }

  String get _overlayText {
    switch (_status) {
      case FyQrPollStatus.expired:
        return '二维码已过期';
      case FyQrPollStatus.cancelled:
        return '已在手机上拒绝本次登录';
      case FyQrPollStatus.consumed:
        return '登录码已被使用';
      case FyQrPollStatus.error:
        return _createError ?? '登录失败';
      case FyQrPollStatus.pending:
      case FyQrPollStatus.confirmed:
        return '';
    }
  }

  String get _statusText {
    if (_finishing) return '已确认，正在登录…';
    if (_createError != null) return _createError!;
    if (_creating || _session == null) return '正在生成二维码…';
    if (_status != FyQrPollStatus.pending) return '请点击刷新重新生成二维码';
    return '等待扫码… $_secondsLeft 秒后过期';
  }

  bool get _hasError => _createError != null || _status == FyQrPollStatus.error;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final showOverlay =
        _status != FyQrPollStatus.pending || _createError != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 固定白底黑码：深色模式下也保证最大对比度可扫
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: c.rule),
                ),
                child: _session == null
                    ? const SizedBox(
                        width: 196,
                        height: 196,
                        child: Center(
                          child: SizedBox(width: 120, child: FyProgress()),
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(14),
                        child: QrImageView(
                          data: _session!.qrPayload,
                          version: QrVersions.auto,
                          size: 168,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: Colors.black,
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: Colors.black,
                          ),
                        ),
                      ),
              ),
              if (showOverlay)
                Positioned.fill(
                  child: Semantics(
                    button: !_creating,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _creating ? null : _createSession,
                      child: ColoredBox(
                        color: c.ink.withValues(alpha: 0.88),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.refresh, color: c.paper, size: 32),
                            const SizedBox(height: 8),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Text(
                                _overlayText,
                                textAlign: TextAlign.center,
                                style: FyType.text(
                                  14,
                                  weight: 700,
                                  color: c.paper,
                                  height: 1.4,
                                ),
                              ),
                            ),
                            if (!_hasError) ...[
                              const SizedBox(height: 4),
                              Text(
                                '点击刷新',
                                style: FyType.text(
                                  12,
                                  color: c.paper.withValues(alpha: 0.72),
                                ),
                              ),
                            ] else ...[
                              const SizedBox(height: 4),
                              Text(
                                '点击重试',
                                style: FyType.text(
                                  12,
                                  color: c.paper.withValues(alpha: 0.72),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (_finishing)
                Positioned.fill(
                  child: ColoredBox(
                    color: c.paper.withValues(alpha: 0.86),
                    child: const Center(
                      child: SizedBox(width: 120, child: FyProgress()),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.qr_code_2_rounded, size: 15, color: c.dim),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                _statusText,
                textAlign: TextAlign.center,
                style: FyType.text(
                  13,
                  weight: 600,
                  color: _hasError ? c.danger : c.ink,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Center(
          child: FyMono(
            '用已登录的云上飞扬打开「扫一扫」扫描 · 确认后自动登录',
            size: 11,
          ),
        ),
      ],
    );
  }
}
