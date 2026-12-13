/// 吉祥物可独立配置的展示位。设置页在总开关下按页面/业务分类列出。
enum MascotSlot {
  login, // 登录页迎宾
  home, // 工作台首页常驻
  tickets, // 报修与工单空态
  techCard, // 技术员证背面
  services, // 服务页
  me, // 我的页
  overhaul, // 大修身份选择
  toolbox, // 工具箱
  wiki, // Wiki 阅读
}

extension MascotSlotLabel on MascotSlot {
  String get label => switch (this) {
    MascotSlot.login => '登录迎宾',
    MascotSlot.home => '首页',
    MascotSlot.tickets => '报修与工单空态',
    MascotSlot.techCard => '技术员证',
    MascotSlot.services => '服务页',
    MascotSlot.me => '我的页',
    MascotSlot.overhaul => '大修身份选择',
    MascotSlot.toolbox => '工具箱',
    MascotSlot.wiki => 'Wiki 阅读',
  };
}

/// 台词风格。silent 只显示姿态、不弹台词气泡。
enum MascotTone { cold, lively, mixed, silent }

extension MascotToneLabel on MascotTone {
  String get label => switch (this) {
    MascotTone.cold => '高冷学姐',
    MascotTone.lively => '元气学妹',
    MascotTone.mixed => '随机混合',
    MascotTone.silent => '关闭说话',
  };
}
