import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:foc_app/core/network/api_client.dart';
import 'package:foc_app/services/config_service.dart';

/// 记录请求参数的假后端（固定返回空榜）
class _CapturingAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> queries = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    queries.add(options.queryParameters);
    return ResponseBody.fromString(
      jsonEncode({'success': true, 'top_technicians': []}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ApiClient().init();
    await ApiClient().clearToken();
  });

  test('总榜：只带 limit=10，不带校区/月榜参数', () async {
    final adapter = _CapturingAdapter();
    ApiClient().debugUseAdapter(adapter);

    await ConfigService().getTopTech();

    expect(adapter.queries, [
      {'limit': 10},
    ]);
  });

  test('月榜：无论是否选校区，都带 range=month', () async {
    final adapter = _CapturingAdapter();
    ApiClient().debugUseAdapter(adapter);

    await ConfigService().getTopTech(monthly: true);
    await ConfigService().getTopTech(campus: '江安', monthly: true);
    await ConfigService().getTopTech(campus: '望江', monthly: true);

    expect(adapter.queries, hasLength(3));
    expect(adapter.queries.every((q) => q['range'] == 'month'), isTrue);
    expect(adapter.queries[1]['campus'], 'j');
    expect(adapter.queries[2]['campus'], 'm');
  });

  test('校区榜：江安为 j，望江/华西为 m', () async {
    final adapter = _CapturingAdapter();
    ApiClient().debugUseAdapter(adapter);

    await ConfigService().getTopTech(campus: '江安');
    await ConfigService().getTopTech(campus: '望江');
    await ConfigService().getTopTech(campus: '华西');

    expect(adapter.queries.map((q) => q['campus']), ['j', 'm', 'm']);
    expect(adapter.queries.every((q) => !q.containsKey('range')), isTrue);
  });
}
