import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/overhaul/overhaul_order.dart';
import '../../../services/overhaul_api_service.dart';
import '../common/app_snackbar.dart';
import '../common/empty_state.dart';
import '../common/staggered_in.dart';
import './widgets/overhaul_status_pill.dart';

/// 机主查询：手机号查本人大修订单（免登录，含备用联系人号匹配提示）。
class OwnerQueryPage extends StatefulWidget {
  const OwnerQueryPage({super.key});

  @override
  State<OwnerQueryPage> createState() => _OwnerQueryPageState();
}

class _OwnerQueryPageState extends State<OwnerQueryPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  bool _searching = false;
  bool _searched = false;
  String _phoneMask = '';
  List<OverhaulOrder> _orders = [];

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_searching || !_formKey.currentState!.validate()) return;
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
        showAppSnackBar(
          context,
          isNetworkError ? '网络异常，请稍后重试' : (res.message ?? '查询失败，请稍后重试'),
          type: SnackBarType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('机主查询')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _phoneController,
                      decoration: const InputDecoration(
                        labelText: '手机号',
                        prefixIcon: Icon(Icons.phone_iphone_rounded),
                      ),
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(11),
                      ],
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? '请输入手机号' : null,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ElevatedButton(
                      onPressed: _searching ? null : _submit,
                      child: Text(_searching ? '查询中...' : '查询订单'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_searched && _orders.isNotEmpty) ...[
            Text(
              '$_phoneMask 的订单',
              style: AppText.title,
            ),
            const SizedBox(height: AppSpacing.sm),
            ..._orders.asMap().entries.map(
                  (entry) => StaggeredIn(
                    index: entry.key,
                    child: _QueryOrderCard(order: entry.value),
                  ),
                ),
          ] else if (_searched && _orders.isEmpty)
            const EmptyState(
              icon: Icons.search_off_rounded,
              title: '未查询到订单',
              subtitle: '请确认报修时登记的手机号',
            ),
        ],
      ),
    );
  }
}

class _QueryOrderCard extends StatelessWidget {
  const _QueryOrderCard({required this.order});

  final OverhaulOrder order;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(order.orderNo, style: AppText.title),
                  const SizedBox(width: AppSpacing.sm),
                  OverhaulStatusPill(status: order.status, small: true),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                [
                  order.activityName.isEmpty ? '大修活动' : order.activityName,
                  order.activityDate,
                  order.activityLocation,
                ].where((s) => s.isNotEmpty).join(' · '),
                style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              SizedBox(height: AppSpacing.xs),
              Text(order.deviceLine, style: AppText.body),
              if (order.problemDescription.isNotEmpty)
                Text(
                  order.problemDescription,
                  style: AppText.caption.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              Text(
                '技术员：${order.technicianName.isEmpty ? '未分配' : order.technicianName}',
                style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              // 备用联系人号命中提示（对齐网页端 matched_by_backup）
              if (order.matchedByBackup == 1 && order.backupPhoneMask.isNotEmpty)
                Text(
                  '备用联系人号匹配：${order.backupPhoneMask}',
                  style: AppText.captionSm.copyWith(
                    color: AppTheme.warningOrange,
                  ),
                ),
              Text(
                '更新时间：${order.updatedAt.isEmpty ? order.createdAt : order.updatedAt}',
                style: AppText.captionSm.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.75)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
