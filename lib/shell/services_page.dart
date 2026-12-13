import 'package:flutter/material.dart';

import '../fy/fy.dart';
import '../mascot/mascot.dart';
import 'service_registry.dart';

/// 服务：全部服务的入口，编号排列，形式对齐 account 账号中心的「我的服务」。
class ServicesPage extends StatelessWidget {
  const ServicesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final services = visibleFyServices();
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          const FyTopBar(en: 'SERVICES', title: '服务'),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    Fy.pagePad,
                    Fy.pagePad,
                    Fy.pagePad,
                    32 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    FyPanel(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < services.length; i++)
                            FyCome(
                              index: i,
                              child: _ServiceRow(
                                no: i + 1,
                                service: services[i],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Center(
                      child: MascotInteractive(
                        MascotPose.smile,
                        slot: MascotSlot.services,
                        height: 132,
                        semanticLabel: '服务页的飞扬娘，点击互动',
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Center(child: FyMono('// SCU FEIYANG CLUB · FOC')),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 服务行：编号在左；英文小标在上、中文名居中、说明在下，与账号中心左栏同构。
class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.no, required this.service});

  final int no;
  final FyService service;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final released = service.released;
    return FyPressRow(
      onTap: released ? () => pushFyPage(context, service.open(context)) : null,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              no.toString().padLeft(2, '0'),
              // 编号是结构标注：黄（未发布的仍是灰）
              style: FyType.mono(
                13,
                weight: 600,
                color: released ? c.mark : c.dim,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FyEyebrow(service.en, color: released ? null : c.dim),
                const SizedBox(height: 2),
                Text(
                  service.zh,
                  style: FyType.disp(
                    17,
                    weight: 700,
                    color: released ? c.ink : c.dim,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  service.subtitle,
                  style: FyType.text(12, color: c.dim, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (released)
            Icon(Icons.arrow_forward_ios, size: 13, color: c.dim)
          else
            const FyTag('筹备中'),
        ],
      ),
    );
  }
}
