import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../fy/fy.dart';

/// 全屏图片预览：支持双指缩放与拖动，点击图片以外的背景关闭
void showImagePreview(BuildContext context, String imageUrl) {
  Navigator.push(
    context,
    PageRouteBuilder(
      opaque: true,
      barrierColor: Colors.black87,
      pageBuilder: (_, _, _) => _ImagePreviewPage(imageUrl: imageUrl),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

class _ImagePreviewPage extends StatelessWidget {
  final String imageUrl;

  const _ImagePreviewPage({required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    // 全屏黑底预览页无 AppBar，显式声明浅色系统栏图标，避免沿用上一页深色图标
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // 图片区域自己接管手势，这里的点击只落在图片以外的背景上
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 5,
                child: SizedBox.expand(
                  child: CachedNetworkImage(
                    imageUrl: imageUrl,
                    // 撑满视口再 contain：宽屏下大图不会按原始尺寸溢出屏幕
                    fit: BoxFit.contain,
                    // 加载期间给出反馈，避免全黑无响应感
                    placeholder: (_, _) => const _Hint(loading: true),
                    errorWidget: (_, _, _) => const _Hint(
                      icon: Icons.broken_image_outlined,
                      text: '图片加载失败',
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: '关闭',
                  icon: const Icon(Icons.close, color: Colors.white, size: 26),
                  style: IconButton.styleFrom(
                    splashFactory: NoSplash.splashFactory,
                    highlightColor: Colors.transparent,
                    hoverColor: Colors.transparent,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 黑底上的加载 / 失败提示：加载中是一块斜线纹，失败是图标加一行等宽字
class _Hint extends StatelessWidget {
  const _Hint({this.icon, this.text = '', this.loading = false});

  final IconData? icon;
  final String text;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final label = FyMono(text, size: 12, spacing: 3, color: Colors.white70);
    if (loading) {
      return Padding(
        padding: const EdgeInsets.all(48),
        child: SizedBox(
          width: 180,
          height: 56,
          child: FyHatch(
            color: Colors.white,
            alpha: 0.3,
            child: Center(child: label),
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white70, size: 48),
        const SizedBox(height: 10),
        label,
      ],
    );
  }
}
