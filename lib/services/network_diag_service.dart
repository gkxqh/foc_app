import 'dart:async';

import '../models/toolbox_item_model.dart';
import 'network_probe_engine.dart';

class NetworkDiagService {
  final NetworkProbeEngine _engine = NetworkProbeEngine();

  /// 国内与校内网络检查目标
  static const List<NetworkProbeTarget> defaultDomesticTargets = [
    // 校内门户 / 认证网关
    NetworkProbeTarget(
      name: '校内认证门户',
      host: '192.168.2.135',
      port: 80,
      type: ProbeTargetType.campus,
    ),
    // 顶级公共 DNS
    NetworkProbeTarget(
      name: '阿里公共 DNS',
      host: '223.5.5.5',
      port: 53,
      type: ProbeTargetType.dns,
    ),
    NetworkProbeTarget(
      name: '腾讯 DNSPod',
      host: '119.29.29.29',
      port: 53,
      type: ProbeTargetType.dns,
    ),
    // 常用互联网主干
    NetworkProbeTarget(
      name: '百度主干网络',
      host: 'www.baidu.com',
      port: 443,
      type: ProbeTargetType.internet,
    ),
    NetworkProbeTarget(
      name: '哔哩哔哩 (CDN)',
      host: 'www.bilibili.com',
      port: 443,
      type: ProbeTargetType.internet,
    ),
    NetworkProbeTarget(
      name: '微软官方服务',
      host: 'www.microsoft.com',
      port: 443,
      type: ProbeTargetType.internet,
    ),
    // 高校开源镜像站
    NetworkProbeTarget(
      name: '清华 TUNA 镜像源',
      host: 'mirrors.tuna.tsinghua.edu.cn',
      port: 443,
      type: ProbeTargetType.mirror,
    ),
  ];

  /// 国际网络检查目标 (Google, OpenAI, GitHub, Cloudflare等)
  static const List<NetworkProbeTarget> defaultInternationalTargets = [
    NetworkProbeTarget(
      name: 'Google 国际服务',
      host: 'www.google.com',
      port: 443,
      type: ProbeTargetType.international,
    ),
    NetworkProbeTarget(
      name: 'OpenAI 官方 API',
      host: 'api.openai.com',
      port: 443,
      type: ProbeTargetType.international,
    ),
    NetworkProbeTarget(
      name: 'GitHub 开发者平台',
      host: 'github.com',
      port: 443,
      type: ProbeTargetType.international,
    ),
    NetworkProbeTarget(
      name: 'Cloudflare DNS',
      host: '1.1.1.1',
      port: 443,
      type: ProbeTargetType.international,
    ),
  ];

  /// 所有默认探测目标合集
  static const List<NetworkProbeTarget> defaultTargets = [
    ...defaultDomesticTargets,
    ...defaultInternationalTargets,
  ];

  /// 单点探测
  Future<NetworkProbeResult> probe(
    NetworkProbeTarget target, {
    Duration timeout = const Duration(seconds: 4),
  }) async {
    return _engine.probe(target, timeout: timeout);
  }

  /// 批量流式探测：边探测边回调，UI 能够平滑展示进度
  Stream<NetworkProbeResult> probeAllStream({
    List<NetworkProbeTarget>? targets,
  }) async* {
    final list = targets ?? defaultTargets;
    for (final t in list) {
      final res = await probe(t);
      yield res;
    }
  }

  /// 一次性批量探测
  Future<List<NetworkProbeResult>> probeAll({
    List<NetworkProbeTarget>? targets,
  }) async {
    final list = targets ?? defaultTargets;
    final results = <NetworkProbeResult>[];
    for (final t in list) {
      results.add(await probe(t));
    }
    return results;
  }

  /// 综合评级：【注意】国际网络检查不通过不影响网络状态判断！
  NetworkHealthSummary evaluate(List<NetworkProbeResult> results) {
    // 过滤掉国际网络节点，仅以国内与校内网络为准进行状态判定
    final domesticResults = results
        .where((r) => r.target.type != ProbeTargetType.international)
        .toList();

    if (domesticResults.isEmpty) {
      return const NetworkHealthSummary(
        status: HealthStatus.unknown,
        title: '未检查',
        description: '点击下方按钮开始检测网络状态',
      );
    }

    final successList = domesticResults.where((r) => r.isSuccess).toList();
    if (successList.isEmpty) {
      return const NetworkHealthSummary(
        status: HealthStatus.offline,
        title: '完全无网络连接',
        description: '无法连接任何互联网服务，请检查 Wi-Fi 或蜂窝移动数据。',
      );
    }

    final campusProbe = domesticResults.firstWhere(
      (r) => r.target.type == ProbeTargetType.campus,
      orElse: () => domesticResults.first,
    );

    final internetSuccess = domesticResults.any(
      (r) => r.target.type == ProbeTargetType.internet && r.isSuccess,
    );

    if (campusProbe.isSuccess && !internetSuccess) {
      return const NetworkHealthSummary(
        status: HealthStatus.needAuth,
        title: '疑似需要校园网网页认证',
        description: '校内门户 (192.168.2.135) 连通正常，但外部互联网无法访问，请打开浏览器登录校园网。',
      );
    }

    final avgLatency =
        successList.map((e) => e.latencyMs).reduce((a, b) => a + b) ~/
        successList.length;

    if (avgLatency <= 90) {
      return NetworkHealthSummary(
        status: HealthStatus.excellent,
        title: '网络状态极佳',
        description: '互联网连接正常，DNS 与网站访问飞快。',
        avgLatencyMs: avgLatency,
      );
    } else if (avgLatency <= 200) {
      return NetworkHealthSummary(
        status: HealthStatus.good,
        title: '网络状态良好',
        description: '互联网连接正常，日常上网、观影及工单操作流畅。',
        avgLatencyMs: avgLatency,
      );
    } else {
      return NetworkHealthSummary(
        status: HealthStatus.highLatency,
        title: '网络延迟较高',
        description: '网络存在一定程度的拥堵或 Wi-Fi 信号衰减。',
        avgLatencyMs: avgLatency,
      );
    }
  }
}

enum HealthStatus { unknown, excellent, good, highLatency, needAuth, offline }

class NetworkHealthSummary {
  final HealthStatus status;
  final String title;
  final String description;
  final int? avgLatencyMs;

  const NetworkHealthSummary({
    required this.status,
    required this.title,
    required this.description,
    this.avgLatencyMs,
  });
}
