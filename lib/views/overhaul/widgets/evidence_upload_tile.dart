import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../services/overhaul_api_service.dart';

/// 留证上传区块：多图（可选视频）选择 + 逐份直传大修后端 + 结果汇总。
/// 限额与网页端一致：普通节点 ≤4 图；完成留证 ≤5 图 +1 视频(≤300MB)。
class EvidenceUploadTile extends StatefulWidget {
  const EvidenceUploadTile({
    super.key,
    required this.orderId,
    required this.node,
    this.maxImages = 4,
    this.maxVideos = 0,
    this.noteBuilder,
    this.onUploaded,
    this.compact = false,
    this.buttonLabel,
  });

  final int orderId;
  final String node;
  final int maxImages;
  final int maxVideos;
  final String Function()? noteBuilder;
  final VoidCallback? onUploaded;
  final bool compact;
  final String? buttonLabel;

  @override
  State<EvidenceUploadTile> createState() => EvidenceUploadTileState();
}

class EvidenceUploadTileState extends State<EvidenceUploadTile> {
  final ImagePicker _picker = ImagePicker();
  bool _busy = false;
  String _result = '';

  bool get busy => _busy;

  Future<void> _pickAndUpload(
    ImageSource source, {
    bool video = false,
  }) async {
    if (_busy) return;
    try {
      if (video) {
        final file = await _picker.pickVideo(
          source: source,
          maxDuration: const Duration(minutes: 5),
        );
        if (file == null) return;
        await _uploadAll([file]);
        return;
      }
      // pickMultiImage 仅支持相册；相机走 pickImage 单张（现场拍留证为主入口）
      final files = source == ImageSource.camera
          ? await _pickCameraImages()
          : await _picker.pickMultiImage();
      if (files.isEmpty) return;
      if (files.length > widget.maxImages) {
        _setResult(
          '图片最多 ${widget.maxImages} 张，已选择 ${files.length} 张，请重新选择',
        );
        return;
      }
      await _uploadAll(files);
    } catch (e) {
      _setResult('选取失败：$e');
    }
  }

  /// 相机连拍：逐张拍照直到用户取消，收集为一批上传
  Future<List<XFile>> _pickCameraImages() async {
    final shots = <XFile>[];
    while (shots.length < widget.maxImages) {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 3000,
        imageQuality: 90,
      );
      if (file == null) break;
      shots.add(file);
      if (!mounted) break;
      final more = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('继续拍摄？'),
          content: Text(
            '已拍摄 ${shots.length}/${widget.maxImages} 张。\n\n「继续」再拍一张，「完成」开始上传。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('完成'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('继续拍摄'),
            ),
          ],
        ),
      );
      if (more != true) break;
    }
    return shots;
  }

  Future<void> _uploadAll(List<XFile> files) async {
    setState(() {
      _busy = true;
      _result = '';
    });
    final api = OverhaulApiService();
    final note = widget.noteBuilder?.call() ?? '';
    final failures = <String>[];
    var okCount = 0;
    try {
      for (final file in files) {
        final res = await api.uploadEvidenceFile(
          widget.orderId,
          widget.node,
          file,
          note: note,
        );
        if (res.success) {
          okCount++;
        } else {
          failures.add('${file.name} ${res.message ?? '上传失败'}');
        }
      }
      _setResult(
        failures.isEmpty
            ? '已上传 $okCount 份${OverhaulConstants.evidenceNodeLabel(widget.node)}'
            : '部分失败：${failures.join('；')}',
        isError: failures.isNotEmpty,
      );
      if (failures.isEmpty) widget.onUploaded?.call();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _setResult(String text, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _result = text;
      _lastResultError = isError;
    });
  }

  bool _lastResultError = false;

  @override
  Widget build(BuildContext context) {
    final allowCamera = widget.maxVideos > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _pickAndUpload(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: Text(widget.buttonLabel ?? '拍照上传'),
            ),
            if (!widget.compact)
              OutlinedButton.icon(
                onPressed:
                    _busy ? null : () => _pickAndUpload(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text('相册选择'),
              ),
            if (allowCamera)
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _pickAndUpload(ImageSource.camera, video: true),
                icon: const Icon(Icons.videocam_outlined, size: 18),
                label: const Text('录制视频'),
              ),
          ],
        ),
        if (allowCamera)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              '图片 ≤ ${widget.maxImages} 张 + 视频 ≤ ${widget.maxVideos} 份（≤300MB）',
              style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.sm),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: AppSpacing.sm),
                Text('上传中...', style: AppText.caption),
              ],
            ),
          ),
        if (_result.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              _result,
              style: AppText.caption.copyWith(
                color: _lastResultError
                    ? AppTheme.errorRed
                    : AppTheme.accentColor,
              ),
            ),
          ),
      ],
    );
  }
}
