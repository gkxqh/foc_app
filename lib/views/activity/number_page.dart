import 'package:flutter/material.dart';

import '../../fy/fy.dart';
import '../common/count_up_text.dart';

/// 我的抽奖号码：中奖是黄色警示纹卡，未中奖是普通面板；号码滚动落定。
/// 不依赖任何 Provider，可以裸 MaterialApp 直接构造（适配测试与预览）。
class NumberPage extends StatelessWidget {
  const NumberPage({super.key, required this.luckyNum, required this.isWinner});

  final String luckyNum;
  final bool isWinner;

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final flag = isWinner ? c.mark : c.accentInk;
    return FyPage(
      en: 'LUCKY',
      title: '我的抽奖号码',
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 号码卡：中奖黄框 + 警示纹带，未中奖普通面板
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: c.panel,
                  border: Border.all(color: flag, width: isWinner ? 2 : 1),
                ),
                child: Column(
                  children: [
                    SizedBox(
                      height: 16,
                      child: FyHatch(color: flag, alpha: isWinner ? 0.6 : 0.25),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 26),
                      child: Column(
                        children: [
                          Icon(
                            isWinner
                                ? Icons.emoji_events_outlined
                                : Icons.confirmation_number_outlined,
                            size: 34,
                            color: flag,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            isWinner ? '恭喜中奖！' : '您的活动专属幸运号码',
                            style: FyType.disp(18, weight: 700, color: c.ink),
                          ),
                          const SizedBox(height: 16),
                          CountUpText(
                            luckyNum,
                            style: FyType.stat(flag, size: 58),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            isWinner
                                ? '请凭此号码前往飞扬俱乐部摊位或活动负责人处领奖！'
                                : '活动现场将根据该号码进行互动与抽奖，请妥善保存！',
                            textAlign: TextAlign.center,
                            style: FyType.text(13, color: c.ink2, height: 1.6),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FyButton(
                '返回活动列表',
                kind: FyButtonKind.ghost,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
