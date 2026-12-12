import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../models/sys_config_model.dart';
import '../models/tech_stats_model.dart';

class ConfigService {
  final ApiClient _client = ApiClient();

  // 获取全局系统配置与公告
  Future<List<SysConfigItem>> getConfig() async {
    final res = await _client.get(ApiConstants.getConfig);
    List? list;
    if (res.raw is Map && res.raw['configs'] is List) {
      list = res.raw['configs'] as List;
    } else if (res.raw is List) {
      list = res.raw as List;
    }

    if (list != null) {
      return list
          .map(
            (item) => SysConfigItem.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();
    }
    return [];
  }

  // 获取技术员排行榜。campus 为校区筛选（江安 / 望江 / 华西），
  // monthly 为 true 时只统计当月完成的工单（服务端 range=month，与校区筛选可叠加）
  Future<List<TopTechModel>> getTopTech({
    String? campus,
    bool monthly = false,
  }) async {
    final query = <String, dynamic>{
      // 英雄榜列表展示前 10 名；服务端 limit 默认只有 3。
      'limit': 10,
    };
    if (campus == '江安') {
      query['campus'] = 'j';
    } else if (campus == '望江' || campus == '华西') {
      query['campus'] = 'm';
    }
    if (monthly) {
      query['range'] = 'month';
    }

    final res = await _client.get(
      ApiConstants.getTopTech,
      queryParameters: query,
    );
    List? list;
    if (res.raw is Map && res.raw['top_technicians'] is List) {
      list = res.raw['top_technicians'] as List;
    } else if (res.raw is List) {
      list = res.raw as List;
    }

    if (list != null) {
      return list
          .map((item) => TopTechModel.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    }
    return [];
  }
}
