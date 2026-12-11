import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../fy/fy.dart';
import '../../models/overhaul/overhaul_order.dart';
import '../../services/overhaul_api_service.dart';
import './widgets/overhaul_status_pill.dart';

/// 机主查询：手机号查本人大修订单（免登录，含备用联系人号匹配提示）。
class OwnerQueryPage extends StatefulWidget {
  const OwnerQueryPage({super.key});

  @override
  State<OwnerQueryPage> createState() => _OwnerQueryPageState();
}

class _OwnerQueryPageState extends State<OwnerQueryPage> {
  final _phoneController = TextEditingController();
  bool _searching = false;
  bool _searched = false;
  String? _phoneError;
  String _phoneMask = '';
  List<OverhaulOrder> _orders = [];

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_searching) return;
    // 与原表单校验一致：手机号必填
    final phone = _phoneController.text.trim();
    if (phone.isEmpty) {
      setState(() => _phoneError = '请输入手机号');
      return;
    }
    setState(() => _phoneError = null);
    setState(() => _searching = true);
    try {
      final res = await OverhaulApiService().customerLookup(
        _phoneController.text.trim(),
      );
      if (!mounted) return;
      if (res.success) {
        setState(() {
          _searched = true;
          _phoneMask =
              (res.data?['phone_mask'] ?? '').toString();
          _orders = (res.data?['orders'] as List?)
                  ?.whereType<Map>()
                  .map((e) => OverhaulOrder.fromJson(e.cast<String, dynamic>()))
                  .toList() ??
              const [];
        });
      } else {
        setState(() {
          _searched = true;
          _orders = const [];
          _phoneMask = '';
        });
        // 网络层异常（断网/跨域）时 dio 的 message 是英文技术栈信息，
        // 对机主展示统一收敛为友好提示
        final isNetworkError =
            res.statusCode == 0 || (res.message?.contains('XMLHttpRequest') ?? false);
        showFyToast(
          context,
          isNetworkError ? '网络异常，请稍后重试' : (res.message ?? '查询失败，请稍后重试'),
          tone: FyTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FyPage(
      en: 'OWNER QUERY',
      title: '机主查询',
      body: FyBody(
        maxWidth: 720,
        children: [
          FySection(
            en: 'LOOKUP',
            cn: '手机号查询订单',
            first: true,
            children: [
              FyField(
                controller: _phoneController,
                label: '手机号',
                hint: '报修时登记的手机号',
                error: _phoneError,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(11),
                ],
                onChanged: (_) {
                  if (_phoneError != null) {
                    setState(() => _phoneError = null);
                  }
                },
              ),
              const SizedBox(height: 14),
              FyButton(
                '查询订单',
                large: true,
                expand: true,
                busy: _searching,
                onPressed: _searching ? null : _submit,
              ),
            ],
          ),
          if (_searched && _orders.isNotEmpty)
            FySection(
              en: 'RESULTS',
              cn: '$_phoneMask 的订单',
              children: [
                for (var i = 0; i < _orders.length; i++)
                  Padding(
                    padding: EdgeInsets.only(bottom: i == _orders.length - 1 ? 0 : 12),
                    child: _QueryOrderCard(order: _orders[i]),
                  ),
              ],
            )
          else if (_searched && _orders.isEmpty)
            const FyEmpty(
              '未查询到订单',
              subtitle: '请确认报修时登记的手机号',
            ),
        ],
      ),
    );
  }
}

/// 查询结果卡：单号 + 状态 + 键值详情（免登录展示，不可点）。
class _QueryOrderCard extends StatelessWidget {
  const _QueryOrderCard({required this.order});

  final OverhaulOrder order;

  @override
  Widget build(BuildContext context) {
    final activity = [
      order.activityName.isEmpty ? '大修活动' : order.activityName,
      order.activityDate,
      order.activityLocation,
    ].where((s) => s.isNotEmpty).join(' / ');
    return FyPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              OverhaulStatusPill(status: order.status),
              const Spacer(),
              // 单号是结构数据：等宽
              FyMono('NO.${order.orderNo}', size: 12),
            ],
          ),
          const SizedBox(height: 8),
          FyKV('活动', activity),
          FyKV('设备', order.deviceLine),
          if (order.problemDescription.isNotEmpty)
            FyKV('故障描述', order.problemDescription),
          FyKV(
            '技术员',
            order.technicianName.isEmpty ? '未分配' : order.technicianName,
          ),
          FyKV(
            '更新时间',
            null,
            last: true,
            child: FyMono(
              order.updatedAt.isEmpty ? order.createdAt : order.updatedAt,
              size: 12,
            ),
          ),
          // 备用联系人号命中提示（对齐网页端 matched_by_backup）
          if (order.matchedByBackup == 1 && order.backupPhoneMask.isNotEmpty) ...[
            const SizedBox(height: 8),
            FyNotice('备用联系人号匹配：${order.backupPhoneMask}', tone: FyTone.warn),
          ],
        ],
      ),
    );
  }
}
