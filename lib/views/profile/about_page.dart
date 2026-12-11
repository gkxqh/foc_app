import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../fy/fy.dart';
import '../../providers/update_provider.dart';
import '../common/update_dialog.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  // 用 try/catch 而非 catchError：catchError 回调返回 null 会让
  // Future<PackageInfo> 以 null 完成，触发非空类型断言错误
  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _version = info.version);
      }
    } catch (_) {
      // 读取失败保持空串，界面展示兜底文案
    }
  }

  Future<void> _checkUpdate(UpdateProvider update) async {
    final result = await update.checkForUpdate();
    if (!mounted) return;
    switch (result) {
      case UpdateCheckResult.newVersion:
        showUpdateDialog(context, fromAutoCheck: false);
      case UpdateCheckResult.upToDate:
        showFyToast(context, '已是最新版本', tone: FyTone.ok);
      case UpdateCheckResult.failed:
        showFyToast(context, '检查更新失败，请稍后重试', tone: FyTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyPage(
      en: 'ABOUT',
      title: '关于云上飞扬',
      body: FyBody(
        maxWidth: 560,
        children: [
          const SizedBox(height: 16),
          Center(
            child: ClipPath(
              clipper: const ShapeBorderClipper(
                shape: FyCutBorder(
                  topRight: Fy.cutLarge,
                  bottomLeft: Fy.cutLarge,
                ),
              ),
              child: Image.asset(
                'assets/icon/icon.png',
                width: 96,
                height: 96,
                fit: BoxFit.contain,
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Center(child: FyEyebrow('FEIYANG ON CLOUD')),
          const SizedBox(height: 8),
          Text(
            '云上飞扬',
            textAlign: TextAlign.center,
            style: FyType.disp(30, weight: 700, color: c.ink, height: 1.3),
          ),
          const SizedBox(height: 6),
          Center(
            child: FyMono(
              _version.isEmpty ? 'Flutter 跨平台版' : 'VERSION $_version',
              size: 12,
            ),
          ),
          // 应用仅经 GitHub Releases 侧载分发（Android），无商店更新通道，
          // 其他平台没有可安装的产物，不展示检查更新入口
          if (!kIsWeb && Platform.isAndroid) ...[
            const SizedBox(height: 20),
            Center(
              child: Consumer<UpdateProvider>(
                builder: (context, update, _) {
                  final checking = update.status == UpdateStatus.checking;
                  return FyButton(
                    checking ? '正在检查…' : '检查更新',
                    kind: FyButtonKind.ghost,
                    icon: Icons.system_update_alt,
                    busy: checking,
                    onPressed: checking ? null : () => _checkUpdate(update),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 32),
          FyPanel(
            child: Text(
              '“云上飞扬”是四川大学飞扬俱乐部研发部打造的校园统一服务平台：在线报修、线下大修、社团活动与工具资源，一个账号全部打通。其前身为“小川电脑管家”。',
              style: FyType.text(14, color: c.ink2, height: 1.7),
            ),
          ),
          const SizedBox(height: 40),
          const Center(
            child: FyMono('POWERED BY SCU FEIYANG CLUB · FOC', size: 11),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              '四川大学飞扬俱乐部研发部 · 刻御晴空',
              style: FyType.text(12, color: c.dim),
            ),
          ),
        ],
      ),
    );
  }
}
