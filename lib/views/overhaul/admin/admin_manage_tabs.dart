import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../../fy/fy.dart';
import '../../../models/overhaul/overhaul_directory.dart';
import '../../../services/overhaul_api_service.dart';

/// 打开本地文件（CSV 导出预览），失败仅返回 false 交由上层提示
Future<bool> openOverhaulFile(String path) async {
  try {
    final result = await OpenFilex.open(path);
    return result.type == ResultType.done;
  } catch (_) {
    return false;
  }
}

/// 统计 Tab：技术员接单量排行 + 志愿时长，支持 CSV 导出。
class AdminStatsTab extends StatefulWidget {
  const AdminStatsTab({super.key});

  @override
  State<AdminStatsTab> createState() => _AdminStatsTabState();
}

class _AdminStatsTabState extends State<AdminStatsTab> {
  final _api = OverhaulApiService();
  OverhaulTechStats? _stats;
  bool _loading = true;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _api.techStats();
    if (!mounted) return;
    setState(() {
      _stats = res.success ? res.data : null;
      _loading = false;
    });
    if (!res.success) {
      showFyToast(context, res.message ?? '统计加载失败', tone: FyTone.danger);
    }
  }

  Future<void> _exportCsv() async {
    final rows = _stats?.rows ?? const [];
    if (rows.isEmpty) {
      showFyToast(context, '没有可导出的统计数据', tone: FyTone.warn);
      return;
    }
    setState(() => _exporting = true);
    String esc(String text) => RegExp(r'[",\n\r]').hasMatch(text)
        ? '"${text.replaceAll('"', '""')}"'
        : text;
    try {
      final header = ['排名', 'ID', '技术员昵称', '校区', '手机号', '接单量', '志愿时长（h）'];
      final lines = <String>[
        header.join(','),
        ...rows.map(
          (r) => [
            '${r.rank}',
            '${r.id}',
            esc(r.nickname),
            esc(r.campus),
            esc(r.phone),
            '${r.orderCount}',
            esc(r.hours),
          ].join(','),
        ),
      ];
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/飞大修接单统计-${DateTime.now().toIso8601String().substring(0, 10)}.csv',
      );
      // UTF-8 BOM 保证 Excel 打开中文不乱码（必须经 utf8 编码，直接用
      // codeUnits 会把中文截断成坏字节）
      await file.writeAsBytes(
        [0xEF, 0xBB, 0xBF, ...utf8.encode(lines.join('\r\n'))],
      );
      if (!mounted) return;
      final opened = await openOverhaulFile(file.path);
      if (!mounted) return;
      showFyToast(
        context,
        opened ? '已导出：${file.path}' : 'CSV 已生成：${file.path}',
      );
    } catch (e) {
      if (mounted) {
        showFyToast(context, '导出失败：$e', tone: FyTone.danger);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final rows = _stats?.rows ?? const [];

    return FyBody(
      onRefresh: _load,
      children: [
        if (_loading && _stats == null)
          Column(
            children: [
              FySkeleton(height: 90),
              const SizedBox(height: 16),
              FySkeleton(height: 240),
            ],
          )
        else if (rows.isEmpty)
          FyEmpty(
            '暂无统计数据',
            subtitle: '下拉刷新或等活动结束后查看',
          )
        else ...[
          FySection(
            first: true,
            en: 'SUMMARY',
            cn: '汇总',
            children: [
              Row(
                children: [
                  Expanded(
                    child: FyStat('${_stats?.summaryTechnicians ?? 0}', '技术员'),
                  ),
                  Expanded(
                    child: FyStat('${_stats?.summaryOrders ?? 0}', '接单量'),
                  ),
                ],
              ),
            ],
          ),
          FySection(
            en: 'RANKING',
            cn: '接单排名',
            trailing: FyButton(
              '导出 CSV',
              kind: FyButtonKind.ghost,
              icon: Icons.download_rounded,
              busy: _exporting,
              onPressed: rows.isEmpty ? null : _exportCsv,
            ),
            children: [
              for (final r in rows)
                FyNumberedRow(
                  no: 'NO.${r.rank.toString().padLeft(2, '0')}',
                  title: r.nickname,
                  subtitle: r.campus.isEmpty ? '—' : r.campus,
                  accentNo: r.rank <= 3,
                  // 志愿时长沿用服务端口径（单数 × 2h）
                  trailing: FyMono(
                    '${r.orderCount} 单 · ${r.hours} h',
                    size: 12,
                    color: c.ink2,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 活动 Tab：创建 / 设当前 / 锁定 / 取消当前。
class AdminActivitiesTab extends StatefulWidget {
  const AdminActivitiesTab({super.key});

  @override
  State<AdminActivitiesTab> createState() => _AdminActivitiesTabState();
}

class _AdminActivitiesTabState extends State<AdminActivitiesTab> {
  final _api = OverhaulApiService();
  List<OverhaulActivity> _activities = [];
  bool _loading = true;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _api.activitiesList();
    if (!mounted) return;
    setState(() {
      _activities = res.success ? (res.data ?? const []) : _activities;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final nameController = TextEditingController();
    final dateController = TextEditingController();
    final locationController = TextEditingController();
    try {
      final created = await showFySheet<bool>(
        context,
        en: 'NEW ACTIVITY',
        title: '创建活动',
        children: [
          Builder(
            builder: (sheetContext) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FyField(
                  controller: nameController,
                  label: '活动名称 *',
                  hint: '如 2026 冬季大修',
                ),
                const SizedBox(height: 12),
                FyField(
                  controller: dateController,
                  label: '活动日期',
                  hint: '如 2026.11',
                ),
                const SizedBox(height: 12),
                FyField(controller: locationController, label: '地点'),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FyButton(
                        '取消',
                        kind: FyButtonKind.ghost,
                        onPressed: () =>
                            Navigator.of(sheetContext).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FyButton(
                        '创建',
                        onPressed: () =>
                            Navigator.of(sheetContext).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
      final name = nameController.text.trim();
      final date = dateController.text.trim();
      final location = locationController.text.trim();
      if (created != true || !mounted) return;
      if (name.isEmpty) {
        showFyToast(context, '活动名称不能为空', tone: FyTone.danger);
        return;
      }
      setState(() => _creating = true);
      try {
        final res = await _api.activityCreate({
          'name': name,
          if (date.isNotEmpty) 'activity_date': date,
          if (location.isNotEmpty) 'location': location,
        });
        if (!mounted) return;
        if (res.success) {
          showFyToast(context, '活动已创建');
          _load();
        } else {
          showFyToast(context, res.message ?? '创建失败', tone: FyTone.danger);
        }
      } finally {
        if (mounted) setState(() => _creating = false);
      }
    } finally {
      nameController.dispose();
      dateController.dispose();
      locationController.dispose();
    }
  }

  Future<void> _setCurrent(OverhaulActivity activity) async {
    final res = await _api.activitySetCurrent(activity.id);
    if (!mounted) return;
    if (res.success) {
      showFyToast(context, '已设为当前活动');
      _load();
    } else {
      showFyToast(context, res.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  Future<void> _clearCurrent() async {
    final ok = await showFyConfirm(
      context,
      en: 'ACTIVITY',
      title: '取消当前活动',
      body: '取消后接机开单入口将关闭，确定继续？',
      danger: true,
    );
    if (!ok) return;
    final res = await _api.activityClearCurrent();
    if (!mounted) return;
    if (res.success) {
      showFyToast(context, '已取消当前活动');
      _load();
    } else {
      showFyToast(context, res.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  Future<void> _toggleLock(OverhaulActivity activity) async {
    final locking = !activity.getIsLocked;
    final ok = await showFyConfirm(
      context,
      en: 'ACTIVITY',
      title: locking ? '锁定活动' : '解锁活动',
      body: locking
          ? '锁定「${activity.name}」后将关闭接机开单入口，且不能被其它活动切换，确定锁定？'
          : '解锁「${activity.name}」后将恢复开单与切换能力。',
      danger: locking,
    );
    if (!ok) return;
    final res = await _api.activitySetLock(activity.id, locking);
    if (!mounted) return;
    if (res.success) {
      showFyToast(context, locking ? '已锁定' : '已解锁');
      _load();
    } else {
      showFyToast(context, res.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyBody(
      onRefresh: _load,
      children: [
        if (_loading && _activities.isEmpty)
          Column(
            children: [
              FySkeleton(height: 110),
              const SizedBox(height: 10),
              FySkeleton(height: 110),
            ],
          )
        else
          FySection(
            first: true,
            en: 'ACTIVITIES',
            cn: '活动列表',
            trailing: FyButton(
              '创建活动',
              icon: Icons.add_rounded,
              busy: _creating,
              onPressed: _creating ? null : _create,
            ),
            children: _activities.isEmpty
                ? [
                    FyEmpty('暂无活动', subtitle: '创建一个活动后即可接机开单'),
                  ]
                : [
                    for (final activity in _activities)
                      _activityCard(activity, c),
                  ],
          ),
      ],
    );
  }

  Widget _activityCard(OverhaulActivity activity, FyColors c) {
    final isCurrent = activity.getIsCurrent;
    final locked = activity.getIsLocked;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FyPanel(
        padding: const EdgeInsets.all(14),
        accentEdge: isCurrent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    activity.name,
                    style: FyType.text(15, weight: 700, color: c.ink),
                  ),
                ),
                if (isCurrent) const FyTag('当前', tone: FyTone.accent),
                if (locked) ...[
                  const SizedBox(width: 6),
                  const FyTag('已锁定', tone: FyTone.danger),
                ],
              ],
            ),
            const SizedBox(height: 4),
            FyMono(
              [
                if (activity.activityDate.isNotEmpty) activity.activityDate,
                if (activity.location.isNotEmpty) activity.location,
                '${activity.orderCount} 单',
              ].join(' / '),
              size: 11,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: isCurrent
                      ? FyButton(
                          '取消当前',
                          kind: FyButtonKind.danger,
                          onPressed: _clearCurrent,
                        )
                      : FyButton(
                          '设为当前',
                          kind: FyButtonKind.ghost,
                          onPressed: () => _setCurrent(activity),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FyButton(
                    locked ? '解锁' : '锁定',
                    kind: FyButtonKind.ghost,
                    onPressed: () => _toggleLock(activity),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 值班码 Tab：生成 / 禁用。
class AdminShiftCodesTab extends StatefulWidget {
  const AdminShiftCodesTab({super.key});

  @override
  State<AdminShiftCodesTab> createState() => _AdminShiftCodesTabState();
}

class _AdminShiftCodesTabState extends State<AdminShiftCodesTab> {
  final _api = OverhaulApiService();
  List<OverhaulShiftCode> _codes = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _api.shiftCodesList();
    if (!mounted) return;
    setState(() {
      _codes = res.success ? (res.data ?? const []) : _codes;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final codeController = TextEditingController();
    final labelController = TextEditingController();
    try {
      final created = await showFySheet<bool>(
        context,
        en: 'SHIFT CODE',
        title: '生成值班码',
        children: [
          Builder(
            builder: (sheetContext) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FyField(controller: codeController, label: '值班码 *'),
                const SizedBox(height: 12),
                FyField(
                  controller: labelController,
                  label: '备注',
                  hint: '如：11.15 上午 1号位',
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FyButton(
                        '取消',
                        kind: FyButtonKind.ghost,
                        onPressed: () =>
                            Navigator.of(sheetContext).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FyButton(
                        '生成',
                        onPressed: () =>
                            Navigator.of(sheetContext).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
      final code = codeController.text.trim();
      final label = labelController.text.trim();
      if (created != true || !mounted) return;
      if (code.isEmpty) {
        showFyToast(context, '值班码不能为空', tone: FyTone.danger);
        return;
      }
      final res = await _api.shiftCodeCreate({
        'code': code,
        if (label.isNotEmpty) 'label': label,
      });
      if (!mounted) return;
      if (res.success) {
        showFyToast(context, '值班码已生成');
        _load();
      } else {
        showFyToast(context, res.message ?? '生成失败', tone: FyTone.danger);
      }
    } finally {
      codeController.dispose();
      labelController.dispose();
    }
  }

  Future<void> _disable(OverhaulShiftCode code) async {
    final ok = await showFyConfirm(
      context,
      en: 'SHIFT CODE',
      title: '禁用值班码',
      body: '禁用后「${code.code}」将无法登录，确定禁用？',
      danger: true,
    );
    if (!ok) return;
    final res = await _api.shiftCodeDisable(code.id);
    if (!mounted) return;
    if (res.success) {
      showFyToast(context, '已禁用');
      _load();
    } else {
      showFyToast(context, res.message ?? '操作失败', tone: FyTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    return FyBody(
      onRefresh: _load,
      children: [
        if (_loading && _codes.isEmpty)
          Column(
            children: [
              FySkeleton(height: 64),
              const SizedBox(height: 10),
              FySkeleton(height: 64),
            ],
          )
        else
          FySection(
            first: true,
            en: 'SHIFT CODES',
            cn: '值班码',
            trailing: FyButton(
              '生成值班码',
              icon: Icons.add_rounded,
              onPressed: _create,
            ),
            children: _codes.isEmpty
                ? [FyEmpty('暂无值班码')]
                : [for (final code in _codes) _codeRow(code, c)],
          ),
      ],
    );
  }

  Widget _codeRow(OverhaulShiftCode code, FyColors c) {
    final disabled = code.getDisabled;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.rule)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FyMono(
                  code.code,
                  size: 15,
                  weight: 600,
                  color: disabled ? c.gray : c.ink,
                ),
                const SizedBox(height: 2),
                FyMono(
                  [
                    if (code.label.isNotEmpty) code.label,
                    code.createdAt,
                  ].join(' / '),
                  size: 11,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (disabled)
            const FyTag('已禁用', tone: FyTone.neutral)
          else
            FyButton(
              '禁用',
              kind: FyButtonKind.danger,
              onPressed: () => _disable(code),
            ),
        ],
      ),
    );
  }
}

/// 技术员管理 Tab：列表 / 新增 / 生成绑定码 / 从云上飞扬用户导入。
class AdminTechniciansTab extends StatefulWidget {
  const AdminTechniciansTab({super.key});

  @override
  State<AdminTechniciansTab> createState() => _AdminTechniciansTabState();
}

class _AdminTechniciansTabState extends State<AdminTechniciansTab> {
  final _api = OverhaulApiService();
  final _searchController = TextEditingController();
  List<OverhaulTechnician> _technicians = [];
  bool _loading = true;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _api.techniciansList();
    if (!mounted) return;
    setState(() {
      _technicians = res.success ? (res.data ?? const []) : _technicians;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final campusController = TextEditingController();
    try {
      final created = await showFySheet<bool>(
        context,
        en: 'NEW TECHNICIAN',
        title: '新增技术员',
        children: [
          Builder(
            builder: (sheetContext) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FyField(controller: nameController, label: '昵称 *'),
                const SizedBox(height: 12),
                FyField(
                  controller: phoneController,
                  label: '手机号',
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 12),
                FyField(
                  controller: campusController,
                  label: '校区',
                  hint: '江安 / 望江',
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FyButton(
                        '取消',
                        kind: FyButtonKind.ghost,
                        onPressed: () =>
                            Navigator.of(sheetContext).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FyButton(
                        '新增',
                        onPressed: () =>
                            Navigator.of(sheetContext).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
      final name = nameController.text.trim();
      final phone = phoneController.text.trim();
      final campus = campusController.text.trim();
      if (created != true || !mounted) return;
      if (name.isEmpty) {
        showFyToast(context, '昵称不能为空', tone: FyTone.danger);
        return;
      }
      final res = await _api.technicianCreate({
        'display_name': name,
        if (phone.isNotEmpty) 'phone': phone,
        if (campus.isNotEmpty) 'campus': campus,
      });
      if (!mounted) return;
      if (res.success) {
        showFyToast(context, '技术员已新增');
        _load();
      } else {
        showFyToast(context, res.message ?? '新增失败', tone: FyTone.danger);
      }
    } finally {
      nameController.dispose();
      phoneController.dispose();
      campusController.dispose();
    }
  }

  Future<void> _bindToken(OverhaulTechnician tech) async {
    final res = await _api.technicianBindToken(tech.id);
    if (!mounted) return;
    final token = res.data?['bind_token']?.toString() ?? '';
    if (!res.success || token.isEmpty) {
      showFyToast(context, res.message ?? '生成绑定码失败', tone: FyTone.danger);
      return;
    }
    await showFySheet<void>(
      context,
      en: 'BIND TOKEN',
      title: '${tech.displayName} 的绑定码',
      children: [
        Builder(
          builder: (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: SelectableText(
                  token,
                  textAlign: TextAlign.center,
                  style: FyType.mono(
                    24,
                    weight: 600,
                    spacing: 3,
                    color: FyColors.of(context).accentInk,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '让技术员在技术员入口使用「绑定码绑定」完成自助绑定',
                textAlign: TextAlign.center,
                style: FyType.text(
                  13,
                  color: FyColors.of(context).dim,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              FyButton(
                '关闭',
                kind: FyButtonKind.ghost,
                expand: true,
                onPressed: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _importFyUsers() async {
    final ok = await showFyConfirm(
      context,
      en: 'IMPORT',
      title: '从云上飞扬导入',
      body: '将云上飞扬用户表中符合技术员条件的用户导入大修系统，已存在的自动跳过，继续？',
    );
    if (!ok) return;
    setState(() => _importing = true);
    try {
      final res = await _api.importFyUsers();
      if (!mounted) return;
      if (res.success) {
        final imported = res.data?['imported_count'];
        final skipped = res.data?['skipped_count'];
        showFyToast(context, '导入 ${imported ?? 0} 人，跳过 ${skipped ?? 0} 人');
        _load();
      } else {
        showFyToast(context, res.message ?? '导入失败', tone: FyTone.danger);
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FyColors.of(context);
    final query = _searchController.text.trim();
    final filtered = query.isEmpty
        ? _technicians
        : _technicians
            .where(
              (t) =>
                  t.displayName.contains(query) ||
                  t.phone.contains(query) ||
                  t.campus.contains(query),
            )
            .toList();

    return FyBody(
      onRefresh: _load,
      children: [
        if (_loading && _technicians.isEmpty)
          Column(
            children: [
              FySkeleton(height: 64),
              const SizedBox(height: 10),
              FySkeleton(height: 64),
            ],
          )
        else ...[
          FySearchField(
            controller: _searchController,
            hint: '搜索技术员',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FyButton(
                  '新增技术员',
                  icon: Icons.person_add_alt,
                  onPressed: _create,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FyButton(
                  '从云上飞扬导入',
                  kind: FyButtonKind.ghost,
                  busy: _importing,
                  onPressed: _importing ? null : _importFyUsers,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FySection(
            first: true,
            en: 'ROSTER',
            cn: '技术员名册',
            children: filtered.isEmpty
                ? [FyEmpty('没有匹配的技术员')]
                : [for (final tech in filtered) _techRow(tech, c)],
          ),
        ],
      ],
    );
  }

  Widget _techRow(OverhaulTechnician tech, FyColors c) {
    final initial = tech.displayName.isNotEmpty
        ? tech.displayName.characters.first
        : '?';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.rule)),
      ),
      child: Row(
        children: [
          // 名册小块：直角细线框 + 首字（不用圆形头像）
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.panel2,
              border: Border.all(color: c.rule),
            ),
            child: Text(
              initial,
              style: FyType.disp(16, weight: 700, color: c.accentInk),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tech.displayName,
                  style: FyType.text(14, weight: 600, color: c.ink),
                ),
                const SizedBox(height: 2),
                FyMono(
                  [
                    if (tech.campus.isNotEmpty) tech.campus,
                    if (tech.phone.isNotEmpty) tech.phone,
                  ].join(' / '),
                  size: 11,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FyButton(
            '绑定码',
            kind: FyButtonKind.ghost,
            onPressed: () => _bindToken(tech),
          ),
        ],
      ),
    );
  }
}
