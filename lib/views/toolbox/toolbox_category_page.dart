import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/toolbox_item_model.dart';
import '../../services/toolbox_service.dart';
import '../common/empty_state.dart';
import '../common/responsive_center.dart';
import 'widgets/software_card.dart';

class ToolboxCategoryPage extends StatefulWidget {
  final ToolCategory category;

  const ToolboxCategoryPage({super.key, required this.category});

  @override
  State<ToolboxCategoryPage> createState() => _ToolboxCategoryPageState();
}

class _ToolboxCategoryPageState extends State<ToolboxCategoryPage> {
  final ToolboxService _toolboxService = ToolboxService();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allCategoryItems = _toolboxService.getItemsByCategory(widget.category);
    final items = _searchQuery.isEmpty
        ? allCategoryItems
        : allCategoryItems.where((item) {
            final q = _searchQuery.toLowerCase();
            return item.name.toLowerCase().contains(q) ||
                item.desc.toLowerCase().contains(q) ||
                item.tags.any((t) => t.toLowerCase().contains(q));
          }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.category.label),
      ),
      body: ResponsiveCenter(
        child: Column(
          children: [
            // 搜索框
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: '搜索此分类下的工具或标签...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            setState(() {
                              _searchController.clear();
                              _searchQuery = '';
                            });
                          },
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 0,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest,
                ),
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val;
                  });
                },
              ),
            ),

            // 软件列表
            Expanded(
              child: items.isEmpty
                  ? const EmptyState(
                      icon: Icons.search_off_rounded,
                      title: '未找到匹配软件',
                      subtitle: '尝试换个关键词搜索。',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        return SoftwareCard(item: items[index]);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

