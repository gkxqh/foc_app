import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import 'signature_edit_page.dart';

/// 签字入口（银行 App 式交互）：点击进入全屏签字页书写，
/// 确认后回填 PNG dataURL；已签时展示签字预览，可清除或重签。
/// 替代旧内嵌签字板：内嵌画板在滚动容器里竖向笔迹易被滚动手势抢占，
/// 且每笔 setState 重建整页导致卡顿。
class SignatureField extends StatelessWidget {
  const SignatureField({
    super.key,
    required this.label,
    this.dataUrl,
    this.onChanged,
  });

  final String label;

  /// 当前签字 PNG dataURL（受控：由调用方持有并回传展示）
  final String? dataUrl;
  final void Function(String? dataUrl)? onChanged;

  Future<void> _sign(BuildContext context) async {
    final result = await SignatureEditPage.push(context, label: label);
    // 取消/返回：保留原签字不动
    if (result == null || result.isEmpty) return;
    onChanged?.call(result);
  }

  @override
  Widget build(BuildContext context) {
    final outline = Theme.of(context).colorScheme.outlineVariant;
    final subColor = Theme.of(context).colorScheme.onSurfaceVariant;
    final signed = dataUrl != null && dataUrl!.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: outline),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: AppText.titleSm)),
              if (signed)
                TextButton(
                  onPressed: () => onChanged?.call(null),
                  child: const Text('清除'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.thumb),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.thumb),
              onTap: () => _sign(context),
              child: Container(
                height: signed ? 96 : 88,
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                alignment: Alignment.center,
                child: signed
                    ? Row(
                        children: [
                          Expanded(
                            child: SignaturePreview(
                              dataUrl: dataUrl!,
                              height: 72,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Icon(Icons.edit_rounded, size: 18, color: subColor),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            '重新签名',
                            style: AppText.captionSm.copyWith(color: subColor),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.edit_rounded, size: 18, color: subColor),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            '点击签名',
                            style: AppText.body.copyWith(color: subColor),
                          ),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            signed ? '点击预览区域可重新签名' : '点击后进入全屏签字页，写完点「确认签名」',
            style: AppText.captionSm.copyWith(color: subColor),
          ),
        ],
      ),
    );
  }
}

/// 签字图预览（详情页查看历史签字）
class SignaturePreview extends StatelessWidget {
  const SignaturePreview({super.key, required this.dataUrl, this.height = 72});

  final String dataUrl;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (!dataUrl.startsWith('data:image')) return const SizedBox.shrink();
    final base64Part = dataUrl.split(',').last;
    Uint8List? bytes;
    try {
      bytes = base64Decode(base64Part);
    } catch (_) {
      return const SizedBox.shrink();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.thumb),
      child: Image.memory(
        bytes,
        height: height,
        fit: BoxFit.contain,
        alignment: Alignment.centerLeft,
      ),
    );
  }
}
