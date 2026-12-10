/// 本机保存的登录账号（QQ 式快速切换）。
/// - legacy 账号：token 为服务端 fy_app_tokens 30 天凭据，退出登录不会吊销，refreshToken 为空；
/// - fyauth 账号（P3 统一身份认证）：token 为 IdP JWT（15 分钟），refreshToken 为 30 天
///   轮换凭据——切换账号时先续期再验证；轮换后旧 refresh 作废，保存值以最近一次为准。
class SavedAccount {
  final String phone;
  final String token;
  final String refreshToken;
  final String tokenKind; // 'legacy' | 'jwt'
  final String nickname;
  final String avatarUrl;
  final String role;
  final int savedAt; // 毫秒时间戳

  const SavedAccount({
    required this.phone,
    required this.token,
    this.refreshToken = '',
    this.tokenKind = 'legacy',
    this.nickname = '',
    this.avatarUrl = '',
    this.role = 'user',
    required this.savedAt,
  });

  factory SavedAccount.fromJson(Map<String, dynamic> json) {
    return SavedAccount(
      phone: json['phone']?.toString() ?? '',
      token: json['token']?.toString() ?? '',
      refreshToken: json['refreshToken']?.toString() ?? '',
      tokenKind: json['tokenKind']?.toString() ?? 'legacy',
      nickname: json['nickname']?.toString() ?? '',
      avatarUrl: json['avatarUrl']?.toString() ?? '',
      role: json['role']?.toString() ?? 'user',
      savedAt: (json['savedAt'] is int) ? json['savedAt'] : 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'phone': phone,
    'token': token,
    'refreshToken': refreshToken,
    'tokenKind': tokenKind,
    'nickname': nickname,
    'avatarUrl': avatarUrl,
    'role': role,
    'savedAt': savedAt,
  };

  /// 138****0000 形式的掩码手机号
  String get maskedPhone {
    if (phone.length == 11) {
      return '${phone.substring(0, 3)}****${phone.substring(7)}';
    }
    return phone;
  }
}
