class TopTechModel {
  final String nickname;
  final int count;
  final String? campus;

  TopTechModel({required this.nickname, required this.count, this.campus});

  factory TopTechModel.fromJson(Map<String, dynamic> json) {
    return TopTechModel(
      nickname: json['nickname']?.toString() ?? '技术员',
      count: (json['count'] is int)
          ? json['count']
          : int.tryParse(json['count']?.toString() ?? '0') ?? 0,
      campus: json['campus']?.toString(),
    );
  }
}
