import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/toolbox_service.dart';
import '../common/empty_state.dart';
import '../common/responsive_center.dart';
import 'widgets/command_card.dart';

class ToolboxCommandsPage extends StatefulWidget {
  const ToolboxCommandsPage({super.key});

  @override
  State<ToolboxCommandsPage> createState() => _ToolboxCommandsPageState();
}

class _ToolboxCommandsPageState extends State<ToolboxCommandsPage> {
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
    final commands = _searchQuery.isEmpty
        ? _toolboxService.getAllCommands()
        : _toolboxService.searchCommands(_searchQuery);

    return Scaffold(
      appBar: AppBar(
        title: const Text('排障维护命令'),
      ),
      body: ResponsiveCenter(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: '搜索排障命令（如 sfc, winsock, 蓝屏）...',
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
            Expanded(
              child: commands.isEmpty
                  ? const EmptyState(
                      icon: Icons.search_off_rounded,
                      title: '未找到相关排障命令',
                      subtitle: '尝试搜索常见词：sfc、dns、ip 或 修复。',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      itemCount: commands.length,
                      itemBuilder: (context, index) {
                        return CommandCard(cmd: commands[index]);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

