import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    return Image.memory(
      bytes,
      height: height,
      fit: BoxFit.contain,
      alignment: Alignment.centerLeft,
    );
  }
}
