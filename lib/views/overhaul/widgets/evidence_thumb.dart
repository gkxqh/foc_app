import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../services/overhaul_api_service.dart';

/// 鉴权留证缩略图：经会话 Cookie 拉取 evidence.view 字节后内存渲染。
/// 加载失败/视频文件显示占位标签，不打断详情浏览。
class OverhaulEvidenceThumb extends StatefulWidget {
  const OverhaulEvidenceThumb({
    super.key,
    required this.evidenceId,
    required this.label,
    this.isVideo = false,
    this.size = 120,
  });

  final int evidenceId;
  final String label;
  final bool isVideo;
  final double size;

  @override
  State<OverhaulEvidenceThumb> createState() => _OverhaulEvidenceThumbState();
}

class _OverhaulEvidenceThumbState extends State<OverhaulEvidenceThumb> {
  Uint8List? _bytes;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.isVideo) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final res = await OverhaulApiService().fetchEvidenceBytes(widget.evidenceId);
    if (!mounted) return;
    setState(() {
      _bytes =
          res.success && res.data != null ? Uint8List.fromList(res.data!) : null;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (_loading) {
      child = Container(
        width: widget.size,
        height: widget.size,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    } else if (_bytes != null) {
      child = Image.memory(
        _bytes!,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    } else {
      child = Container(
        width: widget.size,
        height: widget.size,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              widget.isVideo
                  ? Icons.videocam_rounded
                  : Icons.image_not_supported_outlined,
              size: 24,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              widget.isVideo ? '视频' : '加载失败',
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.thumb),
      child: child,
    );
  }
}
