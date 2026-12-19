import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/api_error_parser.dart';
import '../../../../data/models/note_models.dart';
import '../../../../data/services/home_widget_sync_service.dart';
import '../../../../providers/note_provider.dart';
import '../../../../providers/task_provider.dart';
import '../../../widgets/common/app_animations.dart';
import '../../../widgets/common/app_background.dart';
import '../../../widgets/common/smart_network_image.dart';
import '../../../widgets/common/smart_video_background.dart';

class AppearancePage extends StatefulWidget {
  const AppearancePage({super.key});

  @override
  State<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends State<AppearancePage> {
  double? _draftOverlayDarkness;
  bool _uploadingMedia = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TaskProvider>().loadMediaHistory();
    });
  }

  Future<void> _pickBackground() async {
    if (_uploadingMedia) return;
    final picker = ImagePicker();
    final img = await picker.pickImage(source: ImageSource.gallery);
    if (img == null || !mounted) return;
    setState(() => _uploadingMedia = true);
    try {
      await context.read<TaskProvider>().uploadBackground(img.path, img.name);
      if (mounted) {
        showValidationSnackBar(
          context,
          context.tr(
            'Đã cập nhật ảnh nền thành công!',
            'Background image updated successfully!',
          ),
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        showValidationSnackBar(context, context.errorText(ApiErrorParser.parse(e)));
      }
    } finally {
      if (mounted) setState(() => _uploadingMedia = false);
    }
  }

  Future<void> _pickVideoBackground() async {
    if (_uploadingMedia) return;
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp4', 'webm'],
    );
    if (res == null || res.files.isEmpty || !mounted) return;
    final file = res.files.first;
    final path = file.path;
    if (path == null || path.isEmpty) return;
    if (file.size > 50 * 1024 * 1024) {
      showValidationSnackBar(
        context,
        context.tr(
          'Video nền không được vượt quá 50 MB.',
          'Background video must be 50 MB or smaller.',
        ),
      );
      return;
    }
    setState(() => _uploadingMedia = true);
    try {
      await context.read<TaskProvider>().uploadBackground(path, file.name);
      if (mounted) {
        showValidationSnackBar(
          context,
          context.tr(
            'Đã tải lên và áp dụng video nền thành công!',
            'Background video uploaded and applied!',
          ),
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        showValidationSnackBar(context, context.errorText(ApiErrorParser.parse(e)));
      }
    } finally {
      if (mounted) setState(() => _uploadingMedia = false);
    }
  }

  Future<void> _applyOverlayDarkness(TaskProvider tp, int val) async {
    final ok = await tp.updatePreferences(
      tp.preferences.copyWith(overlayDarkness: val.clamp(0, 100)),
    );
    if (!mounted) return;
    setState(() => _draftOverlayDarkness = null);
    if (!ok) {
      showValidationSnackBar(
        context,
        tp.errorMessage == null ? context.tr(
              'Không thể lưu độ phủ lớp nền.',
              'Could not save background overlay opacity.',
            ) : context.errorText(tp.errorMessage!),
      );
    }
  }

  Future<void> _handlePinResult({
    required String status,
    required bool isNote,
  }) async {
    if (!mounted) return;
    if (status == 'shown') {
      final isEn = context.isEn;
      showValidationSnackBar(
        context,
        isNote
            ? (isEn
                ? 'Confirm on the launcher dialog to add the Notes widget.'
                : 'Hãy xác nhận hộp thoại để thêm Widget Ghi chú ra màn hình chính.')
            : (isEn
                ? 'Confirm on the launcher dialog to add the SmartTask widget.'
                : 'Hãy xác nhận hộp thoại để thêm Widget Công việc ra màn hình chính.'),
        isError: false,
      );
      return;
    }
    final blockedByOem = status == 'blocked_oem';
    await showSmoothDialog<void>(
      context: context,
      builder: (ctx) {
        final isEn = ctx.isEn;
        return AlertDialog(
          title: Text(
            isNote
                ? (isEn ? 'Add Notes Widget' : 'Thêm Widget Ghi chú')
                : (isEn ? 'Add Tasks Widget' : 'Thêm Widget Công việc'),
          ),
          content: Text(
            blockedByOem
                ? (isEn
                    ? 'Your device launcher (e.g. Vivo OriginOS) blocked automatic pinning because "Home screen shortcuts" permission is off.\n\n• Tap "Open Permissions" → enable "Home screen shortcuts", or\n• Long-press your Home Screen → Widgets → SmartTask AI.'
                    : 'Trình khởi chạy của máy (Vivo OriginOS / OEM) đang chặn ghim Widget tự động do tắt quyền "Phím tắt màn hình chính".\n\n• Bấm "Mở cài đặt quyền" → bật "Phím tắt màn hình chính", hoặc\n• Nhấn giữ màn hình chính → Tiện ích (Widgets) → SmartTask AI.')
                : (isEn
                    ? 'Long-press your Home Screen → Widgets → SmartTask AI to add it.'
                    : 'Nhấn giữ màn hình chính → Tiện ích (Widgets) → SmartTask AI để thêm thủ công.'),
          ),
          actions: [
            if (blockedByOem)
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  HomeWidgetSyncService.openAppDetailsSettings();
                },
                icon: const Icon(Icons.settings_outlined, size: 17),
                label: Text(isEn ? 'Open Permissions' : 'Mở cài đặt quyền'),
              ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(isEn ? 'Got it' : 'Đã hiểu'),
            ),
          ],
        );
      },
    );
  }

  Future<NoteModel?> _pickNoteForWidget({
    required List<NoteModel> notes,
  }) async {
    final palette = context.palette;
    return showSmoothBottomSheet<NoteModel>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final isEn = ctx.isEn;
        final maxH = MediaQuery.sizeOf(ctx).height * 0.68;
        return Container(
          decoration: BoxDecoration(
            color: palette.bgTop,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border(top: BorderSide(color: palette.glassBorder)),
          ),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxH),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: palette.glassBorder,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(Icons.sticky_note_2_outlined,
                            size: 20, color: palette.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isEn
                                ? 'Choose a note for Widget'
                                : 'Chọn ghi chú hiển thị trên Widget',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: ctx.tr('Đóng', 'Close'),
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: Icon(Icons.close_rounded,
                              size: 20, color: palette.textSecondary),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: notes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, index) {
                          final note = notes[index];
                          final title = note.isLocked
                              ? (isEn ? 'Private note' : 'Ghi chú riêng tư')
                              : (note.title.trim().isEmpty
                                  ? (isEn ? 'Untitled' : 'Chưa có tiêu đề')
                                  : note.title.trim());
                          final preview = note.isLocked
                              ? (isEn
                                  ? 'Protected by privacy password'
                                  : 'Được bảo vệ bằng mật khẩu')
                              : note.plainText.trim();
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.of(ctx).pop(note),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: palette.glassSurface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: palette.glassBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (note.isLocked)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: Icon(
                                              Icons.lock_outline_rounded,
                                              size: 15,
                                              color: palette.warning),
                                        )
                                      else if (note.isPinned)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: Icon(Icons.push_pin_rounded,
                                              size: 15, color: palette.primary),
                                        ),
                                      Expanded(
                                        child: Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: palette.textPrimary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                      Icon(Icons.chevron_right_rounded,
                                          size: 18,
                                          color: palette.textSecondary),
                                    ],
                                  ),
                                  if (preview.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      preview,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 12,
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final isEn = tp.isEnglish;
    final pref = tp.preferences;
    final overlayVal = (_draftOverlayDarkness ?? pref.overlayDarkness.toDouble())
        .clamp(0.0, 100.0);
    final hasCustomBg = pref.backgroundType.toUpperCase() != 'NONE' &&
        (pref.backgroundUrl ?? '').trim().isNotEmpty;
    final isVideoBg = hasCustomBg &&
        (pref.backgroundType.toUpperCase() == 'VIDEO' ||
            isVideoMediaUrl(pref.backgroundUrl));

    final presets = [
      (30, isEn ? '30% (Light)' : '30% (Nhẹ)'),
      (45, isEn ? '45% (Balanced)' : '45% (Cân bằng)'),
      (50, isEn ? '50% (Recommended)' : '50% (Đề xuất)'),
      (65, isEn ? '65% (Deep)' : '65% (Đậm)'),
      (80, isEn ? '80% (Dark)' : '80% (Tối sâu)'),
    ];

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title:
              Text(isEn ? 'Appearance & Language' : 'Giao diện và ngôn ngữ'),
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
              14, 12, 14, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            // Card 1: Chủ đề & Ngôn ngữ
            Container(
              padding: const EdgeInsets.all(13),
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
                      Icon(Icons.palette_outlined,
                          size: 18, color: palette.primary),
                      const SizedBox(width: 8),
                      Text(
                        isEn ? 'Theme & Language' : 'Chủ đề & Ngôn ngữ',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _themeOptionButton(
                          icon: Icons.wb_sunny_outlined,
                          label: isEn ? 'Light' : 'Sáng',
                          selected: !tp.isDarkTheme,
                          palette: palette,
                          onTap: () {
                            if (tp.isDarkTheme) tp.toggleTheme();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _themeOptionButton(
                          icon: Icons.dark_mode_outlined,
                          label: isEn ? 'Dark' : 'Tối',
                          selected: tp.isDarkTheme,
                          palette: palette,
                          onTap: () {
                            if (!tp.isDarkTheme) tp.toggleTheme();
                          },
                        ),
                      ),
                    ],
                  ),
                  Divider(
                    height: 18,
                    color: palette.glassBorder.withValues(alpha: 0.5),
                  ),
                  Row(
                    children: [
                      Icon(Icons.translate_rounded,
                          size: 17, color: palette.textSecondary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isEn ? 'Display language' : 'Ngôn ngữ hiển thị',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isDense: true,
                          value: tp.isEnglish ? 'English' : 'Tiếng Việt',
                          style: TextStyle(
                            color: palette.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                          dropdownColor: palette.glassSurface,
                          borderRadius: BorderRadius.circular(12),
                          items: const [
                            DropdownMenuItem(
                                value: 'Tiếng Việt', child: Text('Tiếng Việt')),
                            DropdownMenuItem(
                                value: 'English', child: Text('English')),
                          ],
                          onChanged: (v) {
                            if (v != null) tp.setLanguage(v);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Card 2: Widget màn hình chính (gọn 2 nút song song)
            Container(
              padding: const EdgeInsets.all(13),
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
                      Icon(Icons.widgets_outlined,
                          size: 18, color: palette.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tp.isEnglish
                              ? 'Home Screen Widgets'
                              : 'Widget màn hình chính',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tp.isEnglish
                        ? 'Pin Tasks & Analytics or a Sticky Note widget directly to your Home Screen.'
                        : 'Ghim Widget Công việc & Năng suất hoặc Widget Ghi chú ra màn hình chính Android.',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 38,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: () async {
                              await tp.syncHomeWidgetNow();
                              final status = await HomeWidgetSyncService
                                  .requestPinWidgetWithStatus();
                              await _handlePinResult(
                                status: status,
                                isNote: false,
                              );
                            },
                            icon: const Icon(Icons.add_to_home_screen_rounded,
                                size: 16),
                            label: Text(
                              isEn ? 'Tasks' : 'Công việc',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 38,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: () async {
                              final np = context.read<NoteProvider>();
                              final wsName = tp
                                  .findWorkspaceById(tp.selectedWorkspaceId)
                                  ?.name;
                              if (np.notes.isEmpty) {
                                await np.fetchNotes(
                                  workspaceId: tp.selectedWorkspaceId,
                                  workspaceName: wsName,
                                );
                              }
                              if (!context.mounted) return;
                              if (np.notes.isEmpty) {
                                showValidationSnackBar(
                                  context,
                                  context.tr(
                                    'Chưa có ghi chú nào. Hãy tạo ít nhất 1 ghi chú trước khi thêm Widget.',
                                    'No notes yet. Create a note first to add it as a widget.',
                                  ),
                                );
                                return;
                              }
                              final picked = await _pickNoteForWidget(
                                notes: np.notes,
                              );
                              if (picked == null || !mounted) return;
                              await np.syncNoteWidgetNow(
                                workspaceName: wsName,
                                featuredNoteId: picked.id,
                                isEnglish: isEn,
                              );
                              final status = await HomeWidgetSyncService
                                  .requestPinNoteWidgetWithStatus(
                                noteId: picked.id,
                              );
                              await _handlePinResult(
                                status: status,
                                isNote: true,
                              );
                            },
                            icon: const Icon(Icons.sticky_note_2_outlined,
                                size: 16),
                            label: Text(
                              isEn ? 'Notes' : 'Ghi chú',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Card 3: Hình nền & Độ phủ (Gộp gọn trong 1 card)
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.wallpaper_rounded,
                          size: 18, color: palette.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isEn ? 'App Background' : 'Hình nền ứng dụng',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      if (pref.backgroundType.toUpperCase() != 'NONE')
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: palette.danger,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: _uploadingMedia
                              ? null
                              : () => tp.updatePreferences(
                                    pref.copyWith(
                                        backgroundType: 'NONE',
                                        backgroundUrl: ''),
                                  ),
                          icon: const Icon(Icons.hide_image_outlined, size: 15),
                          label: Text(
                            isEn ? 'Remove' : 'Gỡ nền',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    height: 112,
                    decoration: BoxDecoration(
                      color: palette.bgMid.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: palette.glassBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: hasCustomBg
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              if (isVideoBg)
                                SmartVideoBackground(
                                  videoUrl: pref.backgroundUrl,
                                  fit: BoxFit.cover,
                                  showPreviewStatus: true,
                                )
                              else
                                SmartNetworkImage(
                                  imageUrl: pref.backgroundUrl,
                                  fit: BoxFit.cover,
                                  errorWidget: Container(
                                    decoration: BoxDecoration(
                                      gradient: palette.backgroundGradient,
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      Icons.broken_image_outlined,
                                      size: 28,
                                      color: palette.textSecondary
                                          .withValues(alpha: 0.7),
                                    ),
                                  ),
                                ),
                              IgnorePointer(
                                child: Container(
                                  color: (palette.isDark
                                          ? Colors.black
                                          : Colors.white)
                                      .withValues(alpha: overlayVal / 100.0),
                                ),
                              ),
                              Positioned(
                                left: 10,
                                bottom: 8,
                                right: 10,
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.black.withValues(alpha: 0.65),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        isVideoBg
                                            ? (isEn
                                                ? '▶ Video background'
                                                : '▶ Video nền')
                                            : (isEn ? 'Image' : 'Ảnh nền'),
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: palette.glassSurface
                                            .withValues(alpha: 0.94),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        isEn
                                            ? 'Overlay: ${overlayVal.round()}%'
                                            : 'Độ phủ: ${overlayVal.round()}%',
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.image_outlined,
                                  size: 24,
                                  color: palette.textSecondary
                                      .withValues(alpha: 0.7)),
                              const SizedBox(height: 4),
                              Text(
                                isEn
                                    ? 'Using default theme background'
                                    : 'Đang dùng màu nền mặc định',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: _uploadingMedia ? null : _pickBackground,
                            icon: _uploadingMedia
                                ? SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: palette.onPrimary),
                                  )
                                : const Icon(Icons.wallpaper_rounded, size: 16),
                            label: Text(
                              _uploadingMedia
                                  ? (isEn ? 'Uploading...' : 'Đang tải...')
                                  : (isEn ? 'Upload Image' : 'Tải ảnh nền'),
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed:
                                _uploadingMedia ? null : _pickVideoBackground,
                            icon: _uploadingMedia
                                ? SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: palette.primary),
                                  )
                                : const Icon(Icons.videocam_outlined, size: 16),
                            label: Text(
                              _uploadingMedia
                                  ? (isEn ? 'Uploading...' : 'Đang tải...')
                                  : (isEn ? 'Upload Video' : 'Tải video'),
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isEn ? 'Background overlay' : 'Độ phủ lớp nền',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                      Text(
                        '${overlayVal.round()}%',
                        style: TextStyle(
                          color: palette.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3.5,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 7),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 14),
                    ),
                    child: Slider(
                      value: overlayVal,
                      min: 0,
                      max: 100,
                      divisions: 20,
                      activeColor: palette.primary,
                      onChanged: (v) =>
                          setState(() => _draftOverlayDarkness = v),
                      onChangeEnd: (v) => _applyOverlayDarkness(tp, v.round()),
                    ),
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: presets.map((p) {
                        final isSelected = overlayVal.round() == p.$1;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            label: Text(
                              p.$2,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isSelected
                                    ? palette.onPrimary
                                    : palette.textPrimary,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: palette.primary,
                            onSelected: (_) => _applyOverlayDarkness(tp, p.$1),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  if (tp.backgroundHistory.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      isEn ? 'Background history' : 'Lịch sử hình nền',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 76,
                      child: HorizontalFadeEdge(
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: tp.backgroundHistory.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final m = tp.backgroundHistory[i];
                            final isVideo =
                                m.mediaType.toUpperCase().contains('VIDEO') ||
                                    isVideoMediaUrl(m.url);
                            final isSelected = pref.backgroundUrl == m.url;
                            return GestureDetector(
                              onTap: () => tp.updatePreferences(pref.copyWith(
                                backgroundUrl: m.url,
                                backgroundType: isVideo ? 'VIDEO' : 'IMAGE',
                              )),
                              child: Stack(
                                children: [
                                  Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: isSelected
                                            ? palette.primary
                                            : palette.glassBorder,
                                        width: isSelected ? 2 : 1,
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: isVideo
                                          ? Container(
                                              width: 76,
                                              height: 76,
                                              color: Colors.black87,
                                              child: const Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(
                                                      Icons
                                                          .play_circle_fill_rounded,
                                                      color: Colors.white,
                                                      size: 24),
                                                  SizedBox(height: 2),
                                                  Text('VIDEO',
                                                      style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 9)),
                                                ],
                                              ),
                                            )
                                          : SmartNetworkImage(
                                              imageUrl: m.url,
                                              width: 76,
                                              height: 76,
                                              fit: BoxFit.cover,
                                              errorWidget: Container(
                                                width: 76,
                                                height: 76,
                                                color: palette.bgMid,
                                                alignment: Alignment.center,
                                                child: Icon(
                                                  Icons.broken_image_outlined,
                                                  size: 20,
                                                  color: palette.textSecondary,
                                                ),
                                              ),
                                            ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 2,
                                    right: 2,
                                    child: GestureDetector(
                                      onTap: () => tp.deleteMediaHistory(m.id),
                                      child: const CircleAvatar(
                                        radius: 10,
                                        backgroundColor: AppColors.dangerFill,
                                        child: Icon(Icons.close,
                                            size: 12, color: Colors.white),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _themeOptionButton({
    required IconData icon,
    required String label,
    required bool selected,
    required SmartTaskPalette palette,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? palette.primary : palette.bgMid.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? palette.primary : palette.glassBorder,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? palette.onPrimary : palette.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? palette.onPrimary : palette.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
