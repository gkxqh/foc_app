/// 志愿积分门户（app.feiyang.ac.cn/approval）一期只读接口模型。
///
/// 字段与门户 `auth/me`、`scores/me` 返回逐一对应；解析对数字类型宽容
/// （服务端 JSON 里积分可能是 int 或 double），缺省值按 0 / 空处理。
library;

double _asDouble(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

int _asInt(dynamic v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

String _asString(dynamic v) => v == null ? '' : v.toString();

List<String> _asStringList(dynamic v) =>
    v is List ? v.map((e) => e.toString()).toList(growable: false) : const [];

/// 门户角色：与网页端同源（`roles_auto` IAM 同步 + `roles_manual` 手工）。
class VolunteerRoles {
  const VolunteerRoles({
    this.admin = false,
    this.operator = false,
    this.reviewer = const [],
    this.minister = const [],
    this.statistician = const [],
  });

  final bool admin;
  final bool operator;
  final List<String> reviewer;
  final List<String> minister;
  final List<String> statistician;

  factory VolunteerRoles.fromJson(Map<String, dynamic> json) => VolunteerRoles(
    admin: json['admin'] == true,
    operator: json['operator'] == true,
    reviewer: _asStringList(json['reviewer']),
    minister: _asStringList(json['minister']),
    statistician: _asStringList(json['statistician']),
  );

  /// 用于展示的角色标签；普通成员为空。
  List<String> get labels => [
    if (admin) '管理员',
    if (operator) '运营',
    if (reviewer.isNotEmpty) '审批员',
    if (minister.isNotEmpty) '部长',
    if (statistician.isNotEmpty) '统计员',
  ];
}

/// 门户账号（与飞扬身份经 `fy_auth_bindings` 绑定）。
class VolunteerUser {
  const VolunteerUser({
    this.id = '',
    this.studentNo = '',
    this.name = '',
    this.department = '',
    this.mustChange = false,
    this.active = true,
    this.createdAt = '',
    this.avatarUrl,
    this.roles = const VolunteerRoles(),
  });

  final String id;
  final String studentNo;
  final String name;
  final String department;
  final bool mustChange;
  final bool active;
  final String createdAt;
  final String? avatarUrl;
  final VolunteerRoles roles;

  factory VolunteerUser.fromJson(Map<String, dynamic> json) => VolunteerUser(
    id: _asString(json['id']),
    studentNo: _asString(json['student_no']),
    name: _asString(json['name']),
    department: _asString(json['department']),
    mustChange: json['must_change'] == true,
    active: json['active'] != false,
    createdAt: _asString(json['created_at']),
    avatarUrl: json['avatarUrl']?.toString(),
    roles: json['roles'] is Map
        ? VolunteerRoles.fromJson(
            Map<String, dynamic>.from(json['roles'] as Map),
          )
        : const VolunteerRoles(),
  );
}

/// `GET /auth/me` 响应。
class VolunteerMe {
  const VolunteerMe({
    required this.user,
    this.categories = const [],
    this.departments = const [],
  });

  final VolunteerUser user;
  final List<String> categories;
  final List<String> departments;

  factory VolunteerMe.fromJson(Map<String, dynamic> json) => VolunteerMe(
    user: VolunteerUser.fromJson(
      json['user'] is Map
          ? Map<String, dynamic>.from(json['user'] as Map)
          : const <String, dynamic>{},
    ),
    categories: _asStringList(json['categories']),
    departments: _asStringList(json['departments']),
  );
}

/// 积分手工调整/历史登记（`entries` 里 `kind` = correction / deduction / history）。
class VolunteerAdjustment {
  const VolunteerAdjustment({
    required this.id,
    required this.kind,
    required this.amount,
    required this.effectiveOn,
    this.category = '',
    this.reason = '',
  });

  final String id;

  /// `correction` 积分更正 / `deduction` 制度扣分 / `history` 历史登记
  final String kind;
  final double amount;
  final String effectiveOn;
  final String category;
  final String reason;

  String get kindLabel => switch (kind) {
    'history' => '历史积分',
    'deduction' => '制度扣分',
    'correction' => '积分更正',
    _ => '积分调整',
  };

  factory VolunteerAdjustment.fromJson(Map<String, dynamic> json) =>
      VolunteerAdjustment(
        id: _asString(json['id']),
        kind: _asString(json['kind']),
        amount: _asDouble(json['amount']),
        effectiveOn: _asString(json['effective_on']),
        category: _asString(json['category']),
        reason: _asString(json['reason']),
      );
}

/// 已通过志愿申请（`contributions` 条目）。
class VolunteerContribution {
  const VolunteerContribution({
    required this.id,
    required this.date,
    required this.activity,
    required this.category,
    required this.points,
  });

  final String id;
  final String date;
  final String activity;
  final String category;
  final double points;

  factory VolunteerContribution.fromJson(Map<String, dynamic> json) =>
      VolunteerContribution(
        id: _asString(json['id']),
        date: _asString(json['date']),
        activity: _asString(json['activity']),
        category: _asString(json['category']),
        points: _asDouble(json['points']),
      );
}

/// `GET /scores/me?month=YYYY-MM` 响应。
class VolunteerScores {
  const VolunteerScores({
    required this.today,
    required this.year,
    required this.semesterStart,
    required this.semesterEnd,
    required this.semesterLabel,
    required this.month,
    required this.total,
    required this.semesterTotal,
    required this.monthTotal,
    required this.semesterAdjustment,
    required this.pending,
    required this.approvedCount,
    required this.activeDays,
    required this.entries,
    required this.contributions,
    required this.categories,
  });

  final String today;
  final int year;
  final String semesterStart;
  final String semesterEnd;
  final String semesterLabel;

  /// 当前统计月份（服务端按东八区解析，缺省为当月）
  final String month;

  /// 累计积分（已通过申请 + 全部手工调整，历史口径）
  final double total;

  /// 本学期积分
  final double semesterTotal;

  /// 所选月份积分
  final double monthTotal;

  /// 本学期手工调整合计
  final double semesterAdjustment;

  /// 审批中（REVIEW/WAITING/PENDING）的申请数
  final int pending;

  /// 本学期已通过申请数
  final int approvedCount;

  /// 本学期有通过记录的活跃天数
  final int activeDays;

  final List<VolunteerAdjustment> entries;
  final List<VolunteerContribution> contributions;

  /// 本学期各分类积分（顺序以服务端 categories 为准）
  final Map<String, double> categories;

  factory VolunteerScores.fromJson(Map<String, dynamic> json) {
    final entries = <VolunteerAdjustment>[];
    if (json['entries'] is List) {
      for (final e in json['entries'] as List) {
        if (e is Map) {
          entries.add(
            VolunteerAdjustment.fromJson(Map<String, dynamic>.from(e)),
          );
        }
      }
    }
    final contributions = <VolunteerContribution>[];
    if (json['contributions'] is List) {
      for (final e in json['contributions'] as List) {
        if (e is Map) {
          contributions.add(
            VolunteerContribution.fromJson(Map<String, dynamic>.from(e)),
          );
        }
      }
    }
    final categories = <String, double>{};
    if (json['categories'] is Map) {
      (json['categories'] as Map).forEach((k, v) {
        categories[k.toString()] = _asDouble(v);
      });
    }
    return VolunteerScores(
      today: _asString(json['today']),
      year: _asInt(json['year']),
      semesterStart: _asString(json['semesterStart']),
      semesterEnd: _asString(json['semesterEnd']),
      semesterLabel: _asString(json['semesterLabel']),
      month: _asString(json['month']),
      total: _asDouble(json['total']),
      semesterTotal: _asDouble(json['semesterTotal']),
      monthTotal: _asDouble(json['monthTotal']),
      semesterAdjustment: _asDouble(json['semesterAdjustment']),
      pending: _asInt(json['pending']),
      approvedCount: _asInt(json['approvedCount']),
      activeDays: _asInt(json['activeDays']),
      entries: entries,
      contributions: contributions,
      categories: categories,
    );
  }
}

/// 积分明细列表的统一视图（已通过申请 + 手工调整，按日期倒序合并）。
class VolunteerRecord {
  const VolunteerRecord({
    required this.date,
    required this.title,
    required this.category,
    required this.points,
    this.tag,
  });

  final String date;
  final String title;
  final String category;
  final double points;

  /// 调整类记录的来源标签（历史积分/制度扣分/积分更正）；申请类为空。
  final String? tag;
}

// ─────────────────────────── 二期：申请、审批、材料、活动 ───────────────────────────

Map<String, dynamic> _asMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

List<Map<String, dynamic>> _asMapList(dynamic v) => v is List
    ? [
        for (final e in v)
          if (e is Map) Map<String, dynamic>.from(e),
      ]
    : const [];

bool _asBool(dynamic v) => v == true || v == 'true' || v == 1;

/// 门户材料（申请材料 / 活动材料）。[url] 为门户相对路径，需带 Bearer 读取。
class VolunteerFileItem {
  const VolunteerFileItem({
    required this.id,
    required this.name,
    this.size = 0,
    this.mime = '',
    this.url = '',
  });

  final String id;
  final String name;
  final int size;
  final String mime;
  final String url;

  factory VolunteerFileItem.fromJson(Map<String, dynamic> json) =>
      VolunteerFileItem(
        id: _asString(json['id']),
        name: _asString(json['name']),
        size: _asInt(json['size']),
        mime: _asString(json['mime']),
        url: _asString(json['url']),
      );

  bool get isImage => mime.startsWith('image/');

  String get sizeLabel {
    if (size >= 1024 * 1024) {
      return '${(size / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    if (size >= 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    return '$size B';
  }
}

/// 申请/活动记录状态（服务端 business_status）。
enum VolunteerApplicationStatus {
  draft('DRAFT', '草稿'),
  review('REVIEW', '待初审'),
  waiting('WAITING', '待推送'),
  pending('PENDING', '审批中'),
  approved('APPROVED', '已通过'),
  rejected('REJECTED', '已驳回'),
  canceled('CANCELED', '已撤回'),
  deleted('DELETED', '已删除'),
  unknown('UNKNOWN', '未知');

  const VolunteerApplicationStatus(this.code, this.label);
  final String code;
  final String label;

  bool get inProgress => this == review || this == waiting || this == pending;

  static VolunteerApplicationStatus parse(dynamic value) {
    final code = _asString(value).toUpperCase();
    for (final s in values) {
      if (s.code == code) return s;
    }
    return unknown;
  }
}

/// 申请记录（列表项与详情共用字段；详情额外含扩展、调整、评论）。
class VolunteerApplication {
  const VolunteerApplication({
    required this.id,
    this.memberId = '',
    this.memberName = '',
    this.memberStudentNo = '',
    this.memberDepartment = '',
    this.reporterId = '',
    this.reporterName = '',
    this.eventId,
    this.category = '',
    this.department = '',
    this.completedOn = '',
    this.points = 0,
    this.status = VolunteerApplicationStatus.unknown,
    this.activity = '',
    this.basis = '',
    this.metrics = const {},
    this.reviewNote = '',
    this.reviewedAt = '',
    this.submittedAt = '',
    this.dueAt = '',
    this.overdue = false,
    this.lastError = '',
    this.originalId = '',
    this.instanceCode = '',
    this.files = const [],
    this.publicFiles = const [],
    this.canEdit = false,
    this.canReview = false,
    this.canRetry = false,
    this.canCancel = false,
    this.canCopy = false,
    this.extensions = const [],
    this.adjustments = const [],
    this.comments = const [],
  });

  final String id;
  final String memberId;
  final String memberName;
  final String memberStudentNo;
  final String memberDepartment;
  final String reporterId;
  final String reporterName;
  final String? eventId;
  final String category;
  final String department;
  final String completedOn;
  final double points;
  final VolunteerApplicationStatus status;
  final String activity;
  final String basis;
  final Map<String, dynamic> metrics;
  final String reviewNote;
  final String reviewedAt;
  final String submittedAt;
  final String dueAt;
  final bool overdue;
  final String lastError;
  final String originalId;
  final String instanceCode;
  final List<VolunteerFileItem> files;
  final List<VolunteerFileItem> publicFiles;
  final bool canEdit;
  final bool canReview;
  final bool canRetry;
  final bool canCancel;
  final bool canCopy;
  final List<Map<String, dynamic>> extensions;
  final List<VolunteerAdjustment> adjustments;
  final List<String> comments;

  bool get isDraft => status == VolunteerApplicationStatus.draft;
  bool get isEvent => eventId != null && eventId!.isNotEmpty;
  int get totalFileCount => files.length + publicFiles.length;

  factory VolunteerApplication.fromJson(Map<String, dynamic> json) {
    final member = _asMap(json['member']);
    final reporter = _asMap(json['reporter']);
    final extensions = _asMapList(json['extensions']);
    final adjustments = <VolunteerAdjustment>[];
    if (json['adjustments'] is List) {
      for (final e in json['adjustments'] as List) {
        if (e is Map) {
          adjustments.add(
            VolunteerAdjustment.fromJson(Map<String, dynamic>.from(e)),
          );
        }
      }
    }
    final comments = <String>[];
    if (json['comments'] is List) {
      for (final c in json['comments'] as List) {
        final t = _asString(c).trim();
        if (t.isNotEmpty) comments.add(t);
      }
    }
    final fileList = <VolunteerFileItem>[];
    for (final f in _asMapList(json['files'])) {
      fileList.add(VolunteerFileItem.fromJson(f));
    }
    final publicFiles = <VolunteerFileItem>[];
    for (final f in _asMapList(json['publicFiles'])) {
      publicFiles.add(VolunteerFileItem.fromJson(f));
    }
    return VolunteerApplication(
      id: _asString(json['id']),
      memberId: _asString(member['id']),
      memberName: _asString(member['name']),
      memberStudentNo: _asString(member['studentNo']),
      memberDepartment: _asString(member['department']),
      reporterId: _asString(reporter['id']),
      reporterName: _asString(reporter['name']),
      eventId: json['eventId'] == null ? null : _asString(json['eventId']),
      category: _asString(json['category']),
      department: _asString(json['department']),
      completedOn: _asString(json['completedOn']),
      points: _asDouble(json['points']),
      status: VolunteerApplicationStatus.parse(json['status']),
      activity: _asString(json['activity']),
      basis: _asString(json['basis']),
      metrics: _asMap(json['metrics']),
      reviewNote: _asString(json['reviewNote']),
      reviewedAt: _asString(json['reviewedAt']),
      submittedAt: _asString(json['submittedAt']),
      dueAt: _asString(json['dueAt']),
      overdue: _asBool(json['overdue']),
      lastError: _asString(json['lastError']),
      originalId: _asString(json['originalId']),
      instanceCode: _asString(json['instanceCode']),
      files: List.unmodifiable(fileList),
      publicFiles: List.unmodifiable(publicFiles),
      canEdit: _asBool(json['canEdit']),
      canReview: _asBool(json['canReview']),
      canRetry: _asBool(json['canRetry']),
      canCancel: _asBool(json['canCancel']),
      canCopy: _asBool(json['canCopy']),
      extensions: List.unmodifiable(extensions),
      adjustments: List.unmodifiable(adjustments),
      comments: List.unmodifiable(comments),
    );
  }
}

/// `GET /applications` 分页响应。
class VolunteerApplicationPage {
  const VolunteerApplicationPage({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<VolunteerApplication> items;
  final int total;
  final int page;
  final int pageSize;

  bool get hasMore => page * pageSize < total;

  factory VolunteerApplicationPage.fromJson(Map<String, dynamic> json) =>
      VolunteerApplicationPage(
        items: [
          for (final e in _asMapList(json['items']))
            VolunteerApplication.fromJson(e),
        ],
        total: _asInt(json['total']),
        page: _asInt(json['page']).clamp(1, 1 << 30),
        pageSize: _asInt(json['pageSize']),
      );
}

/// 活动（列表项/新建返回）。
class VolunteerEvent {
  const VolunteerEvent({
    required this.id,
    required this.name,
    this.type = '',
    this.department = '',
    this.startsOn = '',
    this.endsOn = '',
    this.creatorId = '',
    this.createdAt = '',
    this.count = 0,
    this.approved = 0,
  });

  final String id;
  final String name;
  final String type;
  final String department;
  final String startsOn;
  final String endsOn;
  final String creatorId;
  final String createdAt;
  final int count;
  final int approved;

  String get typeLabel => switch (type) {
    'repair' => '大修',
    'meeting' => '例会',
    'training' => '培训',
    'other' => '其他',
    _ => type,
  };

  factory VolunteerEvent.fromJson(Map<String, dynamic> json) => VolunteerEvent(
    id: _asString(json['id']),
    name: _asString(json['name']),
    type: _asString(json['type']),
    department: _asString(json['department']),
    startsOn: _asString(json['starts_on'] ?? json['startsOn']),
    endsOn: _asString(json['ends_on'] ?? json['endsOn']),
    creatorId: _asString(json['creator_id'] ?? json['creatorId']),
    createdAt: _asString(json['created_at'] ?? json['createdAt']),
    count: _asInt(json['count']),
    approved: _asInt(json['approved']),
  );
}

class VolunteerEventPage {
  const VolunteerEventPage({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<VolunteerEvent> items;
  final int total;
  final int page;
  final int pageSize;

  factory VolunteerEventPage.fromJson(Map<String, dynamic> json) =>
      VolunteerEventPage(
        items: [
          for (final e in _asMapList(json['items'])) VolunteerEvent.fromJson(e),
        ],
        total: _asInt(json['total']),
        page: _asInt(json['page']).clamp(1, 1 << 30),
        pageSize: _asInt(json['pageSize']),
      );
}

/// 活动详情：基础信息 + 材料 + 名单 + 状态计数。
class VolunteerEventDetail {
  const VolunteerEventDetail({
    required this.event,
    this.files = const [],
    this.applications = const VolunteerApplicationPage(
      items: [],
      total: 0,
      page: 1,
      pageSize: 0,
    ),
    this.counts = const {},
  });

  final VolunteerEvent event;
  final List<VolunteerFileItem> files;
  final VolunteerApplicationPage applications;
  final Map<String, int> counts;

  factory VolunteerEventDetail.fromJson(Map<String, dynamic> json) {
    final counts = <String, int>{};
    final rawCounts = json['counts'];
    if (rawCounts is Map) {
      for (final entry in rawCounts.entries) {
        counts[entry.key.toString()] = _asInt(entry.value);
      }
    }
    return VolunteerEventDetail(
      event: VolunteerEvent.fromJson(json),
      files: [
        for (final f in _asMapList(json['files']))
          VolunteerFileItem.fromJson(f),
      ],
      applications: VolunteerApplicationPage.fromJson(
        _asMap(json['applications']),
      ),
      counts: counts,
    );
  }
}

/// 批量操作的单条结果（提交/初审通过/退回）。
class VolunteerActionResult {
  const VolunteerActionResult({
    required this.id,
    required this.ok,
    this.status = '',
    this.error = '',
  });

  final String id;
  final bool ok;
  final String status;
  final String error;

  factory VolunteerActionResult.fromJson(Map<String, dynamic> json) =>
      VolunteerActionResult(
        id: _asString(json['id']),
        ok: _asBool(json['ok']),
        status: _asString(json['status']),
        error: _asString(json['error']),
      );
}
