import '../models/toolbox_item_model.dart';

class ToolboxService {
  /// 获取所有工具与软件清单
  List<ToolboxItem> getAllItems() => _items;

  /// 按分类筛选
  List<ToolboxItem> getItemsByCategory(ToolCategory category) {
    return _items.where((item) => item.category == category).toList();
  }

  /// 搜索工具与软件
  List<ToolboxItem> searchItems(String query) {
    if (query.trim().isEmpty) return _items;
    final q = query.trim().toLowerCase();
    return _items.where((item) {
      final matchName = item.name.toLowerCase().contains(q);
      final matchDesc = item.desc.toLowerCase().contains(q);
      final matchTag = item.tags.any((t) => t.toLowerCase().contains(q));
      return matchName || matchDesc || matchTag;
    }).toList();
  }

  /// 获取所有维护与排障命令
  List<TroubleshootCommand> getAllCommands() => _commands;

  /// 搜索排障命令
  List<TroubleshootCommand> searchCommands(String query) {
    if (query.trim().isEmpty) return _commands;
    final q = query.trim().toLowerCase();
    return _commands.where((cmd) {
      final matchTitle = cmd.title.toLowerCase().contains(q);
      final matchDesc = cmd.description.toLowerCase().contains(q);
      final matchCmd = cmd.command.toLowerCase().contains(q);
      return matchTitle || matchDesc || matchCmd;
    }).toList();
  }

  static const List<ToolboxItem> _items = [
    // ---------------- 系统与 PE ----------------
    ToolboxItem(
      id: 'wepe',
      name: '微PE工具箱 (WePE)',
      category: ToolCategory.systemAndPe,
      desc: '业内公认最纯净的 PE 工具，无强制绑定、无主页篡改',
      detail: '支持制作跨越 Legacy 与 UEFI 引导的双模式启动 U 盘，内含全套常用分区与装机维护工具。',
      officialUrl: 'https://www.wepe.com.cn/',
      downloadUrl: 'https://www.wepe.com.cn/download.html',
      tags: ['PE启动盘', '纯净推荐', '装机必备'],
      isOfficial: true,
      isFoss: false,
    ),
    ToolboxItem(
      id: 'ventoy',
      name: 'Ventoy 多系统启动盘',
      category: ToolCategory.systemAndPe,
      desc: '新一代多合一启动盘制作工具，无需反复格式化 U 盘',
      detail: '制作完成后只需把各种 ISO 镜像文件拷进 U 盘即可启动，支持 Windows/Linux 多系统共存。',
      officialUrl: 'https://www.ventoy.net/',
      downloadUrl: 'https://www.ventoy.net/cn/download.html',
      tags: ['开源神器', '多系统', 'U盘启动'],
      isOfficial: true,
      isFoss: true,
    ),
    ToolboxItem(
      id: 'rufus',
      name: 'Rufus 启动盘制作工具',
      category: ToolCategory.systemAndPe,
      desc: '超快且小巧的单系统 ISO 镜像刻录工具',
      detail: '制作 Windows 11 安装介质时可一键跳过 TPM 2.0、Secure Boot 与在线微软账号要求。',
      officialUrl: 'https://rufus.ie/',
      downloadUrl: 'https://rufus.ie/zh/',
      tags: ['开源', '绕过TPM', '刻录工具'],
      isOfficial: true,
      isFoss: true,
    ),
    ToolboxItem(
      id: 'ms_win11',
      name: '微软官方 Windows 11 原版镜像',
      category: ToolCategory.systemAndPe,
      desc: '微软官方 ISO 镜像直链与介质创建工具',
      detail: '最干净的原版 Windows 11 镜像，不含任何第三方软件与后门捆绑。',
      officialUrl: 'https://www.microsoft.com/zh-cn/software-download/windows11',
      downloadUrl: 'https://www.microsoft.com/zh-cn/software-download/windows11',
      tags: ['官方原版', 'Win11', '系统镜像'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'ms_win10',
      name: '微软官方 Windows 10 原版镜像',
      category: ToolCategory.systemAndPe,
      desc: '微软官方 Windows 10 介质创建工具与原版 ISO',
      detail: '适合老旧机型安装的稳定版本，官网直下正规镜像。',
      officialUrl: 'https://www.microsoft.com/zh-cn/software-download/windows10',
      downloadUrl: 'https://www.microsoft.com/zh-cn/software-download/windows10',
      tags: ['官方原版', 'Win10', '系统镜像'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'next_itellyou',
      name: 'NEXT ITeLLYou (MSDN我告诉你)',
      category: ToolCategory.systemAndPe,
      desc: '国内最知名、历史最悠久的原版系统镜像与纯净软件下载站',
      detail: '提供原版 Windows 系统 MSDN 镜像的 SHA1/ED2K/BT 下载磁链，所有资源均源自微软原厂。',
      officialUrl: 'https://next.itellyou.cn/',
      downloadUrl: 'https://next.itellyou.cn/',
      tags: ['MSDN', '系统镜像', '原版纯净'],
      isOfficial: true,
    ),

    // ---------------- 必备运行库 ----------------
    ToolboxItem(
      id: 'msvc_runtime',
      name: 'Visual C++ 官方运行库',
      category: ToolCategory.runtimes,
      desc: '解决大多数软件启动报错缺少 msvcp140.dll 等问题',
      detail: '微软官方支持的 Visual C++ 2015-2022 最新整合包，包含 X64 与 ARM64 运行时。',
      officialUrl: 'https://learn.microsoft.com/zh-cn/cpp/windows/latest-supported-vc-redist',
      downloadUrl: 'https://learn.microsoft.com/zh-cn/cpp/windows/latest-supported-vc-redist',
      tags: ['DLL报错', '微软官方', '运行必备'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'msvc_aio',
      name: '微软常用运行库合集 (MSVBCRT AIO)',
      category: ToolCategory.runtimes,
      desc: '装机必备一键式运行库合集，覆盖 2005-2022 全版本 VC++',
      detail: '包含 Visual Basic 虚拟机、Visual C++ 2005~2022 全系列，一键安装永绝 DLL 缺失报错。',
      officialUrl: 'https://github.com/abbodi1406/vcredist',
      downloadUrl: 'https://github.com/abbodi1406/vcredist/releases',
      tags: ['一键安装', '开源合集', '装机必备'],
      isOfficial: true,
      isFoss: true,
    ),
    ToolboxItem(
      id: 'directx_official',
      name: 'DirectX 最终用户运行时 (微软官方)',
      category: ToolCategory.runtimes,
      desc: '微软官方 DirectX 9.0c / 10 / 11 最终用户运行时 Web 安装包',
      detail: '官方渠道补全老旧游戏和旧程序所需的 d3dx9_xx.dll、XInput 等组件，避免第三方修改版风险。',
      officialUrl: 'https://www.microsoft.com/zh-cn/download/details.aspx?id=35',
      downloadUrl: 'https://www.microsoft.com/zh-cn/download/details.aspx?id=35',
      tags: ['DirectX', '微软官方', '游戏补丁'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'dotnet_runtime',
      name: '.NET Framework & Runtime',
      category: ToolCategory.runtimes,
      desc: '微软 .NET 运行时与桌面运行时官方下载',
      detail: '包含 .NET Desktop Runtime 8.0/6.0 与经典 .NET Framework 4.8，现代软件必备。',
      officialUrl: 'https://dotnet.microsoft.com/zh-cn/download/dotnet',
      downloadUrl: 'https://dotnet.microsoft.com/zh-cn/download/dotnet',
      tags: ['微软官方', '运行框架', '.NET'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'webview2',
      name: 'Microsoft Edge WebView2 运行时',
      category: ToolCategory.runtimes,
      desc: '现代 Windows 应用（微信、各种桌面客户端）内置网页渲染底座',
      detail: '微软基于 Chromium 内核的嵌入式网页组件，Win10 及以上系统现代应用必备。',
      officialUrl: 'https://developer.microsoft.com/zh-cn/microsoft-edge/webview2/',
      downloadUrl: 'https://developer.microsoft.com/zh-cn/microsoft-edge/webview2/#download',
      tags: ['微软官方', '现代应用必备', 'Chromium'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'java_temurin',
      name: 'Java 运行时 (Eclipse Temurin / OpenJDK)',
      category: ToolCategory.runtimes,
      desc: '纯净免费的开源生产级 Java JRE / JDK 运行环境',
      detail: '高校 Java 课程、Minecraft 以及各类 Java 桌面软件的纯净运行底座，无 Oracle 商业版权限制。',
      officialUrl: 'https://adoptium.net/',
      downloadUrl: 'https://adoptium.net/temurin/releases/',
      tags: ['Java', '开源纯净', 'OpenJDK'],
      isOfficial: true,
      isFoss: true,
    ),

    // ---------------- 实用软件 ----------------
    ToolboxItem(
      id: 'tbtool',
      name: '图吧工具箱 (TbTool)',
      category: ToolCategory.software,
      desc: '开源纯净的电脑硬件检测与验机跑分综合工具箱',
      detail: '集成 CPU-Z、GPU-Z、AIDA64、CrystalDiskInfo 等常用验机、烤机与排障工具，单文件免安装。',
      officialUrl: 'http://www.tbtool.cn/',
      downloadUrl: 'http://www.tbtool.cn/',
      tags: ['硬件检测', '电脑验机', '纯净开源'],
      isOfficial: true,
      isFoss: true,
    ),
    ToolboxItem(
      id: '7zip',
      name: '7-Zip 压缩软件',
      category: ToolCategory.software,
      desc: '开源纯净的高压缩比解压工具，零广告无流氓弹窗',
      detail: '支持 7z, ZIP, RAR, TAR, GZ 等全格式解压，占用极低，无任何商业弹窗。',
      officialUrl: 'https://www.7-zip.org/',
      downloadUrl: 'https://www.7-zip.org/download.html',
      tags: ['开源', '解压缩', '无弹窗'],
      isOfficial: true,
      isFoss: true,
    ),
    ToolboxItem(
      id: 'geek_uninstaller',
      name: 'Geek Uninstaller',
      category: ToolCategory.software,
      desc: '轻量单文件强力卸载神器，深度清理注册表残留',
      detail: '单文件免安装，支持强制删除流氓残留、管理 Windows 应用商店软件。',
      officialUrl: 'https://geekuninstaller.com/',
      downloadUrl: 'https://geekuninstaller.com/download',
      tags: ['强力卸载', '注册表清理', '绿色单文件'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'everything',
      name: 'Everything 文件快速搜索',
      category: ToolCategory.software,
      desc: '毫秒级本地文件索引与搜索工具',
      detail: '基于 NTFS 文件系统日志，几十万个文件瞬间检索，装机必备搜索利器。',
      officialUrl: 'https://www.voidtools.com/zh-cn/',
      downloadUrl: 'https://www.voidtools.com/zh-cn/downloads/',
      tags: ['文件搜索', '毫秒响应', '装机必备'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'sumatrapdf',
      name: 'Sumatra PDF 阅读器',
      category: ToolCategory.software,
      desc: '极简且启动飞快的开源 PDF / ePub / Mobi 阅读器',
      detail: '只有几兆体积，秒开大文件 PDF，内存占用极小。',
      officialUrl: 'https://www.sumatrapdfreader.org/',
      downloadUrl: 'https://www.sumatrapdfreader.org/download-free-pdf-viewer',
      tags: ['开源', 'PDF轻量', '秒启动'],
      isOfficial: true,
      isFoss: true,
    ),
    ToolboxItem(
      id: 'potplayer',
      name: 'PotPlayer 媒体播放器',
      category: ToolCategory.software,
      desc: '功能极其强大的全能视频与音频本地播放器',
      detail: '支持硬解加速、外挂字幕自动匹配与丰富的画面调校功能。',
      officialUrl: 'https://potplayer.daum.net/',
      downloadUrl: 'https://potplayer.daum.net/',
      tags: ['影音播放', '全能解码', '无广告'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'nvidia_driver',
      name: 'NVIDIA (N卡) 显卡官方驱动',
      category: ToolCategory.software,
      desc: 'GeForce / RTX 独立显卡官方 Game Ready 驱动直链',
      detail: '官方渠道下载纯净显卡驱动，拒绝三方驱动管家暗度陈仓。',
      officialUrl: 'https://www.nvidia.cn/Download/index.aspx?lang=cn',
      downloadUrl: 'https://www.nvidia.cn/Download/index.aspx?lang=cn',
      tags: ['显卡驱动', 'N卡', '官方源'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'amd_driver',
      name: 'AMD (A卡) 显卡官方驱动',
      category: ToolCategory.software,
      desc: 'Radeon 显卡与锐龙 APU 官方 Adrenalin 驱动支持',
      detail: 'AMD 官方驱动与技术支持中心，提供纯净原版驱动套件。',
      officialUrl: 'https://www.amd.com/zh-cn/support/download/drivers.html',
      downloadUrl: 'https://www.amd.com/zh-cn/support/download/drivers.html',
      tags: ['显卡驱动', 'A卡', '官方源'],
      isOfficial: true,
    ),
    ToolboxItem(
      id: 'intel_driver',
      name: 'Intel (I卡) 驱动与支持助理',
      category: ToolCategory.software,
      desc: '英特尔官方驱动自动检测与升级工具',
      detail: '安全更新 Wi-Fi 网卡、蓝牙及 Intel 核心/Arc 独立显卡驱动。',
      officialUrl: 'https://www.intel.cn/content/www/cn/zh/support/detect.html',
      downloadUrl: 'https://www.intel.cn/content/www/cn/zh/support/detect.html',
      tags: ['官方驱动', 'I卡', '网卡驱动'],
      isOfficial: true,
    ),
  ];

  static const List<TroubleshootCommand> _commands = [
    TroubleshootCommand(
      id: 'battery_report',
      title: '生成笔记本电池健康度与损耗报告',
      command: 'powercfg /batteryreport /output "C:\\battery_report.html"',
      description: '详细检测笔记本电池的设计容量、当前充饱容量、充放电循环次数及损耗百分比。',
      steps: '管理员运行后，在 C 盘根目录下双击打开 battery_report.html 即可在浏览器中查阅。',
      riskLevel: CommandRiskLevel.safe,
      requireAdmin: true,
    ),
    TroubleshootCommand(
      id: 'sfc_scannow',
      title: '系统核心文件完整性扫描与修复 (SFC)',
      command: 'sfc /scannow',
      description: '扫描所有受保护的系统核心文件，并使用完好备份替换损坏的文件。适用于系统经常弹窗报错、功能异常时。',
      steps: '按 Win + X 选择【终端(管理员)】或【PowerShell(管理员)】，粘贴命令后回车，耐心等待进度达到 100%。',
      riskLevel: CommandRiskLevel.safe,
      requireAdmin: true,
    ),
    TroubleshootCommand(
      id: 'dism_repair',
      title: 'DISM 联机修复 Windows 映像损坏',
      command: 'DISM /Online /Cleanup-Image /RestoreHealth',
      description: '当 SFC 提示无法修复文件时，通过 Windows Update 官方源下载校验并自动修复系统底层组件映像。',
      steps: '管理员身份运行终端，需保持电脑连接网络，扫描修复通常需要 5~15 分钟。',
      riskLevel: CommandRiskLevel.safe,
      requireAdmin: true,
    ),
    TroubleshootCommand(
      id: 'winsock_reset',
      title: '重置网络 Winsock 协议栈 (断网自救)',
      command: 'netsh winsock reset',
      description: '清除网络套接字目录与代理劫持残留。常用于“Wi-Fi 已连接但无法上网”、“所有网页打不开但能上微信”的情况。',
      steps: '管理员权限运行后回车，执行成功后【必须重启电脑】方可生效。',
      riskLevel: CommandRiskLevel.notice,
      requireAdmin: true,
    ),
    TroubleshootCommand(
      id: 'flush_dns',
      title: '刷新并清空本机本地 DNS 解析缓存',
      command: 'ipconfig /flushdns',
      description: '清空过期的 DNS 域名缓存记录。常用于网页因解析故障无法打开、校园网认证后仍无法加载网页。',
      steps: '普通 CMD 或终端窗口均可直接执行，回车即刻生效，无需重启。',
      riskLevel: CommandRiskLevel.safe,
      requireAdmin: false,
    ),
    TroubleshootCommand(
      id: 'renew_ip',
      title: '重新向路由器/校园网申请分配本地 IP',
      command: 'ipconfig /release && ipconfig /renew',
      description: '先释放当前分配的局域网 IP，再重新向 DHCP 服务器（路由器或校园网）申请新 IP，解决 IP 冲突。',
      steps: '运行后网络会短暂断开 2~5 秒，随后自动获取新 IP。',
      riskLevel: CommandRiskLevel.safe,
      requireAdmin: false,
    ),
    TroubleshootCommand(
      id: 'restart_wuauserv',
      title: '重置 Windows Update 自动更新服务',
      command: 'net stop wuauserv && net stop bits && net start bits && net start wuauserv',
      description: '解决 Windows 更新经常卡在 0% 或反复报错更新失败的问题。',
      steps: '管理员身份运行终端，先停用再重新拉起后台更新传输服务。',
      riskLevel: CommandRiskLevel.safe,
      requireAdmin: true,
    ),
  ];
}
