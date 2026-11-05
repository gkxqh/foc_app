import 'package:flutter_test/flutter_test.dart';
import 'package:foc_app/models/toolbox_item_model.dart';
import 'package:foc_app/services/network_diag_service.dart';
import 'package:foc_app/services/toolbox_service.dart';

void main() {
  group('ToolboxService Tests', () {
    final service = ToolboxService();

    test('能够获取全量软件与工具列表且不为空', () {
      final items = service.getAllItems();
      expect(items, isNotEmpty);
      expect(items.any((i) => i.id == 'wepe'), isTrue);
      expect(items.any((i) => i.id == 'ventoy'), isTrue);
      expect(items.any((i) => i.id == 'tbtool'), isTrue);
    });

    test('能够按分类准确过滤工具', () {
      final sysItems = service.getItemsByCategory(ToolCategory.systemAndPe);
      expect(sysItems, isNotEmpty);
      expect(sysItems.every((i) => i.category == ToolCategory.systemAndPe), isTrue);

      final runtimes = service.getItemsByCategory(ToolCategory.runtimes);
      expect(runtimes, isNotEmpty);
      expect(runtimes.every((i) => i.category == ToolCategory.runtimes), isTrue);
    });

    test('能够按关键词模糊搜索软件', () {
      final results = service.searchItems('7-zip');
      expect(results, isNotEmpty);
      expect(results.first.name.contains('7-Zip'), isTrue);

      final tagResults = service.searchItems('装机必备');
      expect(tagResults, isNotEmpty);
    });

    test('能够获取排障命令并支持搜索', () {
      final commands = service.getAllCommands();
      expect(commands, isNotEmpty);
      expect(commands.any((c) => c.command.contains('sfc')), isTrue);
      expect(commands.any((c) => c.id == 'battery_report'), isTrue);

      final searchWinsock = service.searchCommands('winsock');
      expect(searchWinsock, isNotEmpty);
      expect(searchWinsock.first.id, 'winsock_reset');
    });
  });

  group('NetworkDiagService Tests', () {
    final service = NetworkDiagService();

    test('包含预设的 192.168.2.135 校内门户、DNS与国际网络探测目标', () {
      expect(NetworkDiagService.defaultTargets, isNotEmpty);
      expect(
        NetworkDiagService.defaultDomesticTargets.any(
          (t) => t.host == '192.168.2.135' && t.type == ProbeTargetType.campus,
        ),
        isTrue,
      );
      expect(
        NetworkDiagService.defaultInternationalTargets.any(
          (t) => t.host == 'www.google.com' && t.type == ProbeTargetType.international,
        ),
        isTrue,
      );
      expect(
        NetworkDiagService.defaultInternationalTargets.any(
          (t) => t.host == 'api.openai.com' && t.type == ProbeTargetType.international,
        ),
        isTrue,
      );
    });

    test('网络综合健康评估算法逻辑验证：国际网络不影响整体状态判断', () {
      // 1. 全部为空/未测
      final emptySummary = service.evaluate([]);
      expect(emptySummary.status, HealthStatus.unknown);

      // 2. 国内正常但国际全失败 -> 状态依然是 excellent (不影响状态判定)
      final domesticOkInternationalFail = [
        const NetworkProbeResult(
          target: NetworkProbeTarget(
            name: '百度',
            host: 'www.baidu.com',
            type: ProbeTargetType.internet,
          ),
          isSuccess: true,
          latencyMs: 30,
        ),
        const NetworkProbeResult(
          target: NetworkProbeTarget(
            name: 'Google',
            host: 'www.google.com',
            type: ProbeTargetType.international,
          ),
          isSuccess: false,
          latencyMs: -1,
        ),
        const NetworkProbeResult(
          target: NetworkProbeTarget(
            name: 'OpenAI',
            host: 'api.openai.com',
            type: ProbeTargetType.international,
          ),
          isSuccess: false,
          latencyMs: -1,
        ),
      ];
      final summary = service.evaluate(domesticOkInternationalFail);
      expect(summary.status, HealthStatus.excellent);

      // 3. 校内 192.168.2.135 通但国内公网不通 -> 提示校园网认证
      final needAuthResults = [
        const NetworkProbeResult(
          target: NetworkProbeTarget(
            name: '校内认证门户',
            host: '192.168.2.135',
            type: ProbeTargetType.campus,
          ),
          isSuccess: true,
          latencyMs: 8,
        ),
        const NetworkProbeResult(
          target: NetworkProbeTarget(
            name: '外网',
            host: 'www.baidu.com',
            type: ProbeTargetType.internet,
          ),
          isSuccess: false,
          latencyMs: -1,
        ),
      ];
      final authSummary = service.evaluate(needAuthResults);
      expect(authSummary.status, HealthStatus.needAuth);
    });
  });
}
