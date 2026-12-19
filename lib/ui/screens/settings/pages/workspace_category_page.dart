import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../providers/task_provider.dart';
import '../../../../providers/team_provider.dart';
import '../../../widgets/team/team_settings_modal.dart';
import '../../../widgets/common/app_background.dart';
import '../../../widgets/common/workspace_category_dialogs.dart';

class WorkspaceCategoryPage extends StatefulWidget {
  const WorkspaceCategoryPage({super.key});

  @override
  State<WorkspaceCategoryPage> createState() => _WorkspaceCategoryPageState();
}

class _WorkspaceCategoryPageState extends State<WorkspaceCategoryPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final team = context.read<TeamProvider>();
      if (!team.isLoading) team.fetchTeamWorkspaces();
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final team = context.watch<TeamProvider>();
    final isEn = tp.isEnglish;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            isEn ? 'Workspaces & Categories' : 'Không gian và nhóm việc',
          ),
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
            14,
            10,
            14,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            // 1. Workspaces Card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.workspaces_outlined,
                        size: 19,
                        color: palette.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isEn
                              ? 'Personal workspaces (${tp.workspaces.length})'
                              : 'Không gian làm việc cá nhân (${tp.workspaces.length})',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 32,
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => showCreateWorkspaceDialog(
                            context,
                            autoSelect: false,
                          ),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: Text(
                            isEn ? 'Add' : 'Thêm',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...tp.workspaces.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final w = entry.value;
                    return Column(
                      children: [
                        if (idx > 0)
                          Divider(
                            height: 1,
                            color: palette.glassBorder.withValues(alpha: 0.5),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppStrings.of(context)
                                          .builtInWorkspaceName(w.name),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      w.aiAllowed
                                          ? (isEn
                                                ? 'AI access allowed'
                                                : 'AI được phép truy cập')
                                          : (isEn ? 'AI locked' : 'Đã khóa AI'),
                                      style: TextStyle(
                                        color: w.aiAllowed
                                            ? palette.textSecondary
                                            : palette.warning,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 34,
                                  minHeight: 34,
                                ),
                                tooltip: isEn ? 'Rename' : 'Đổi tên',
                                icon: Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: palette.textSecondary,
                                ),
                                onPressed: w.id == null
                                    ? null
                                    : () =>
                                          showRenameWorkspaceDialog(context, w),
                              ),
                              if (tp.workspaces.length > 1)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  tooltip: isEn ? 'Delete' : 'Xóa',
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: palette.danger,
                                    size: 18,
                                  ),
                                  onPressed: w.id == null
                                      ? null
                                      : () => confirmDeleteWorkspaceDialog(
                                          context,
                                          w,
                                        ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }),
                ],
              ),
            ),

            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.groups_outlined,
                        size: 19,
                        color: palette.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isEn
                              ? 'Team workspaces (${team.teamWorkspaces.length})'
                              : 'Không gian làm việc đội nhóm (${team.teamWorkspaces.length})',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (team.isLoading)
                    const LinearProgressIndicator()
                  else if (team.errorMessage != null)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.errorText(team.errorMessage!),
                            style: TextStyle(
                              color: palette.danger,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: isEn ? 'Retry' : 'Thử lại',
                          onPressed: () => team.fetchTeamWorkspaces(),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                        ),
                      ],
                    )
                  else if (team.teamWorkspaces.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        isEn
                            ? 'No team workspaces yet.'
                            : 'Chưa có không gian đội nhóm nào.',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ...team.teamWorkspaces.asMap().entries.map((entry) {
                    final w = entry.value;
                    final role = switch (w.myRole) {
                      'OWNER' => isEn ? 'Owner' : 'Trưởng nhóm',
                      'ADMIN' => isEn ? 'Vice Leader' : 'Phó nhóm',
                      _ => isEn ? 'Member' : 'Thành viên',
                    };
                    return Column(
                      children: [
                        if (entry.key > 0)
                          Divider(
                            height: 1,
                            color: palette.glassBorder.withValues(alpha: 0.5),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppStrings.of(context)
                                          .builtInWorkspaceName(w.name),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      '${w.projectKey} · $role · ${w.memberCount} ${isEn ? (w.memberCount == 1 ? "member" : "members") : "thành viên"}',
                                      style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 34,
                                  minHeight: 34,
                                ),
                                tooltip: isEn
                                    ? 'Team settings'
                                    : 'Cài đặt nhóm',
                                icon: Icon(
                                  w.myRole == 'OWNER' || w.myRole == 'ADMIN'
                                      ? Icons.edit_outlined
                                      : Icons.info_outline_rounded,
                                  size: 18,
                                  color: palette.textSecondary,
                                ),
                                onPressed: () => showTeamSettingsModal(
                                  context,
                                  workspace: w,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // 2. Categories Card
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.sell_outlined,
                        size: 19,
                        color: palette.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isEn
                              ? 'Categories (Personal) (${tp.categories.length})'
                              : 'Nhóm phân loại (Cá nhân) (${tp.categories.length})',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 32,
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () =>
                              showCreateOrEditCategoryDialog(context),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: Text(
                            isEn ? 'Add' : 'Thêm',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (tp.categories.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        isEn
                            ? 'No categories yet.'
                            : 'Chưa có nhóm phân loại nào.',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    )
                  else
                    ...tp.categories.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final c = entry.value;
                      final catColor = AppTheme.parseHexColor(c.colorCode);
                      return Column(
                        children: [
                          if (idx > 0)
                            Divider(
                              height: 1,
                              color: palette.glassBorder.withValues(alpha: 0.5),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: catColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    AppStrings.of(context)
                                        .builtInCategoryName(c.name),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  tooltip: isEn ? 'Edit category' : 'Sửa nhóm',
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: palette.textSecondary,
                                  ),
                                  onPressed: c.id == null
                                      ? null
                                      : () => showCreateOrEditCategoryDialog(
                                          context,
                                          category: c,
                                        ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  tooltip: isEn
                                      ? 'Delete category'
                                      : 'Xóa nhóm',
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: palette.danger,
                                    size: 18,
                                  ),
                                  onPressed: c.id == null
                                      ? null
                                      : () => confirmDeleteCategoryDialog(
                                          context,
                                          c,
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
