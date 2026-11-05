enum ToolCategory {
  systemAndPe('系统与 PE', '纯净原版 Windows 与系统引导启动盘工具'),
  runtimes('运行库', 'VC++、DirectX 与系统常用运行环境'),
  software('实用软件', '硬件检测箱、解压、卸载与官方驱动等实用工具'),
  commands('排障命令', 'Windows 常用维护与故障修复命令速查'),
  network('本机网络检查', '本机网络连接、校园网与公网连通性检查');

  final String label;
  final String description;
  const ToolCategory(this.label, this.description);
}

class ToolboxItem {
  final String id;
  final String name;
  final ToolCategory category;
  final String desc;
  final String? detail;
  final String? version;
  final String officialUrl;
  final String? downloadUrl;
  final List<String> tags;
  final bool isOfficial;
  final bool isFoss; // Free and Open Source Software

  const ToolboxItem({
    required this.id,
    required this.name,
    required this.category,
    required this.desc,
    this.detail,
    this.version,
    required this.officialUrl,
    this.downloadUrl,
    this.tags = const [],
    this.isOfficial = true,
    this.isFoss = false,
  });
}

enum CommandRiskLevel {
  safe('安全', '只读检测或无损修复'),
  notice('注意', '会重置网络配置或重启生效');

  final String label;
  final String description;
  const CommandRiskLevel(this.label, this.description);
}

class TroubleshootCommand {
  final String id;
  final String title;
  final String command;
  final String description;
  final CommandRiskLevel riskLevel;
  final bool requireAdmin;
  final String steps;

  const TroubleshootCommand({
    required this.id,
    required this.title,
    required this.command,
    required this.description,
    this.riskLevel = CommandRiskLevel.safe,
    this.requireAdmin = true,
    required this.steps,
  });
}

enum ProbeTargetType {
  campus('校园网/校内'),
  dns('公共 DNS'),
  internet('主流互联网'),
  international('国际互联网'),
  mirror('开源镜像站');

  final String label;
  const ProbeTargetType(this.label);
}

class NetworkProbeTarget {
  final String name;
  final String host;
  final int port;
  final ProbeTargetType type;

  const NetworkProbeTarget({
    required this.name,
    required this.host,
    this.port = 80,
    required this.type,
  });
}

class NetworkProbeResult {
  final NetworkProbeTarget target;
  final bool isSuccess;
  final int latencyMs;
  final String? ip;
  final String? errorMsg;

  const NetworkProbeResult({
    required this.target,
    required this.isSuccess,
    required this.latencyMs,
    this.ip,
    this.errorMsg,
  });
}
