import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/task_rules.dart';
import '../../../data/models/workspace_models.dart';
import '../../../providers/task_provider.dart';
import 'app_animations.dart';

const List<({String hex, String label})> kPresetCategoryColors = [
  (hex: '#426C67', label: 'Xanh Sage'),
  (hex: '#527CA0', label: 'Xanh Slate'),
  (hex: '#74678D', label: 'Tím Mận trầm'),
  (hex: '#4F806B', label: 'Rừng thông'),
  (hex: '#A47743', label: 'Nâu Hổ phách'),
  (hex: '#3B82F6', label: 'Xanh dương'),
  (hex: '#10B981', label: 'Xanh ngọc'),
  (hex: '#EF4444', label: 'Đỏ khẩn cấp'),
];

const _categoryColorNamesEn = {
  '#426C67': 'Sage green',
  '#527CA0': 'Slate blue',
  '#74678D': 'Muted plum',
  '#4F806B': 'Pine green',
  '#A47743': 'Amber brown',
  '#3B82F6': 'Blue',
  '#10B981': 'Jade green',
  '#EF4444': 'Urgent red',
};

/// Hộp thoại tạo nhanh Không gian làm việc mới (đồng bộ chuẩn Web Sidebar).
Future<WorkspaceModel?> showCreateWorkspaceDialog(
  BuildContext context, {
  bool autoSelect = true,
}) async {
  final ctrl = TextEditingController();
  String Function(BuildContext)? errText;
  bool busy = false;

  final created = await showSmoothDialog<WorkspaceModel>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.create_new_folder_outlined,
              color: ctx.palette.primary,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                ctx.tr('Thêm không gian mới', 'New workspace'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 100,
          textInputAction: TextInputAction.done,
          onChanged: (_) {
            if (errText != null) setDlg(() => errText = null);
          },
          decoration: InputDecoration(
            labelText: ctx.tr('Tên không gian làm việc *', 'Workspace name *'),
            hintText: ctx.tr(
              'VD: Đồ án tốt nghiệp, Cá nhân, Công ty...',
              'e.g. Thesis, Personal, Company...',
            ),
            errorText: errText?.call(ctx),
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(ctx),
            child: Text(ctx.tr('Hủy', 'Cancel')),
          ),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final err = validateCategoryOrWorkspaceNameRule(
                      ctrl.text,
                      label: 'Tên không gian làm việc',
                    );
                    if (err != null) {
                      final english = ctrl.text.trim().isEmpty
                          ? 'Workspace name cannot be empty.'
                          : 'Workspace name cannot exceed 100 characters.';
                      setDlg(
                        () =>
                            errText = (localeContext) =>
                                localeContext.tr(err, english),
                      );
                      return;
                    }
                    setDlg(() {
                      busy = true;
                      errText = null;
                    });
                    try {
                      final tp = context.read<TaskProvider>();
                      final ws = await tp.createWorkspace(ctrl.text.trim());
                      if (autoSelect && ws.id != null) {
                        tp.selectWorkspace(ws.id);
                      }
                      if (ctx.mounted) Navigator.pop(ctx, ws);
                    } catch (e) {
                      if (ctx.mounted) {
                        setDlg(() {
                          busy = false;
                          final error = ApiErrorParser.parse(e);
                          errText = (localeContext) =>
                              localeContext.errorText(error);
                        });
                      }
                    }
                  },
            icon: busy
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ctx.palette.onPrimary,
                    ),
                  )
                : const Icon(Icons.add_rounded, size: 18),
            label: Text(ctx.tr('Thêm không gian', 'Create workspace')),
          ),
        ],
      ),
    ),
  );

  disposeAfterDialogTransition([ctrl]);

  if (created != null && context.mounted) {
    showValidationSnackBar(
      context,
      context.tr(
        'Đã tạo không gian làm việc "${created.name}".',
        'Created workspace "${created.name}".',
      ),
      isError: false,
    );
  }
  return created;
}

/// Hộp thoại đổi tên Không gian làm việc.
Future<bool> showRenameWorkspaceDialog(
  BuildContext context,
  WorkspaceModel ws,
) async {
  if (ws.id == null) return false;
  final ctrl = TextEditingController(text: ws.name);
  String Function(BuildContext)? errText;
  bool busy = false;

  final ok = await showSmoothDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        title: Text(
          ctx.tr('Đổi tên không gian', 'Rename workspace'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 100,
          onChanged: (_) {
            if (errText != null) setDlg(() => errText = null);
          },
          decoration: InputDecoration(
            labelText: ctx.tr('Tên không gian *', 'Workspace name *'),
            errorText: errText?.call(ctx),
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    final err = validateCategoryOrWorkspaceNameRule(
                      ctrl.text,
                      label: 'Tên không gian',
                    );
                    if (err != null) {
                      final english = ctrl.text.trim().isEmpty
                          ? 'Workspace name cannot be empty.'
                          : 'Workspace name cannot exceed 100 characters.';
                      setDlg(
                        () =>
                            errText = (localeContext) =>
                                localeContext.tr(err, english),
                      );
                      return;
                    }
                    setDlg(() {
                      busy = true;
                      errText = null;
                    });
                    try {
                      await context.read<TaskProvider>().renameWorkspace(
                        ws.id!,
                        ctrl.text.trim(),
                      );
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      if (ctx.mounted) {
                        setDlg(() {
                          busy = false;
                          final error = ApiErrorParser.parse(e);
                          errText = (localeContext) =>
                              localeContext.errorText(error);
                        });
                      }
                    }
                  },
            child: Text(ctx.tr('Lưu', 'Save')),
          ),
        ],
      ),
    ),
  );

  final updatedName = ctrl.text.trim();
  disposeAfterDialogTransition([ctrl]);

  if (ok == true && context.mounted) {
    showValidationSnackBar(
      context,
      context.tr(
        'Đã cập nhật tên không gian thành "$updatedName".',
        'Renamed workspace to "$updatedName".',
      ),
      isError: false,
    );
    return true;
  }
  return false;
}

/// Hộp thoại xác nhận xóa Không gian làm việc.
Future<bool> confirmDeleteWorkspaceDialog(
  BuildContext context,
  WorkspaceModel ws,
) async {
  if (ws.id == null) return false;
  String Function(BuildContext)? errText;
  bool busy = false;

  final ok = await showSmoothDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        title: Text(
          ctx.tr('Xóa không gian làm việc', 'Delete workspace'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ctx.tr(
                'Bạn có chắc chắn muốn xóa không gian "${ws.name}" không?',
                'Are you sure you want to delete workspace "${ws.name}"?',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              ctx.tr(
                'Lưu ý: Không thể xóa không gian nếu đang có công việc thuộc không gian này.',
                'Note: Cannot delete a workspace that still contains tasks.',
              ),
              style: TextStyle(color: ctx.palette.textSecondary, fontSize: 12),
            ),
            if (errText != null) ...[
              const SizedBox(height: 10),
              Text(
                errText!.call(ctx),
                style: TextStyle(
                  color: ctx.palette.danger,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerFill,
              foregroundColor: Colors.white,
            ),
            onPressed: busy
                ? null
                : () async {
                    setDlg(() {
                      busy = true;
                      errText = null;
                    });
                    try {
                      await context.read<TaskProvider>().deleteWorkspace(
                        ws.id!,
                      );
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      if (ctx.mounted) {
                        setDlg(() {
                          busy = false;
                          final error = ApiErrorParser.parse(e);
                          errText = (localeContext) =>
                              localeContext.errorText(error);
                        });
                      }
                    }
                  },
            child: Text(ctx.tr('Xóa không gian', 'Delete workspace')),
          ),
        ],
      ),
    ),
  );

  if (ok == true && context.mounted) {
    showValidationSnackBar(
      context,
      context.tr(
        'Đã xóa không gian "${ws.name}".',
        'Deleted workspace "${ws.name}".',
      ),
      isError: false,
    );
    return true;
  }
  return false;
}

/// BottomSheet chọn & quản lý Không gian cá nhân với tên hiển thị đầy đủ,
/// cho phép thêm mới, sửa tên và xóa trực tiếp giống hệt bản Web.
Future<void> showWorkspacePickerSheet(
  BuildContext context, {
  bool allowAllOption = false,
  String? allLabel,
  int? currentWorkspaceId,
  ValueChanged<int?>? onSelected,
}) async {
  await showSmoothBottomSheet<void>(
    context: context,
    builder: (ctx) {
      final palette = ctx.palette;
      final tp = ctx.watch<TaskProvider>();
      final effectiveAllLabel =
          allLabel ?? ctx.tr('Không gian làm việc 1', 'Workspace 1');
      final activeId = onSelected != null
          ? currentWorkspaceId
          : tp.selectedWorkspaceId;
      final media = MediaQuery.of(ctx);
      final bottomInset = media.viewInsets.bottom + media.padding.bottom;

      void selectId(int? id) {
        if (onSelected != null) {
          onSelected(id);
        } else {
          tp.selectWorkspace(id);
        }
        Navigator.of(ctx).pop();
      }

      return Container(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.78),
        decoration: BoxDecoration(
          color: palette.glassSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: palette.glassBorder),
        ),
        padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.glassBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    ctx.tr('Không gian làm việc', 'Workspaces'),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ),
                SizedBox(
                  height: 36,
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: palette.primary.withValues(alpha: 0.14),
                      foregroundColor: palette.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () async {
                      final created = await showCreateWorkspaceDialog(
                        context,
                        autoSelect: onSelected == null,
                      );
                      if (created?.id != null && ctx.mounted) {
                        if (onSelected != null) {
                          onSelected(created!.id);
                        }
                        Navigator.of(ctx).pop();
                      }
                    },
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: Text(
                      ctx.tr('Thêm mới', 'New'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  if (allowAllOption)
                    _buildWorkspaceOptionTile(
                      palette: palette,
                      title: effectiveAllLabel,
                      subtitle: ctx.tr(
                        'Hiển thị công việc từ mọi không gian cá nhân',
                        'Show tasks across all personal workspaces',
                      ),
                      icon: Icons.layers_outlined,
                      selected: activeId == null,
                      onTap: () => selectId(null),
                    ),
                  ...tp.workspaces.map((w) {
                    final selected = activeId == w.id;
                    final count = tp.taskCountForWorkspace(w.id);
                    return _buildWorkspaceOptionTile(
                      palette: palette,
                      title: AppStrings.of(ctx).builtInWorkspaceName(w.name),
                      subtitle: ctx.tr(
                        '$count công việc · ${w.aiAllowed ? 'Cho phép AI' : 'Đã khóa AI'}',
                        '$count ${count == 1 ? 'task' : 'tasks'} · ${w.aiAllowed ? 'AI allowed' : 'AI locked'}',
                      ),
                      icon: Icons.folder_outlined,
                      selected: selected,
                      onTap: () => selectId(w.id),
                      trailingActions: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: ctx.tr(
                              'Đổi tên "${w.name}"',
                              'Rename "${w.name}"',
                            ),
                            onPressed: () =>
                                showRenameWorkspaceDialog(context, w),
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: palette.textSecondary,
                            ),
                          ),
                          if (tp.workspaces.length > 1)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: ctx.tr(
                                'Xóa "${w.name}"',
                                'Delete "${w.name}"',
                              ),
                              onPressed: () =>
                                  confirmDeleteWorkspaceDialog(context, w),
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: palette.danger,
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () async {
                final created = await showCreateWorkspaceDialog(
                  context,
                  autoSelect: onSelected == null,
                );
                if (created?.id != null && ctx.mounted) {
                  if (onSelected != null) {
                    onSelected(created!.id);
                  }
                  Navigator.of(ctx).pop();
                }
              },
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: Text(
                ctx.tr('Thêm không gian làm việc mới', 'Add new workspace'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    },
  );
}

Widget _buildWorkspaceOptionTile({
  required SmartTaskPalette palette,
  required String title,
  required String subtitle,
  required IconData icon,
  required bool selected,
  required VoidCallback onTap,
  Widget? trailingActions,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: selected
          ? palette.primary.withValues(alpha: 0.14)
          : palette.bgMid.withValues(alpha: 0.55),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected
              ? palette.primary.withValues(alpha: 0.7)
              : palette.glassBorder,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: selected
                      ? palette.primary
                      : palette.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  selected ? Icons.check_rounded : icon,
                  size: 18,
                  color: selected ? palette.onPrimary : palette.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              ?trailingActions,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Ô chọn Không gian làm việc theo chuẩn Material Outlined floating-label (giống thiết kế Panel trái & Form công việc).
/// Không có mục "Tất cả không gian" để tránh xung đột phân loại & lịch trình.
class WorkspaceSelectorBar extends StatelessWidget {
  final ValueChanged<int?>? onWorkspaceChanged;
  final int? selectedWorkspaceId;
  final String? label;
  final bool readOnly;
  final Widget? trailing;

  const WorkspaceSelectorBar({
    super.key,
    this.onWorkspaceChanged,
    this.selectedWorkspaceId,
    this.label,
    this.readOnly = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final effectiveId =
        selectedWorkspaceId ??
        tp.selectedWorkspaceId ??
        tp.resolveTargetWorkspaceId();
    final selectedWs =
        tp.findWorkspaceById(effectiveId) ?? tp.workspaces.firstOrNull;
    final displayTitle =
        selectedWs?.name ?? context.tr('Không gian làm việc 1', 'Workspace 1');
    final effectiveLabel =
        label ?? context.tr('Không gian làm việc', 'Workspace');

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: TapScaleEffect(
              pressedScale: readOnly ? 1.0 : 0.99,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: readOnly
                    ? null
                    : () => showWorkspacePickerSheet(
                        context,
                        allowAllOption: false,
                        currentWorkspaceId: selectedWs?.id,
                        onSelected: (id) {
                          if (selectedWorkspaceId == null) {
                            tp.selectWorkspace(id);
                          }
                          onWorkspaceChanged?.call(id);
                        },
                      ),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: effectiveLabel,
                    labelStyle: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    filled: true,
                    fillColor: palette.bgMid.withValues(alpha: 0.35),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: palette.glassBorder.withValues(alpha: 0.9),
                      ),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: palette.glassBorder.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          layoutBuilder: (currentChild, previousChildren) =>
                              Stack(
                                alignment: Alignment.centerLeft,
                                children: [...previousChildren, ?currentChild],
                              ),
                          child: Text(
                            displayTitle,
                            key: ValueKey<String>(displayTitle),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                      if (!readOnly)
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 19,
                          color: palette.textSecondary,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

/// Hộp thoại Thêm mới hoặc Chỉnh sửa Nhóm phân loại / Danh mục công việc (chuẩn Web CategoryModal).
Future<CategoryModel?> showCreateOrEditCategoryDialog(
  BuildContext context, {
  CategoryModel? category,
  int? workspaceId,
}) async {
  final isEdit = category?.id != null;
  final ctrl = TextEditingController(text: category?.name ?? '');
  var colorHex = category?.colorCode ?? '#426C67';
  String Function(BuildContext)? errText;
  bool busy = false;

  final saved = await showSmoothDialog<CategoryModel>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        title: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: AppTheme.parseHexColor(colorHex),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.sell_outlined,
                color: SmartTaskPalette.onColor(
                  AppTheme.parseHexColor(colorHex),
                ),
                size: 15,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isEdit
                    ? ctx.tr('Chỉnh sửa nhóm phân loại', 'Edit category')
                    : ctx.tr('Thêm nhóm phân loại mới', 'New category'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                maxLength: 100,
                onChanged: (_) {
                  if (errText != null) setDlg(() => errText = null);
                },
                decoration: InputDecoration(
                  labelText: ctx.tr('Tên nhóm công việc *', 'Category name *'),
                  hintText: ctx.tr(
                    'VD: Học tập, Đồ án, Thể thao, Gia đình...',
                    'e.g. Study, Project, Sports, Family...',
                  ),
                  errorText: errText?.call(ctx),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                ctx.tr('Chọn màu nhận diện', 'Pick accent color'),
                style: TextStyle(
                  color: ctx.palette.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: kPresetCategoryColors.map((item) {
                  final active =
                      colorHex.toUpperCase() == item.hex.toUpperCase();
                  final parsed = AppTheme.parseHexColor(item.hex);
                  return Tooltip(
                    message: ctx.isEn
                        ? _categoryColorNamesEn[item.hex]!
                        : item.label,
                    child: GestureDetector(
                      onTap: () => setDlg(() => colorHex = item.hex),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: parsed,
                          shape: BoxShape.circle,
                          border: active
                              ? Border.all(
                                  color: ctx.palette.textPrimary,
                                  width: 2.2,
                                )
                              : null,
                        ),
                        child: active
                            ? Icon(
                                Icons.check_rounded,
                                size: 17,
                                color: SmartTaskPalette.onColor(parsed),
                              )
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(ctx),
            child: Text(ctx.tr('Hủy', 'Cancel')),
          ),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final err = validateCategoryOrWorkspaceNameRule(
                      ctrl.text,
                      label: 'Tên nhóm công việc',
                    );
                    if (err != null) {
                      final english = ctrl.text.trim().isEmpty
                          ? 'Category name cannot be empty.'
                          : 'Category name cannot exceed 100 characters.';
                      setDlg(
                        () =>
                            errText = (localeContext) =>
                                localeContext.tr(err, english),
                      );
                      return;
                    }
                    setDlg(() {
                      busy = true;
                      errText = null;
                    });
                    try {
                      final tp = context.read<TaskProvider>();
                      final model = CategoryModel(
                        id: category?.id,
                        workspaceId:
                            workspaceId ??
                            category?.workspaceId ??
                            tp.selectedWorkspaceId,
                        name: ctrl.text.trim(),
                        colorCode: colorHex,
                      );
                      CategoryModel result;
                      if (isEdit) {
                        await tp.updateCategory(category!.id!, model);
                        result = model;
                      } else {
                        result = await tp.createCategory(model);
                      }
                      if (ctx.mounted) Navigator.pop(ctx, result);
                    } catch (e) {
                      if (ctx.mounted) {
                        setDlg(() {
                          busy = false;
                          final error = ApiErrorParser.parse(e);
                          errText = (localeContext) =>
                              localeContext.errorText(error);
                        });
                      }
                    }
                  },
            icon: Icon(
              isEdit ? Icons.check_rounded : Icons.add_rounded,
              size: 18,
            ),
            label: Text(
              isEdit
                  ? ctx.tr('Lưu thay đổi', 'Save changes')
                  : ctx.tr('Tạo nhóm', 'Create'),
            ),
          ),
        ],
      ),
    ),
  );

  disposeAfterDialogTransition([ctrl]);

  if (saved != null && context.mounted) {
    showValidationSnackBar(
      context,
      isEdit
          ? context.tr(
              'Đã cập nhật nhóm "${saved.name}".',
              'Updated category "${saved.name}".',
            )
          : context.tr(
              'Đã thêm nhóm phân loại "${saved.name}".',
              'Created category "${saved.name}".',
            ),
      isError: false,
    );
  }
  return saved;
}

/// Xác nhận xóa nhóm phân loại công việc.
Future<bool> confirmDeleteCategoryDialog(
  BuildContext context,
  CategoryModel category,
) async {
  if (category.id == null) return false;
  String Function(BuildContext)? errText;
  bool busy = false;

  final ok = await showSmoothDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        title: Text(
          ctx.tr('Xóa nhóm công việc', 'Delete category'),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ctx.tr(
                'Bạn có chắc chắn muốn xóa nhóm "${category.name}" khỏi danh mục không?',
                'Are you sure you want to delete category "${category.name}"?',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              ctx.tr(
                'Lưu ý: Không thể xóa nhóm nếu đang có công việc sử dụng nhóm này.',
                'Note: Cannot delete a category that is still used by tasks.',
              ),
              style: TextStyle(color: ctx.palette.textSecondary, fontSize: 12),
            ),
            if (errText != null) ...[
              const SizedBox(height: 10),
              Text(
                errText!.call(ctx),
                style: TextStyle(
                  color: ctx.palette.danger,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerFill,
              foregroundColor: Colors.white,
            ),
            onPressed: busy
                ? null
                : () async {
                    setDlg(() {
                      busy = true;
                      errText = null;
                    });
                    try {
                      await context.read<TaskProvider>().deleteCategory(
                        category.id!,
                      );
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      if (ctx.mounted) {
                        setDlg(() {
                          busy = false;
                          final error = ApiErrorParser.parse(e);
                          errText = (localeContext) =>
                              localeContext.errorText(error);
                        });
                      }
                    }
                  },
            child: Text(ctx.tr('Xóa nhóm', 'Delete')),
          ),
        ],
      ),
    ),
  );

  if (ok == true && context.mounted) {
    showValidationSnackBar(
      context,
      context.tr(
        'Đã xóa nhóm "${category.name}".',
        'Deleted category "${category.name}".',
      ),
      isError: false,
    );
    return true;
  }
  return false;
}

/// BottomSheet chọn & quản lý Nhóm phân loại ("Nhóm của tôi" trên Web) với tên đầy đủ.
Future<void> showCategoryPickerSheet(
  BuildContext context, {
  int? currentCategoryId,
  int? workspaceId,
  bool allowAllOption = true,
  String? allLabel,
  required ValueChanged<CategoryModel?> onSelected,
}) async {
  await showSmoothBottomSheet<void>(
    context: context,
    builder: (ctx) {
      final palette = ctx.palette;
      final tp = ctx.watch<TaskProvider>();
      final effectiveAllLabel =
          allLabel ?? ctx.tr('Mọi nhóm phân loại', 'All categories');
      final effectiveWsId = workspaceId ?? tp.selectedWorkspaceId;
      final categories = tp.categories
          .where(
            (c) =>
                effectiveWsId == null ||
                c.workspaceId == null ||
                c.workspaceId == effectiveWsId,
          )
          .toList();
      final media = MediaQuery.of(ctx);
      final bottomInset = media.viewInsets.bottom + media.padding.bottom;

      return Container(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.78),
        decoration: BoxDecoration(
          color: palette.glassSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: palette.glassBorder),
        ),
        padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.glassBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    ctx.tr('Nhóm phân loại', 'Categories'),
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ),
                SizedBox(
                  height: 36,
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: palette.primary.withValues(alpha: 0.14),
                      foregroundColor: palette.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () async {
                      final created = await showCreateOrEditCategoryDialog(
                        context,
                        workspaceId: effectiveWsId,
                      );
                      if (created != null && ctx.mounted) {
                        onSelected(created);
                        Navigator.of(ctx).pop();
                      }
                    },
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: Text(
                      ctx.tr('Thêm nhóm', 'Add'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  if (allowAllOption)
                    _buildWorkspaceOptionTile(
                      palette: palette,
                      title: effectiveAllLabel,
                      subtitle: ctx.tr(
                        'Không lọc theo nhóm phân loại cụ thể',
                        'Do not filter by a specific category',
                      ),
                      icon: Icons.filter_none_rounded,
                      selected: currentCategoryId == null,
                      onTap: () {
                        onSelected(null);
                        Navigator.of(ctx).pop();
                      },
                    ),
                  ...categories.map((cat) {
                    final color = AppTheme.parseHexColor(cat.colorCode);
                    final selected = currentCategoryId == cat.id;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: selected
                            ? color.withValues(alpha: 0.14)
                            : palette.bgMid.withValues(alpha: 0.55),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: selected
                                ? color.withValues(alpha: 0.8)
                                : palette.glassBorder,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            onSelected(cat);
                            Navigator.of(ctx).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: color,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Icon(
                                    selected
                                        ? Icons.check_rounded
                                        : Icons.label_outline_rounded,
                                    size: 16,
                                    color: SmartTaskPalette.onColor(color),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    AppStrings.of(ctx)
                                        .builtInCategoryName(cat.name),
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: ctx.tr(
                                    'Sửa "${cat.name}"',
                                    'Edit "${cat.name}"',
                                  ),
                                  onPressed: () =>
                                      showCreateOrEditCategoryDialog(
                                        context,
                                        category: cat,
                                        workspaceId: effectiveWsId,
                                      ),
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: palette.textSecondary,
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: ctx.tr(
                                    'Xóa "${cat.name}"',
                                    'Delete "${cat.name}"',
                                  ),
                                  onPressed: () async {
                                    final deleted =
                                        await confirmDeleteCategoryDialog(
                                          context,
                                          cat,
                                        );
                                    if (deleted &&
                                        currentCategoryId == cat.id &&
                                        ctx.mounted) {
                                      onSelected(null);
                                    }
                                  },
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: palette.danger,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () async {
                final created = await showCreateOrEditCategoryDialog(
                  context,
                  workspaceId: effectiveWsId,
                );
                if (created != null && ctx.mounted) {
                  onSelected(created);
                  Navigator.of(ctx).pop();
                }
              },
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: Text(
                ctx.tr('Thêm nhóm phân loại mới', 'Add new category'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    },
  );
}
