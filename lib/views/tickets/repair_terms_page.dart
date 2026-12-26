import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:provider/provider.dart';

import '../../core/constants/service_texts.dart';
import '../../fy/fy.dart';
import '../../providers/config_provider.dart';
import 'announcement_page.dart';
import 'submit_ticket_page.dart';

/// 报修须知：条款正文滚到底之后才允许勾选同意，随后进入报修表单。
/// 通过 [openFlow] 打开时，同意后返回 `true` 并由调用方推入表单页，
/// 保证调用方 `await` 在表单关闭后才结束刷新；直接打开时保留 `pushReplacement` 行为。
class RepairTermsPage extends StatefulWidget {
  const RepairTermsPage({super.key, this.returnAgreed = false});

  final bool returnAgreed;

  static Future<void> openFlow(BuildContext context) async {
    final agreed = await pushFyPage<bool>(
      context,
      const RepairTermsPage(returnAgreed: true),
    );
    if (agreed != true || !context.mounted) return;
    await pushFyPage<void>(context, const SubmitTicketPage());
  }

  @override
  State<RepairTermsPage> createState() => _RepairTermsPageState();
}

class _RepairTermsPageState extends State<RepairTermsPage> {
  final ScrollController _scrollController = ScrollController();
  bool _hasScrolledToBottom = false;
  bool _agreed = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_checkScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkScroll());
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_checkScroll)
      ..dispose();
    super.dispose();
  }

  void _checkScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    // 如果内容未超出视口高度，或已滑动到底部附近（20px 容差）
    if (pos.maxScrollExtent <= 20 || pos.pixels >= pos.maxScrollExtent - 20) {
      if (!_hasScrolledToBottom) {
        setState(() => _hasScrolledToBottom = true);
      }
    }
  }

  void _onAgreedChanged(bool value) {
    // 没滚到底就想勾选：调侃提示并保持未勾选；取消勾选不拦
    if (value && !_hasScrolledToBottom) {
      showFyToast(context, '看都没看完点什么点(#`Д´)ﾉ', tone: FyTone.warn);
      return;
    }
    setState(() => _agreed = value);
  }

  void _proceedToSubmit() {
    if (!_agreed) return;
    if (widget.returnAgreed) {
      Navigator.of(context).pop(true);
      return;
    }
    Navigator.of(context).pushReplacement(
      FyPageRoute(builder: (_) => const SubmitTicketPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final config = context.watch<ConfigProvider>();
    final tips = config.globalTips.isNotEmpty
        ? config.globalTips
        : ServiceTexts.fallbackRepairTerms;

    return FyPage(
      en: 'TERMS',
      title: '报修须知与服务条款',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FyNotice('报修前请务必仔细阅读以下服务须知与免责条款'),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  child: MarkdownBody(
                    data: tips,
                    selectable: true,
                    styleSheet: fyMarkdownStyle(context),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FyCheckRow(
            value: _agreed,
            onChanged: _onAgreedChanged,
            child: Text(
              '我已阅读并同意上述报修须知与服务条款',
              style: FyType.text(
                14,
                weight: 500,
                color: FyColors.of(context).ink,
              ),
            ),
          ),
          const SizedBox(height: 10),
          FyButton(
            '我已知晓并同意，开始报修',
            large: true,
            expand: true,
            onPressed: _agreed ? _proceedToSubmit : null,
          ),
        ],
      ),
    );
  }
}
