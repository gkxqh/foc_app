import 'dart:math';

import 'mascot_config.dart';

/// 吉祥物台词场景。
enum MascotScene {
  loginWelcome,
  empty,
  complete,
  claim,
  submitFailed,
  networkError,
  permissionDenied,
  lateNight,
  easterEgg,
}

/// 台词库：每场景按语气给一句，避免长篇大论。
/// 错误场景只做陪衬，文字说明仍然保留在页面上。
class MascotLines {
  const MascotLines._();

  static const Map<MascotScene, ({String cold, String lively})> _lines = {
    MascotScene.loginWelcome: (cold: '回来了。设备还撑得住？', lively: '欢迎回来！'),
    MascotScene.empty: (cold: '目前没有工单。难得清静。', lively: '还没有工单哦～'),
    MascotScene.complete: (cold: '修好了。验收一下。', lively: '搞定啦，记得给个好评！'),
    MascotScene.claim: (cold: '接了。别拖太久。', lively: '交给我吧！'),
    MascotScene.submitFailed: (cold: '没提交上，再来一次。', lively: '呜，失败了，再来一次？'),
    MascotScene.networkError: (cold: '网断了。不是我的锅。', lively: '网络开小差了～'),
    MascotScene.permissionDenied: (cold: '这儿，你还进不来。', lively: '这里暂时进不去哦'),
    MascotScene.lateNight: (cold: '这个点还在修？', lively: '夜深啦，注意休息～'),
    MascotScene.easterEgg: (cold: '……手痒？', lively: '别戳啦！'),
  };

  /// 无展示位时的通用点击台词。
  static const Map<MascotTone, List<String>> _tapLines = {
    MascotTone.cold: ['……有事说事。', '戳我干嘛，我在发呆。', '手痒的话，去接张工单。', '看够了没？我要下班了。'],
    MascotTone.lively: ['诶嘿！今天状态很好！', '好耶！被戳到了～', '要不要一起去看新活动？', '有我在，放心啦～'],
    MascotTone.mixed: [
      '……有事说事。',
      '诶嘿！今天状态很好！',
      '戳我干嘛，我在发呆。',
      '好耶！被戳到了～',
      '有我在，放心啦～',
    ],
    MascotTone.silent: [],
  };

  /// 分页面点击台词：每个互动展示位两套风格各 5 句，mixed 合并两套。
  /// 技术员证不参与互动（页面本身是静态证件），因此不列入。
  /// 句子控制在 12 字内，气泡预留高度才不会折行抖动。
  static const Map<MascotSlot, ({List<String> cold, List<String> lively})>
  _pageTapLines = {
    MascotSlot.login: (
      cold: ['回来了。设备还撑得住？', '磨蹭什么，快进去。', '还愣着？', '我又不会跑，急什么。', '今天也少给我添乱。'],
      lively: ['欢迎回来！', '你来啦！今天也加油～', '等你半天啦，快进快进！', '登录成功，撒花～', '路上辛苦啦，先歇会儿？'],
    ),
    MascotSlot.home: (
      cold: ['状态正常，别得意。', '别又拖到最后一刻。', '数据都摆这儿了。', '先看哪头？', '今天挺正常的。'],
      lively: ['都准备好啦！', '要不要看新的单子？', '今天也一起冲～', '有我在，别担心！', '要我帮你数单子吗？'],
    ),
    MascotSlot.tickets: (
      cold: ['没单子，清静。', '有单子再来叫我。', '以前的事都记在下面。', '这页空着挺好。', '太闲的话去接一单吧。'],
      lively: ['暂时没工单哦～', '新单子会出现的！', '这么空，好无聊呀～', '要不要去接一单？', '我帮你盯着列表！'],
    ),
    MascotSlot.services: (
      cold: ['都摆出来了，自己看。', '需要哪个服务？', '按分类找。', '都加载好了，慢慢看。', '先看说明再点。'],
      lively: ['看看有什么服务吧～', '我帮你守着工具箱！', '想用哪个？我陪你', '都给你备好啦～', '这里藏着好多宝贝～'],
    ),
    MascotSlot.me: (
      cold: ['账号没问题。', '资料别乱改。', '要改设置吗?', '设置只留在这台机器。', '头像挺有趣...'],
      lively: ['今天状态不错嘛！', '想改点什么吗？', '账号交给我看着～', '设置随时能调哦！', '你今天看着真精神！'],
    ),
    MascotSlot.overhaul: (
      cold: ['选好身份再上岗。', '现场注意安全。', '开盖记得断电。', '开工前先拍照留档。', '保护好设备。'],
      lively: ['今天修什么？', '选个身份开工吧！', '大修我陪你！', '工具带齐了吗？', '一起把设备修好！'],
    ),
    MascotSlot.toolbox: (
      cold: ['工具自己挑。', '别下错镜像。', '分好类了，别瞎翻。', '来路不明软件的别乱碰。', '有需要补充的工具吗？'],
      lively: ['需要哪个工具？', '我帮你找找～', '装机我可是老手！', '这里工具超全哦～', '点一下就打开啦！'],
    ),
    MascotSlot.wiki: (
      cold: ['文档比记忆可靠。', '看完记得实践。', '慢慢读，不急。', '先读再动手。', '光看可不够。'],
      lively: ['学到新东西了吗？', '这段我帮你标好了～', '慢慢读，不着急～', '知识就是力量！', '有收获就点个赞吧～'],
    ),
  };

  static final Random _random = Random();
  static final Map<String, int> _lastTapIndex = {};

  /// 取一句台词。tone 为 silent 时不说话。
  static String of(MascotScene scene, {MascotTone tone = MascotTone.mixed}) {
    final pair = _lines[scene];
    if (pair == null) return '';
    if (tone == MascotTone.cold) return pair.cold;
    if (tone == MascotTone.lively || tone == MascotTone.mixed) {
      return switch (scene) {
        MascotScene.loginWelcome ||
        MascotScene.complete ||
        MascotScene.claim ||
        MascotScene.lateNight => pair.lively,
        _ => pair.cold,
      };
    }
    return ''; // silent
  }

  /// 点击时按展示位随机取一句，避免连续两次重复。silent 返回 null。
  static String? randomTap(MascotTone tone, {MascotSlot? slot}) {
    if (slot == MascotSlot.techCard) return null; // 静态证件页不说话
    final lines = pageLines(slot, tone);
    if (lines.isEmpty) return null;
    final key = '${slot?.name ?? 'global'}_${tone.name}';
    var index = _random.nextInt(lines.length);
    if (lines.length > 1 && index == (_lastTapIndex[key] ?? -1)) {
      index = (index + 1) % lines.length;
    }
    _lastTapIndex[key] = index;
    return lines[index];
  }

  /// 某展示位在给定风格下的全部台词，供测试与文档核对。
  static List<String> pageLines(MascotSlot? slot, MascotTone tone) {
    if (slot == MascotSlot.techCard) return const <String>[];
    final page = slot == null ? null : _pageTapLines[slot];
    if (page == null) return _tapLines[tone] ?? const <String>[];
    return switch (tone) {
      MascotTone.cold => page.cold,
      MascotTone.lively => page.lively,
      MascotTone.mixed => [...page.cold, ...page.lively],
      MascotTone.silent => const <String>[],
    };
  }
}
