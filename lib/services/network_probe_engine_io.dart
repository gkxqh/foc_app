import 'dart:async';
import 'dart:io';

import '../models/toolbox_item_model.dart';

class NetworkProbeEngine {
  Future<NetworkProbeResult> probe(
    NetworkProbeTarget target, {
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final sw = Stopwatch()..start();
    String? resolvedIp;

    try {
      final isIp = InternetAddress.tryParse(target.host) != null;
      if (!isIp) {
        final addresses = await InternetAddress.lookup(target.host).timeout(timeout);
        if (addresses.isNotEmpty) {
          resolvedIp = addresses.first.address;
        }
      } else {
        resolvedIp = target.host;
      }

      final socket = await Socket.connect(
        target.host,
        target.port,
        timeout: timeout,
      );
      sw.stop();
      await socket.close();

      return NetworkProbeResult(
        target: target,
        isSuccess: true,
        latencyMs: sw.elapsedMilliseconds,
        ip: resolvedIp,
      );
    } catch (e) {
      sw.stop();
      return NetworkProbeResult(
        target: target,
        isSuccess: false,
        latencyMs: -1,
        ip: resolvedIp,
        errorMsg: _friendlyError(e.toString()),
      );
    }
  }

  String _friendlyError(String raw) {
    if (raw.contains('timed out') || raw.contains('TimeoutException')) {
      return '连接超时';
    }
    if (raw.contains('No address associated with hostname') ||
        raw.contains('Failed host lookup')) {
      return 'DNS解析失败';
    }
    if (raw.contains('Connection refused')) {
      return '端口拒绝连接';
    }
    return '无法连通';
  }
}

