import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/overhaul_constants.dart';
import '../../../fy/fy.dart';
import '../../../services/overhaul_api_service.dart';

/// 留证上传区块：多图（可选视频）选择 + 逐份直传大修后端 + 结果汇总。
/// 限额与网页端一致：普通节点 ≤4 图；完成留证 ≤5 图 +1 视频(≤300MB)。
/// fy 风格：切角 ghost 按钮 + 斜线纹忙态 + FyNotice 结果反馈。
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
  bool _lastResultError = false;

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
          isError: true,
        );
        return;
      }
      await _uploadAll(files);
    } catch (e) {
      _setResult('选取失败：$e', isError: true);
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
      final more = await showFyConfirm(
        context,
        en: 'KEEP SHOOTING',
        title: '继续拍摄？',
        body: '已拍摄 ${shots.length}/${widget.maxImages} 张。\n\n「继续」再拍一张，「完成」开始上传。',
        confirmText: '继续拍摄',
        cancelText: '完成',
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

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final allowCamera = widget.maxVideos > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FyButton(
              widget.buttonLabel ?? '拍照上传',
              icon: Icons.photo_camera_outlined,
              kind: FyButtonKind.ghost,
              onPressed: _busy ? null : () => _pickAndUpload(ImageSource.camera),
            ),
            if (!widget.compact)
              FyButton(
                '相册选择',
                icon: Icons.photo_library_outlined,
                kind: FyButtonKind.ghost,
                onPressed: _busy
                    ? null
                    : () => _pickAndUpload(ImageSource.gallery),
              ),
            if (allowCamera)
              FyButton(
                '录制视频',
                icon: Icons.videocam_outlined,
                kind: FyButtonKind.ghost,
                onPressed: _busy
                    ? null
                    : () => _pickAndUpload(ImageSource.camera, video: true),
              ),
          ],
        ),
        if (allowCamera)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: FyMono(
              '图片 ≤ ${widget.maxImages} 张 + 视频 ≤ ${widget.maxVideos} 份（≤300MB）',
              size: 10,
              color: c.dim,
            ),
          ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: SizedBox(height: 18, child: FySkeleton()),
          ),
        if (_result.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: FyMono(
              _result,
              size: 11,
              color: _lastResultError ? c.danger : c.ok,
            ),
          ),
      ],
    );
  }
}
