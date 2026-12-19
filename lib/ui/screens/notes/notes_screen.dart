import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/note_rich_text.dart';
import '../../../data/models/ai_models.dart';
import '../../../data/models/note_models.dart';
import '../../../data/services/ai_service.dart';
import '../../../data/services/api_client.dart';
import '../../../data/services/home_widget_sync_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/note_provider.dart';
import '../../../providers/task_provider.dart';
import '../../widgets/common/app_animations.dart';
import '../../widgets/common/eye_lock_icon.dart';
import '../../widgets/common/google_account_link_dialog.dart';
import '../../widgets/common/notification_bell_button.dart';
import '../../widgets/common/verify_password_dialog.dart';
import '../../widgets/common/workspace_category_dialogs.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _titleCtrl = TextEditingController();
  final RichNoteEditingController _bodyCtrl = RichNoteEditingController();

  int? _selectedNoteId;
  int? _loadedNoteId;
  bool _loadedWasLocked = false;
  bool _mobileEditing = false;
  String _filterMode = 'ALL'; // ALL | PINNED | LOCKED

  String _draftFontFamily = 'Inter';
  double _draftFontSize = 15;
  String? _draftColorTag;
  String _saveState = 'saved'; // idle | dirty | saving | saved | error
  bool _dirty = false;
  Timer? _debounce;
  String _lastBodyTextSnapshot = '';
  NoteProvider? _noteProvider;
  late final TaskProvider _tasks;
  int? _resolvingWidgetNoteId;

  static const List<String> _fontFamilies = [
    'Inter',
    'Be Vietnam Pro',
    'Merriweather',
    'Lora',
    'JetBrains Mono',
    'Georgia',
  ];

  static const List<double> _fontSizes = [12, 13, 14, 15, 16, 18, 20, 24, 28];

  static const List<({String label, String labelEn, String hex})> _textColors =
      [
        (label: 'Mặc định', labelEn: 'Default', hex: ''),
        (label: 'Ngọc', labelEn: 'Teal', hex: '#0F766E'),
        (label: 'Lam', labelEn: 'Blue', hex: '#2563EB'),
        (label: 'Cam', labelEn: 'Orange', hex: '#D97706'),
        (label: 'Đỏ', labelEn: 'Red', hex: '#DC2626'),
        (label: 'Tím', labelEn: 'Purple', hex: '#7C3AED'),
      ];

  static const List<String?> _noteTagColors = [
    null,
    '#0F766E',
    '#2563EB',
    '#D97706',
    '#DB2777',
    '#7C3AED',
  ];

  String _resolveWorkspaceName(TaskProvider tp) {
    final effectiveId = tp.selectedWorkspaceId ?? tp.resolveTargetWorkspaceId();
    final matched = tp.findWorkspaceById(effectiveId);
    if (matched != null) return matched.name;
    return tp.workspaces.isNotEmpty ? tp.workspaces.first.name : '';
  }

  Future<void> _openWorkspaceSelector(TaskProvider tp) async {
    dismissKeyboard(context);
    final effectiveId = tp.selectedWorkspaceId ?? tp.resolveTargetWorkspaceId();
    await showWorkspacePickerSheet(
      context,
      allowAllOption: false,
      currentWorkspaceId: effectiveId,
      onSelected: (wsId) async {
        final np = context.read<NoteProvider>();
        final scope = np.workspaceEpoch;
        await _flushSave();
        if (!mounted ||
            scope != np.workspaceEpoch ||
            tp.findWorkspaceById(wsId) == null) {
          return;
        }
        tp.selectWorkspace(wsId);
        final wsName = tp.findWorkspaceById(wsId)?.name;
        setState(() {
          _selectedNoteId = null;
          _mobileEditing = false;
        });
        context.read<NoteProvider>().fetchNotes(
          workspaceId: wsId,
          workspaceName: wsName,
        );
      },
    );
  }

  Future<void> _pinNotesWidget({
    int? featuredNoteId,
    String? noteTitle,
    bool fromPopupMenu = false,
  }) async {
    dismissKeyboard(context);
    await _flushSave();
    if (!mounted) return;
    final np = context.read<NoteProvider>();
    final tp = context.read<TaskProvider>();
    final isEn = tp.isEnglish;
    await np.syncNoteWidgetNow(
      workspaceName: _resolveWorkspaceName(tp),
      featuredNoteId: featuredNoteId,
      isEnglish: isEn,
    );
    if (fromPopupMenu) {
      // Đợi PopupMenu đóng hoàn tất để Activity có window focus sạch trước khi mở hộp thoại ghim Widget hệ thống.
      await Future<void>.delayed(const Duration(milliseconds: 140));
      if (!mounted) return;
    }
    final status = await HomeWidgetSyncService.requestPinNoteWidgetWithStatus(
      noteId: featuredNoteId,
    );
    if (!mounted) return;
    final cleanTitle = (noteTitle ?? '').trim();
    if (status == 'shown') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            cleanTitle.isNotEmpty
                ? (isEn
                      ? 'Prioritized "$cleanTitle" and opened the Notes Widget pin dialog.'
                      : 'Đã ưu tiên "$cleanTitle" và mở hộp thoại thêm Widget Ghi chú.')
                : (isEn
                      ? 'Opened the Notes Widget pin dialog.'
                      : 'Đã mở hộp thoại thêm Widget Ghi chú ra màn hình chính.'),
          ),
        ),
      );
      return;
    }
    final blockedByOem = status == 'blocked_oem';
    await showSmoothDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEn ? 'Add Notes Widget' : 'Thêm Widget Ghi chú'),
        content: Text(
          blockedByOem
              ? (isEn
                    ? 'Your device launcher (e.g. Vivo OriginOS) blocked the automatic widget prompt because the "Home screen shortcuts" permission is off.\n\n• Option 1: Tap "Open Permissions" → Permissions → enable "Home screen shortcuts", then try again.\n• Option 2: Long-press your Home Screen → Widgets → SmartTask AI → SmartTask Notes.'
                    : 'Trình khởi chạy của máy (Vivo OriginOS / OEM) đang chặn hộp thoại tạo Widget tự động do chưa bật quyền "Phím tắt màn hình chính".\n\n• Cách 1: Bấm "Mở cài đặt quyền" → Quyền → bật "Phím tắt màn hình chính" rồi thử lại.\n• Cách 2: Nhấn giữ màn hình chính → Tiện ích (Widgets) → SmartTask AI → SmartTask Ghi chú (nội dung ghi chú này đã sẵn sàng!).')
              : (isEn
                    ? 'Your launcher does not support automatic widget pinning.\n\nLong-press an empty space on your Home Screen → Widgets → SmartTask AI → SmartTask Notes.'
                    : 'Trình khởi chạy của máy không hỗ trợ hộp thoại ghim tự động.\n\nBạn có thể thêm thủ công bằng cách nhấn giữ vào khoảng trống trên màn hình chính → Tiện ích (Widgets) → SmartTask AI → SmartTask Ghi chú.'),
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
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _bodyCtrl.addListener(_onBodyChanged);
    _tasks = context.read<TaskProvider>()..addListener(_onWorkspaceChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _tasks.isLoading) return;
      final np = context.read<NoteProvider>();
      if (np.isLoading && np.workspaceId == _tasks.selectedWorkspaceId) return;
      np.fetchNotes(
        workspaceId: _tasks.selectedWorkspaceId,
        workspaceName: _resolveWorkspaceName(_tasks),
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _noteProvider = context.read<NoteProvider>();
  }

  void _onWorkspaceChanged() {
    final np = _noteProvider;
    final id = _tasks.selectedWorkspaceId;
    if (!mounted || np == null || id == null || id == np.workspaceId) return;
    // A different tab may switch workspaces before our debounce fires.
    if (_dirty) unawaited(_flushSave());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && id == _tasks.selectedWorkspaceId && id != np.workspaceId) {
        np.fetchNotes(
          workspaceId: id,
          workspaceName: _resolveWorkspaceName(_tasks),
        );
      }
    });
  }

  @override
  void dispose() {
    _tasks.removeListener(_onWorkspaceChanged);
    _debounce?.cancel();
    if (_dirty &&
        _selectedNoteId != null &&
        _noteProvider != null &&
        (ApiClient.instance.token?.isNotEmpty ?? false)) {
      final id = _selectedNoteId!;
      final req = _buildUpsertRequest();
      final provider = _noteProvider!;
      final note = provider.findNoteById(id);
      if (note != null && provider.isNoteSessionUnlocked(note)) {
        unawaited(provider.updateNote(id, req));
      }
    }
    _bodyCtrl.removeListener(_onBodyChanged);
    _searchCtrl.dispose();
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  void _onBodyChanged() {
    final cur = _bodyCtrl.text;
    // Handle list auto-continuation when single newline was just inserted
    if (cur.length == _lastBodyTextSnapshot.length + 1) {
      final cursor = _bodyCtrl.selection.baseOffset;
      if (cursor > 0 && cursor <= cur.length && cur[cursor - 1] == '\n') {
        final beforeNewline = cur.substring(0, cursor - 1);
        final prevLineStart = beforeNewline.lastIndexOf('\n') + 1;
        final prevLine = beforeNewline.substring(prevLineStart);
        if (prevLine == '• ') {
          final replaced = cur.replaceRange(prevLineStart, cursor, '');
          _lastBodyTextSnapshot = replaced;
          _bodyCtrl.value = TextEditingValue(
            text: replaced,
            selection: TextSelection.collapsed(offset: prevLineStart),
          );
          _scheduleSave();
          return;
        }
        final emptyNum = RegExp(r'^(\d+)\.\s$').firstMatch(prevLine);
        if (emptyNum != null) {
          final replaced = cur.replaceRange(prevLineStart, cursor, '');
          _lastBodyTextSnapshot = replaced;
          _bodyCtrl.value = TextEditingValue(
            text: replaced,
            selection: TextSelection.collapsed(offset: prevLineStart),
          );
          _scheduleSave();
          return;
        }
        if (prevLine.startsWith('• ')) {
          final replaced = cur.replaceRange(cursor, cursor, '• ');
          _lastBodyTextSnapshot = replaced;
          _bodyCtrl.value = TextEditingValue(
            text: replaced,
            selection: TextSelection.collapsed(offset: cursor + 2),
          );
          _scheduleSave();
          return;
        }
        final numMatch = RegExp(r'^(\d+)\.\s+.+').firstMatch(prevLine);
        if (numMatch != null) {
          final nextNum = (int.tryParse(numMatch.group(1)!) ?? 1) + 1;
          final prefix = '$nextNum. ';
          final replaced = cur.replaceRange(cursor, cursor, prefix);
          _lastBodyTextSnapshot = replaced;
          _bodyCtrl.value = TextEditingValue(
            text: replaced,
            selection: TextSelection.collapsed(offset: cursor + prefix.length),
          );
          _scheduleSave();
          return;
        }
      }
    }
    if (cur != _lastBodyTextSnapshot) {
      _lastBodyTextSnapshot = cur;
      _scheduleSave();
    }
    if (mounted) setState(() {});
  }

  NoteUpsertRequest _buildUpsertRequest() {
    return NoteUpsertRequest(
      title: _titleCtrl.text,
      contentHtml: _bodyCtrl.toHtml(),
      fontFamily: _draftFontFamily,
      fontSize: _draftFontSize.round(),
      colorTag: _draftColorTag,
      clearColorTag: _draftColorTag == null,
    );
  }

  void _scheduleSave() {
    if (_selectedNoteId == null) return;
    _dirty = true;
    if (mounted) setState(() => _saveState = 'dirty');
    _debounce?.cancel();
    final targetId = _selectedNoteId!;
    _debounce = Timer(const Duration(milliseconds: 700), () {
      _flushSave(targetId);
    });
  }

  Future<void> _flushSave([int? overrideId]) async {
    final id = overrideId ?? _selectedNoteId;
    if (id == null || id != _selectedNoteId || id != _loadedNoteId || !_dirty) {
      return;
    }
    _debounce?.cancel();
    final np = context.read<NoteProvider>();
    final note = np.findNoteById(id);
    if (note == null || !np.isNoteSessionUnlocked(note)) return;
    final scope = np.workspaceEpoch;
    _dirty = false;
    if (mounted) setState(() => _saveState = 'saving');
    final saved = await np.updateNote(id, _buildUpsertRequest());
    if (!mounted ||
        scope != np.workspaceEpoch ||
        id != _selectedNoteId ||
        _dirty) {
      return;
    }
    if (saved != null) {
      setState(() => _saveState = 'saved');
    } else {
      _dirty = true;
      setState(() => _saveState = 'error');
    }
  }

  void _syncEditorFromNote(NoteModel? note, bool lockedForSession) {
    if (note == null) {
      if (_loadedNoteId == null) return;
      _debounce?.cancel();
      _selectedNoteId = null;
      _mobileEditing = false;
      _loadedNoteId = null;
      _loadedWasLocked = false;
      _titleCtrl.clear();
      _bodyCtrl.loadFromHtml('');
      _lastBodyTextSnapshot = '';
      _dirty = false;
      _saveState = 'idle';
      return;
    }
    final changedNote = _loadedNoteId != note.id;
    final lockChanged = _loadedWasLocked != lockedForSession;
    _loadedWasLocked = lockedForSession;

    if (changedNote || lockChanged) {
      _debounce?.cancel();
      _loadedNoteId = note.id;
      _draftFontFamily = note.fontFamily;
      _draftFontSize = note.fontSize.toDouble();
      _draftColorTag = note.colorTag;
      _titleCtrl.text = lockedForSession ? '' : note.title;
      if (!lockedForSession) {
        _bodyCtrl.loadFromHtml(
          note.contentHtml,
          fontFamily: _draftFontFamily,
          fontSize: _draftFontSize,
        );
        _lastBodyTextSnapshot = _bodyCtrl.text;
      } else {
        _bodyCtrl.loadFromHtml('');
        _lastBodyTextSnapshot = '';
      }
      _dirty = false;
      _saveState = 'saved';
    }
  }

  Future<void> _selectNote(NoteModel note) async {
    if (note.id == _selectedNoteId) {
      setState(() => _mobileEditing = true);
      return;
    }
    final np = context.read<NoteProvider>();
    final scope = np.workspaceEpoch;
    await _flushSave();
    if (!mounted ||
        scope != np.workspaceEpoch ||
        np.findNoteById(note.id) == null) {
      return;
    }
    setState(() {
      _selectedNoteId = note.id;
      _mobileEditing = true;
    });
  }

  Future<void> _createNewNote() async {
    final np = context.read<NoteProvider>();
    final scope = np.workspaceEpoch;
    final workspaceId = _tasks.selectedWorkspaceId;
    await _flushSave();
    if (!mounted ||
        scope != np.workspaceEpoch ||
        workspaceId != _tasks.selectedWorkspaceId) {
      return;
    }
    final newTitle = context.tr('Ghi chú mới', 'New note');
    final created = await np.createNote(
      workspaceId: workspaceId,
      title: newTitle,
      fontFamily: _draftFontFamily,
      fontSize: _draftFontSize.round(),
    );
    if (!mounted ||
        created == null ||
        scope != np.workspaceEpoch ||
        workspaceId != _tasks.selectedWorkspaceId ||
        np.findNoteById(created.id) == null) {
      return;
    }
    setState(() {
      _selectedNoteId = created.id;
      _mobileEditing = true;
    });
  }

  Future<void> _handleLockAction(NoteModel note, bool currentlyHidden) async {
    final np = context.read<NoteProvider>();
    final scope = np.workspaceEpoch;
    final isEn = context.isEn;
    if (currentlyHidden) {
      final ok = await showVerifyPasswordDialog(
        context,
        title: isEn ? 'Unlock private note' : 'Mở khóa ghi chú riêng tư',
        subtitle: isEn
            ? 'Enter your SmartTask password to view and edit this note.'
            : 'Nhập mật khẩu SmartTask để xem và chỉnh sửa ghi chú này.',
      );
      if (ok &&
          mounted &&
          scope == np.workspaceEpoch &&
          np.findNoteById(note.id)?.isLocked == true) {
        np.unlockNoteForSession(note.id);
      }
      return;
    }

    if (!note.isLocked && !context.read<AuthProvider>().hasPassword) {
      final linked = await showGoogleAccountLinkDialog(context);
      if (!mounted || !linked) return;
    }
    await _flushSave(note.id);
    if (!mounted || scope != np.workspaceEpoch) return;
    final updated = await np.toggleLock(note, !note.isLocked);
    if (mounted && updated != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated.isLocked
                ? (isEn ? 'Privacy lock enabled.' : 'Đã khóa riêng tư ghi chú.')
                : (isEn
                      ? 'Privacy lock disabled.'
                      : 'Đã tắt khóa riêng tư ghi chú.'),
          ),
        ),
      );
    }
  }

  Future<void> _summarizeSelectedNote(
    NoteModel note,
    SmartTaskPalette palette,
  ) async {
    await _flushSave(note.id);
    if (!mounted) return;
    AiNoteSummaryResponse? summary;
    try {
      summary = await AiService().summarizeNotes(noteId: note.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
        );
      }
      return;
    }
    if (!mounted) return;
    final res = summary;
    await showSmoothBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final p = ctx.palette;
        final media = MediaQuery.of(ctx);
        final bottomInset = media.viewInsets.bottom + media.padding.bottom;
        return Container(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.78),
          decoration: BoxDecoration(
            color: p.glassSurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: p.glassBorder),
          ),
          padding: EdgeInsets.fromLTRB(20, 14, 20, 22 + bottomInset),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: p.glassBorder,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr('Tổng hợp ghi chú', 'Note Summary'),
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        final text = [
                          res.summary,
                          ...res.keyPoints.map((k) => '- $k'),
                        ].join('\n');
                        Clipboard.setData(ClipboardData(text: text));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              context.tr(
                                'Đã sao chép bản tóm tắt AI.',
                                'AI summary copied.',
                              ),
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 19),
                      tooltip: context.tr('Sao chép', 'Copy'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  res.summary,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
                if (res.keyPoints.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    context.tr('Ý chính', 'Key points'),
                    style: TextStyle(
                      color: p.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...res.keyPoints.map(
                    (pt) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '• ',
                            style: TextStyle(
                              color: p.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              pt,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      final block = StringBuffer()
                        ..write(
                          context.tr(
                            '\n\nTóm tắt AI: ${res.summary}',
                            '\n\nAI Summary: ${res.summary}',
                          ),
                        );
                      for (final pt in res.keyPoints) {
                        block.write('\n• $pt');
                      }
                      final cur = _bodyCtrl.text;
                      final next = '$cur${block.toString()}';
                      _bodyCtrl.value = TextEditingValue(
                        text: next,
                        selection: TextSelection.collapsed(offset: next.length),
                      );
                      _scheduleSave();
                      Navigator.of(ctx).pop();
                    },
                    icon: const Icon(Icons.playlist_add_rounded, size: 18),
                    label: Text(
                      context.tr('Chèn vào ghi chú', 'Insert into note'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(NoteModel note) async {
    final isEn = context.isEn;
    final ok = await showSmoothDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEn ? 'Delete note' : 'Xóa ghi chú'),
        content: Text(
          isEn
              ? 'Are you sure you want to delete "${note.title.isEmpty ? 'Note' : note.title}"?'
              : 'Bạn có chắc muốn xóa "${note.title.isEmpty ? 'Ghi chú' : note.title}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isEn ? 'Cancel' : 'Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerFill,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isEn ? 'Delete' : 'Xóa'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      final deleted = await context.read<NoteProvider>().deleteNote(note.id);
      if (!mounted || !deleted) return;
      setState(() {
        if (_selectedNoteId == note.id) {
          _dirty = false;
          _selectedNoteId = null;
          _mobileEditing = false;
        }
      });
    }
  }

  Future<void> _handleWidgetAction(NoteProvider np) async {
    if (!mounted ||
        _tasks.isLoading ||
        np.isLoading ||
        _tasks.selectedWorkspaceId != np.workspaceId) {
      return;
    }
    if (np.pendingCreateNote) {
      np.consumePendingWidgetAction();
      await _createNewNote();
      return;
    }
    final id = np.pendingOpenNoteId;
    if (id == null || _resolvingWidgetNoteId == id) return;
    _resolvingWidgetNoteId = id;
    var scope = np.workspaceEpoch;
    bool pending() => mounted && np.pendingOpenNoteId == id;
    try {
      if (np.findNoteById(id) == null) {
        final wsId = await np.lookupWidgetWorkspace(id);
        if (!pending() || scope != np.workspaceEpoch) return;
        final workspace = _tasks.findWorkspaceById(wsId);
        if (workspace != null) {
          await _flushSave();
          if (!pending() ||
              scope != np.workspaceEpoch ||
              _tasks.findWorkspaceById(wsId) == null) {
            return;
          }
          if (wsId != _tasks.selectedWorkspaceId) _tasks.selectWorkspace(wsId);
          final load = np.fetchNotes(
            workspaceId: wsId,
            workspaceName: workspace.name,
          );
          scope = np.workspaceEpoch;
          await load;
        }
      }
      if (!mounted ||
          !pending() ||
          scope != np.workspaceEpoch ||
          np.isLoading) {
        return;
      }
      final target = np.findNoteById(id);
      np.consumePendingWidgetAction();
      if (target != null) {
        // Use the normal editor path, including its session privacy lock.
        await _selectNote(target);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              np.error == null
                  ? context.tr('Không tìm thấy ghi chú.', 'Note not found.')
                  : context.errorText(np.error!),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted && pending() && scope == np.workspaceEpoch) {
        np.consumePendingWidgetAction();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.errorText(ApiErrorParser.parse(e)))),
        );
      }
    } finally {
      if (_resolvingWidgetNoteId == id) _resolvingWidgetNoteId = null;
      if (pending() && scope != np.workspaceEpoch) {
        np.consumePendingWidgetAction();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final np = context.watch<NoteProvider>();
    final tp = context.watch<TaskProvider>();

    if (np.pendingOpenNoteId != null || np.pendingCreateNote) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _handleWidgetAction(np),
      );
    }

    final totalCount = np.notes.length;
    var pinnedCount = 0;
    var lockedCount = 0;
    for (final n in np.notes) {
      if (n.isPinned) pinnedCount++;
      if (n.isLocked) lockedCount++;
    }

    final query = _searchCtrl.text.trim();
    final filtered = np.notes.where((n) {
      if (_filterMode == 'PINNED' && !n.isPinned) return false;
      if (_filterMode == 'LOCKED' && !n.isLocked) return false;
      if (query.isEmpty) return true;
      if (!np.isNoteSessionUnlocked(n)) return false;
      return DateTimeUtils.matchesSearch(n.title, query) ||
          DateTimeUtils.matchesSearch(n.plainText, query);
    }).toList();

    final selectedNote = np.findNoteById(_selectedNoteId);
    final selectedHidden =
        selectedNote != null && !np.isNoteSessionUnlocked(selectedNote);
    // Loading a note is not a user edit (and must not call setState during build).
    _bodyCtrl.removeListener(_onBodyChanged);
    _syncEditorFromNote(selectedNote, selectedHidden);
    _bodyCtrl.addListener(_onBodyChanged);

    final keyboardOpen = KeyboardVisibilityScope.isOpen(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Scaffold already reserves viewPadding.bottom + 16dp FAB margin, so only
    // add the floating bottom nav bar height above the system bar.
    final fabBottomPadding =
        (bottomInset - MediaQuery.viewPaddingOf(context).bottom - 6.0).clamp(
          0.0,
          bottomInset,
        );
    // Continuous bottom clearance synced 1:1 with MainShell's smooth IME inset
    // (eliminates any snap/jump when raising or lowering the soft keyboard).
    final panelBottomPadding = bottomInset + 8.0;
    final isWideScreen = MediaQuery.of(context).size.width >= 720;
    final inMobileEditor =
        _mobileEditing && selectedNote != null && !isWideScreen;
    final showCreateFab = !keyboardOpen && !inMobileEditor;
    final isEn = tp.isEnglish;

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      floatingActionButton: showCreateFab
          ? Padding(
              padding: EdgeInsets.only(bottom: fabBottomPadding),
              child: TapScaleEffect(
                pressedScale: 0.94,
                child: FloatingActionButton(
                  tooltip: isEn ? 'Create new note' : 'Tạo ghi chú mới',
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  onPressed: _createNewNote,
                  child: const Icon(Icons.add_rounded, size: 28),
                ),
              ),
            )
          : null,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 1. Unified Compact Top Bar (matches Calendar & Tasks screens)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
              child: inMobileEditor
                  ? Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 38,
                            minHeight: 38,
                          ),
                          tooltip: isEn ? 'Back' : 'Quay lại',
                          onPressed: () async {
                            dismissKeyboard(context);
                            await _flushSave();
                            if (mounted) {
                              setState(() => _mobileEditing = false);
                            }
                          },
                          icon: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 20,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            selectedHidden
                                ? (isEn ? 'Private note' : 'Ghi chú riêng tư')
                                : (selectedNote.title.trim().isEmpty
                                      ? (isEn ? 'New note' : 'Ghi chú mới')
                                      : selectedNote.title.trim()),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 38,
                            minHeight: 38,
                          ),
                          tooltip: isEn
                              ? 'Pin note to Home Screen Widget'
                              : 'Đưa ghi chú ra Widget màn hình chính',
                          onPressed: () => _pinNotesWidget(
                            featuredNoteId: selectedNote.id,
                            noteTitle: selectedHidden
                                ? null
                                : selectedNote.title,
                          ),
                          icon: Icon(
                            Icons.add_to_home_screen_rounded,
                            size: 21,
                            color: palette.primary,
                          ),
                        ),
                        const NotificationBellButton(boxed: false, size: 40),
                      ],
                    )
                  : Row(
                      children: [
                        IconButton(
                          key: const Key('notes_workspace_button'),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 38,
                            minHeight: 38,
                          ),
                          tooltip: isEn
                              ? 'Select workspace'
                              : 'Chọn không gian làm việc',
                          onPressed: () => _openWorkspaceSelector(tp),
                          icon: Icon(
                            Icons.workspaces_outlined,
                            size: 23,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.only(left: 14, right: 4),
                            decoration: BoxDecoration(
                              color: palette.glassSurface.withValues(
                                alpha: 0.92,
                              ),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: query.isNotEmpty
                                    ? palette.primary.withValues(alpha: 0.60)
                                    : palette.glassBorder,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.search_rounded,
                                  size: 19,
                                  color: query.isNotEmpty
                                      ? palette.primary
                                      : palette.textSecondary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _searchCtrl,
                                    onChanged: (_) => setState(() {}),
                                    textInputAction: TextInputAction.search,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: palette.textPrimary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: isEn
                                          ? 'Search notes...'
                                          : 'Tìm kiếm ghi chú...',
                                      hintStyle: TextStyle(
                                        fontSize: 13.2,
                                        color: palette.textSecondary,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      filled: false,
                                      fillColor: Colors.transparent,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      disabledBorder: InputBorder.none,
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            vertical: 8,
                                          ),
                                    ),
                                  ),
                                ),
                                if (_searchCtrl.text.isNotEmpty)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    icon: Icon(
                                      Icons.close_rounded,
                                      size: 17,
                                      color: palette.textSecondary,
                                    ),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {});
                                      dismissKeyboard(context);
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const NotificationBellButton(boxed: false, size: 40),
                      ],
                    ),
            ),

            // 2. Compact 3-Tile KPI Filter Row (matches TasksScreen KPI tiles)
            SmoothExpandable(
              expanded: !inMobileEditor,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: _noteKpiCard(
                        isEn ? 'All' : 'Tất cả',
                        totalCount,
                        palette.primary,
                        'ALL',
                        palette,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _noteKpiCard(
                        isEn ? 'Pinned' : 'Đã ghim',
                        pinnedCount,
                        palette.info,
                        'PINNED',
                        palette,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _noteKpiCard(
                        isEn ? 'Private' : 'Riêng tư',
                        lockedCount,
                        palette.warning,
                        'LOCKED',
                        palette,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 720;
                  if (isWide) {
                    return Padding(
                      padding: EdgeInsets.fromLTRB(
                        14,
                        0,
                        14,
                        panelBottomPadding,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 280,
                            child: _buildListPanel(
                              palette,
                              np,
                              tp,
                              filtered,
                              selectedNote?.id,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildEditorPanel(
                              palette,
                              np,
                              selectedNote,
                              selectedHidden,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return Padding(
                    padding: EdgeInsets.fromLTRB(14, 0, 14, panelBottomPadding),
                    child: SmoothAnimatedSwitcher(
                      key: ValueKey(np.workspaceEpoch),
                      child: KeyedSubtree(
                        key: ValueKey(
                          'notes_mobile_${_mobileEditing}_${selectedNote?.id ?? 0}',
                        ),
                        child: _mobileEditing && selectedNote != null
                            ? _buildEditorPanel(
                                palette,
                                np,
                                selectedNote,
                                selectedHidden,
                              )
                            : _buildListPanel(
                                palette,
                                np,
                                tp,
                                filtered,
                                selectedNote?.id,
                              ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _noteKpiCard(
    String label,
    int count,
    Color color,
    String targetMode,
    SmartTaskPalette palette,
  ) {
    final selected = _filterMode == targetMode;
    return TapScaleEffect(
      pressedScale: 0.94,
      onTap: () => setState(() => _filterMode = targetMode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.16)
              : palette.glassSurface.withValues(alpha: 0.90),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? color : palette.glassBorder,
            width: selected ? 1.3 : 1.0,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: selected ? palette.textPrimary : palette.textSecondary,
                  fontSize: 11.2,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
              decoration: BoxDecoration(
                color: color.withValues(alpha: selected ? 0.24 : 0.14),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                '$count',
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _glassCard({
    required SmartTaskPalette palette,
    required Widget child,
  }) {
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: palette.glassSurface.withValues(
            alpha: palette.isDark ? 0.90 : 0.94,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: palette.glassBorder.withValues(alpha: 0.78),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }

  Widget _buildListPanel(
    SmartTaskPalette palette,
    NoteProvider np,
    TaskProvider tp,
    List<NoteModel> filtered,
    int? activeId,
  ) {
    final filterSignature =
        '$_filterMode|${_searchCtrl.text.trim().toLowerCase()}|${filtered.map((n) => '${n.id}:${n.isPinned}:${n.isLocked}').join(',')}';

    if (np.isLoading && np.notes.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      // Never animate the old workspace's scrollable over the new list.
      key: ValueKey(np.workspaceEpoch),
      onRefresh: () => np.fetchNotes(
        workspaceId: tp.selectedWorkspaceId,
        workspaceName: _resolveWorkspaceName(tp),
      ),
      child: SmoothFilterListTransition(
        child: KeyedSubtree(
          key: ValueKey(filterSignature),
          child: filtered.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    const SizedBox(height: 54),
                    Icon(
                      Icons.note_add_outlined,
                      size: 46,
                      color: palette.textTertiary,
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: Text(
                        _searchCtrl.text.trim().isNotEmpty ||
                                _filterMode != 'ALL'
                            ? context.tr(
                                'Không tìm thấy ghi chú phù hợp',
                                'No matching notes found',
                              )
                            : context.tr(
                                'Chưa có ghi chú nào.\nBấm nút "+" để bắt đầu!',
                                'No notes yet.\nTap "+" to get started!',
                              ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 13.2,
                        ),
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 72),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final note = filtered[idx];
                    final hidden = !np.isNoteSessionUnlocked(note);
                    final active = note.id == activeId;
                    final tagColor = note.colorTag != null
                        ? AppTheme.parseHexColor(note.colorTag!)
                        : null;
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    final accent = tagColor ?? palette.primary;
                    final cardBg = active
                        ? Color.alphaBlend(
                            palette.primary.withValues(alpha: 0.16),
                            palette.glassSurface.withValues(alpha: 0.94),
                          )
                        : tagColor != null
                        ? Color.alphaBlend(
                            tagColor.withValues(alpha: isDark ? 0.14 : 0.08),
                            palette.glassSurface.withValues(alpha: 0.94),
                          )
                        : palette.glassSurface.withValues(alpha: 0.92);

                    return TapScaleEffect(
                      pressedScale: 0.98,
                      onTap: () => _selectNote(note),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: active
                                ? palette.primary.withValues(alpha: 0.65)
                                : tagColor != null
                                ? accent.withValues(alpha: isDark ? 0.42 : 0.34)
                                : palette.glassBorder,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (tagColor != null) ...[
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: tagColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                      ],
                                      if (note.isLocked) ...[
                                        EyeLockIcon(
                                          locked: hidden,
                                          size: 14,
                                          color: hidden
                                              ? palette.danger
                                              : palette.primary,
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Expanded(
                                        child: Text(
                                          hidden
                                              ? context.tr(
                                                  'Ghi chú riêng tư',
                                                  'Private note',
                                                )
                                              : (note.title.trim().isEmpty
                                                    ? context.tr(
                                                        'Chưa có tiêu đề',
                                                        'Untitled',
                                                      )
                                                    : note.title.trim()),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: palette.textPrimary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14.2,
                                            height: 1.25,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    hidden
                                        ? context.tr(
                                            'Nội dung được bảo vệ bởi mật khẩu riêng tư.',
                                            'Content is protected by privacy password.',
                                          )
                                        : (note.plainText.trim().isEmpty
                                              ? context.tr(
                                                  'Ghi chú trống...',
                                                  'Empty note...',
                                                )
                                              : note.plainText.trim()),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 12.2,
                                      height: 1.35,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (note.updatedAt != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: palette.bgMid.withValues(
                                              alpha: 0.6,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: palette.glassBorder
                                                  .withValues(alpha: 0.65),
                                            ),
                                          ),
                                          child: Text(
                                            DateTimeUtils.formatDateDDMMYYYY(
                                              note.updatedAt!.toLocal(),
                                            ),
                                            style: TextStyle(
                                              color: palette.textSecondary,
                                              fontSize: 10.8,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      if (note.isPinned)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: palette.primary.withValues(
                                              alpha: 0.14,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: palette.primary.withValues(
                                                alpha: 0.35,
                                              ),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.push_pin_rounded,
                                                size: 11,
                                                color: palette.primary,
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                context.tr('Đã ghim', 'Pinned'),
                                                style: TextStyle(
                                                  color: palette.primary,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (note.isLocked)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: palette.warning.withValues(
                                              alpha: 0.14,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: palette.warning.withValues(
                                                alpha: 0.35,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            context.tr('Riêng tư', 'Private'),
                                            style: TextStyle(
                                              color: palette.warning,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 30,
                                  ),
                                  tooltip: context.tr(
                                    'Xóa ghi chú',
                                    'Delete note',
                                  ),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: palette.danger,
                                  ),
                                  onPressed: () => _confirmDelete(note),
                                ),
                                PopupMenuButton<String>(
                                  padding: EdgeInsets.zero,
                                  tooltip: context.tr('Tùy chọn', 'Options'),
                                  icon: Icon(
                                    Icons.more_vert_rounded,
                                    size: 18,
                                    color: palette.textSecondary,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 30,
                                  ),
                                  onSelected: (action) {
                                    switch (action) {
                                      case 'PIN':
                                        np.togglePin(note);
                                        break;
                                      case 'WIDGET':
                                        _pinNotesWidget(
                                          featuredNoteId: note.id,
                                          noteTitle: hidden ? null : note.title,
                                          fromPopupMenu: true,
                                        );
                                        break;
                                      case 'LOCK':
                                        _handleLockAction(note, hidden);
                                        break;
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'PIN',
                                      child: Row(
                                        children: [
                                          Icon(
                                            note.isPinned
                                                ? Icons.push_pin_outlined
                                                : Icons.push_pin_rounded,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            note.isPinned
                                                ? context.tr(
                                                    'Bỏ ghim đầu danh sách',
                                                    'Unpin from top',
                                                  )
                                                : context.tr(
                                                    'Ghim lên đầu danh sách',
                                                    'Pin to top',
                                                  ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'WIDGET',
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.add_to_home_screen_rounded,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            context.tr(
                                              'Đưa ra Widget màn hình chính',
                                              'Add to Home Screen Widget',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'LOCK',
                                      child: Row(
                                        children: [
                                          EyeLockIcon(
                                            locked: !hidden && !note.isLocked,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            hidden
                                                ? context.tr(
                                                    'Mở khóa riêng tư',
                                                    'Unlock private note',
                                                  )
                                                : note.isLocked
                                                ? context.tr(
                                                    'Tắt khóa riêng tư',
                                                    'Remove privacy lock',
                                                  )
                                                : context.tr(
                                                    'Khóa riêng tư',
                                                    'Lock privately',
                                                  ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _buildEditorPanel(
    SmartTaskPalette palette,
    NoteProvider np,
    NoteModel? note,
    bool lockedForSession,
  ) {
    if (note == null) {
      return _glassCard(
        palette: palette,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.sticky_note_2_outlined,
                  size: 48,
                  color: palette.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  context.tr(
                    'Chọn hoặc tạo ghi chú mới',
                    'Select or create a note',
                  ),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  context.tr(
                    'Hỗ trợ B, I, U, S, danh sách đánh số, đổi font, cỡ chữ & khóa riêng tư.',
                    'Supports B, I, U, S, numbered lists, fonts, sizing & privacy lock.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _createNewNote,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.tr('Tạo ghi chú mới', 'Create new note')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final activeStyle = _bodyCtrl.activeStyle;

    return _glassCard(
      palette: palette,
      child: Column(
        children: [
          // Top Formatting + Actions Toolbar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: palette.bgMid.withValues(alpha: 0.45),
              border: Border(
                bottom: BorderSide(
                  color: palette.glassBorder.withValues(alpha: 0.65),
                ),
              ),
            ),
            child: HorizontalFadeEdge(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _fontFamilies.contains(_draftFontFamily)
                            ? _draftFontFamily
                            : 'Inter',
                        isDense: true,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        items: _fontFamilies
                            .map(
                              (f) => DropdownMenuItem(value: f, child: Text(f)),
                            )
                            .toList(),
                        onChanged: lockedForSession
                            ? null
                            : (val) {
                                if (val == null) return;
                                setState(() => _draftFontFamily = val);
                                _bodyCtrl.setFontFamily(val);
                                _scheduleSave();
                              },
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<double>(
                        value: _fontSizes.contains(_draftFontSize)
                            ? _draftFontSize
                            : 15,
                        isDense: true,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        items: _fontSizes
                            .map(
                              (s) => DropdownMenuItem(
                                value: s,
                                child: Text('${s.round()}px'),
                              ),
                            )
                            .toList(),
                        onChanged: lockedForSession
                            ? null
                            : (val) {
                                if (val == null) return;
                                setState(() => _draftFontSize = val);
                                _bodyCtrl.setFontSize(val);
                                _scheduleSave();
                              },
                      ),
                    ),
                    const SizedBox(width: 6),
                    _fmtBtn(
                      palette,
                      label: 'B',
                      bold: true,
                      active: activeStyle.bold,
                      onTap: lockedForSession ? null : _bodyCtrl.toggleBold,
                    ),
                    _fmtBtn(
                      palette,
                      label: 'I',
                      italic: true,
                      active: activeStyle.italic,
                      onTap: lockedForSession ? null : _bodyCtrl.toggleItalic,
                    ),
                    _fmtBtn(
                      palette,
                      label: 'U',
                      underline: true,
                      active: activeStyle.underline,
                      onTap: lockedForSession
                          ? null
                          : _bodyCtrl.toggleUnderline,
                    ),
                    _fmtBtn(
                      palette,
                      label: 'S',
                      strike: true,
                      active: activeStyle.strikethrough,
                      onTap: lockedForSession
                          ? null
                          : _bodyCtrl.toggleStrikethrough,
                    ),
                    const SizedBox(width: 4),
                    _iconFmtBtn(
                      palette,
                      icon: Icons.format_list_bulleted_rounded,
                      onTap: lockedForSession
                          ? null
                          : _bodyCtrl.toggleBulletList,
                    ),
                    _iconFmtBtn(
                      palette,
                      icon: Icons.format_list_numbered_rounded,
                      onTap: lockedForSession
                          ? null
                          : _bodyCtrl.toggleNumberedList,
                    ),
                    _iconFmtBtn(
                      palette,
                      icon: Icons.format_align_left_rounded,
                      active: _bodyCtrl.alignment == NoteAlign.left,
                      onTap: lockedForSession
                          ? null
                          : () {
                              _bodyCtrl.setAlignment(NoteAlign.left);
                              _scheduleSave();
                            },
                    ),
                    _iconFmtBtn(
                      palette,
                      icon: Icons.format_align_center_rounded,
                      active: _bodyCtrl.alignment == NoteAlign.center,
                      onTap: lockedForSession
                          ? null
                          : () {
                              _bodyCtrl.setAlignment(NoteAlign.center);
                              _scheduleSave();
                            },
                    ),
                    _iconFmtBtn(
                      palette,
                      icon: Icons.format_align_right_rounded,
                      active: _bodyCtrl.alignment == NoteAlign.right,
                      onTap: lockedForSession
                          ? null
                          : () {
                              _bodyCtrl.setAlignment(NoteAlign.right);
                              _scheduleSave();
                            },
                    ),
                    const SizedBox(width: 6),
                    ..._textColors.map((c) {
                      final swatchColor = c.hex.isEmpty
                          ? palette.textPrimary
                          : AppTheme.parseHexColor(c.hex);
                      return Tooltip(
                        message: context.tr(c.label, c.labelEn),
                        child: GestureDetector(
                          onTap: lockedForSession
                              ? null
                              : () {
                                  _bodyCtrl.setTextColor(
                                    c.hex.isEmpty ? null : c.hex,
                                  );
                                  _scheduleSave();
                                },
                          child: Container(
                            width: 18,
                            height: 18,
                            margin: const EdgeInsets.symmetric(horizontal: 2.5),
                            decoration: BoxDecoration(
                              color: swatchColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: palette.glassBorder,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    _iconFmtBtn(
                      palette,
                      icon: Icons.format_clear_rounded,
                      onTap: lockedForSession
                          ? null
                          : _bodyCtrl.clearFormatting,
                    ),
                    const SizedBox(width: 8),
                    _saveBadge(palette, note.id),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: context.tr(
                        'Tóm tắt ghi chú bằng AI',
                        'Summarize note with AI',
                      ),
                      icon: Icon(
                        Icons.auto_awesome_rounded,
                        size: 19,
                        color: palette.primary,
                      ),
                      onPressed: lockedForSession
                          ? null
                          : () => _summarizeSelectedNote(note, palette),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: context.tr(
                        'Đưa ghi chú ra Widget màn hình chính',
                        'Add note to Home Screen Widget',
                      ),
                      icon: Icon(
                        Icons.add_to_home_screen_rounded,
                        size: 19,
                        color: palette.primary,
                      ),
                      onPressed: () => _pinNotesWidget(
                        featuredNoteId: note.id,
                        noteTitle: lockedForSession ? null : note.title,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: note.isPinned
                          ? context.tr('Bỏ ghim', 'Unpin')
                          : context.tr('Ghim ghi chú', 'Pin note'),
                      icon: Icon(
                        note.isPinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        size: 19,
                        color: note.isPinned
                            ? palette.primary
                            : palette.textSecondary,
                      ),
                      onPressed: () => np.togglePin(note),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: lockedForSession
                          ? context.tr('Mở khóa ghi chú', 'Unlock note')
                          : note.isLocked
                          ? context.tr(
                              'Tắt khóa riêng tư',
                              'Remove privacy lock',
                            )
                          : context.tr('Khóa riêng tư', 'Lock privately'),
                      icon: EyeLockIcon(
                        locked: lockedForSession,
                        size: 19,
                        color: note.isLocked
                            ? palette.warning
                            : palette.textSecondary,
                      ),
                      onPressed: () =>
                          _handleLockAction(note, lockedForSession),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: context.tr('Xóa ghi chú', 'Delete note'),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: palette.danger,
                      ),
                      onPressed: () => _confirmDelete(note),
                    ),
                  ],
                ),
              ),
            ),
          ),

          if (lockedForSession)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      EyeLockIcon(
                        locked: true,
                        size: 40,
                        color: palette.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        context.tr(
                          'Ghi chú đang được khóa riêng tư',
                          'This note is privately locked',
                        ),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.tr(
                          'Nhập mật khẩu tài khoản để xem và chỉnh sửa.',
                          'Enter your account password to view and edit.',
                        ),
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => _handleLockAction(note, true),
                        icon: EyeLockIcon(
                          locked: true,
                          size: 16,
                          color: palette.onPrimary,
                        ),
                        label: Text(
                          context.tr('Mở khóa ghi chú', 'Unlock note'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else ...[
            // Title & Color Tag Strip
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _titleCtrl,
                maxLines: 1,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
                decoration: InputDecoration(
                  hintText: context.tr('Tiêu đề ghi chú...', 'Note title...'),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  hintStyle: TextStyle(color: palette.textTertiary),
                ),
                onChanged: (_) => _scheduleSave(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Text(
                    context.tr('Nhãn màu:', 'Color tag:'),
                    style: TextStyle(
                      color: palette.textTertiary,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ..._noteTagColors.map((hex) {
                    final selected = _draftColorTag == hex;
                    final col = hex == null
                        ? Colors.transparent
                        : AppTheme.parseHexColor(hex);
                    return GestureDetector(
                      onTap: () {
                        setState(() => _draftColorTag = hex);
                        _scheduleSave();
                      },
                      child: Container(
                        width: 16,
                        height: 16,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: col,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected
                                ? palette.textPrimary
                                : palette.glassBorder,
                            width: selected ? 2 : 1.2,
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
            Divider(
              height: 1,
              color: palette.glassBorder.withValues(alpha: 0.5),
            ),

            // Rich Text Editor Field
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: TextField(
                  controller: _bodyCtrl,
                  maxLines: null,
                  expands: true,
                  textAlign: switch (_bodyCtrl.alignment) {
                    NoteAlign.center => TextAlign.center,
                    NoteAlign.right => TextAlign.right,
                    NoteAlign.left => TextAlign.left,
                  },
                  textAlignVertical: TextAlignVertical.top,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: _draftFontSize,
                    fontFamily: NoteSpanStyle(fontFamily: _draftFontFamily)
                        .toTextStyle(null)
                        .fontFamily,
                    height: 1.55,
                  ),
                  decoration: InputDecoration(
                    hintText: context.tr(
                      'Nhập nội dung ghi chú... (Bật danh sách • hoặc 1. trên thanh công cụ)',
                      'Write your note... (Toggle • or 1. list on the toolbar)',
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    hintStyle: TextStyle(color: palette.textTertiary),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _saveBadge(SmartTaskPalette palette, int noteId) {
    final isErr = _saveState == 'error';
    final isBusy = _saveState == 'saving' || _saveState == 'dirty';
    final label = isErr
        ? context.tr('Lỗi · Thử lại', 'Error · Retry')
        : _saveState == 'saving'
        ? context.tr('Đang lưu...', 'Saving...')
        : _saveState == 'dirty'
        ? context.tr('Chờ lưu', 'Pending')
        : context.tr('Đã lưu', 'Saved');
    return InkWell(
      onTap: isErr ? () => _flushSave(noteId) : null,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color:
              (isErr
                      ? palette.danger
                      : isBusy
                      ? palette.primary
                      : palette.textTertiary)
                  .withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: isErr
                ? palette.danger
                : isBusy
                ? palette.primary
                : palette.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _fmtBtn(
    SmartTaskPalette palette, {
    required String label,
    bool bold = false,
    bool italic = false,
    bool underline = false,
    bool strike = false,
    bool active = false,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 3),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? palette.primary.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: active ? palette.primary : palette.textPrimary,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              fontStyle: italic ? FontStyle.italic : FontStyle.normal,
              decoration: underline
                  ? TextDecoration.underline
                  : strike
                  ? TextDecoration.lineThrough
                  : TextDecoration.none,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconFmtBtn(
    SmartTaskPalette palette, {
    required IconData icon,
    bool active = false,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 3),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? palette.primary.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 18,
            color: active ? palette.primary : palette.textPrimary,
          ),
        ),
      ),
    );
  }
}
