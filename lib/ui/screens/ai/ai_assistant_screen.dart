import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../core/utils/task_rules.dart';
import '../../../data/models/ai_models.dart';
import '../../../data/models/task_models.dart';
import '../../../data/services/ai_service.dart';
import '../../../providers/note_provider.dart';
import '../../../providers/task_provider.dart';
import '../../widgets/ai/ai_privacy_modal.dart';
import '../../widgets/ai/auto_schedule_modal.dart';
import '../../widgets/ai/khung_gio_modal.dart';
import '../../widgets/common/app_animations.dart';
import '../../widgets/common/notification_bell_button.dart';
import '../../widgets/common/workspace_category_dialogs.dart';
import '../../widgets/task/task_form_modal.dart';

class _EditableImportEntry {
  final String key;
  String title;
  String startTime;
  String endTime;
  String note;
  final double confidence;
  final List<ScheduleImportConflict> conflicts;

  _EditableImportEntry({
    required this.key,
    required this.title,
    required this.startTime,
    required this.endTime,
    required this.note,
    required this.confidence,
    required this.conflicts,
  });

  factory _EditableImportEntry.fromEntry(ScheduleImportEntry e) =>
      _EditableImportEntry(
        key: e.key,
        title: e.title,
        startTime: e.startTime,
        endTime: e.endTime,
        note: e.note,
        confidence: e.confidence,
        conflicts: e.conflicts,
      );
}

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  static const MethodChannel _voiceChannel = MethodChannel(
    'com.hhpc.smarttask_android/voice_input',
  );

  final AiService _aiService = AiService();
  final _promptCtrl = TextEditingController();
  final _promptFocusNode = FocusNode();
  final SpeechToText _speech = SpeechToText();

  bool _isListening = false;
  bool _parsing = false;
  bool _importing = false;
  bool _savingTasks = false;
  final Set<AiParseTaskResponse> _savingParsedItems = {};
  final Set<int> _savingActionIndices = {};
  ({String vi, String? en})? _error;
  ({String vi, String? en})? _chatReply;
  List<AiParseTaskResponse> _parsedTasks = [];
  AiNoteSummaryResponse? _noteSummary;

  List<PlatformFile> _attachedFiles = [];
  ScheduleImportPreview? _importPreview;
  List<_EditableImportEntry> _importEntries = [];
  final Map<String, String> _importDecisions =
      {}; // key -> IMPORT | SKIP | REPLACE | MOVE_EXISTING

  static const Map<String, String> _knownAiChatRepliesEn = {
    'Chào bạn! SmartTask AI rất vui được hỗ trợ bạn. Bạn có công việc gì cần mình xếp lịch hôm nay không?':
        'Hello! SmartTask AI is happy to help. What task would you like me to schedule today?',
    'Chào bạn! SmartTask AI đã sẵn sàng hỗ trợ. Hãy nhập hoặc nói cụ thể công việc cần lên lịch nhé (ví dụ: \'Học tiếng Anh lúc 8h tối mai\').':
        'Hello! SmartTask AI is ready to help. Please type or speak a specific task to schedule (e.g., "Study English at 8pm tomorrow").',
    'Mình là trợ lý ảo nên luôn tràn đầy năng lượng để đồng hành cùng bạn nè! Hôm nay bạn có kế hoạch hay công việc gì cần xếp lịch không?':
        'I\'m doing great and ready to help! Do you have any plans or tasks to schedule today?',
    'Mình là SmartTask AI — trợ lý thông minh giúp bạn phân tích và xếp lịch trình cá nhân tối ưu nhất! Bạn muốn thêm công việc gì nào?':
        'I\'m SmartTask AI, your smart assistant for analyzing and optimizing your personal schedule! What task would you like to add?',
    'SmartTask AI chưa nhận diện được công việc cụ thể. Hãy nhập tên việc bạn muốn làm (ví dụ: \'Học tiếng Anh lúc 8h tối mai\').':
        'SmartTask AI could not identify a specific task. Please enter what you want to do (e.g., "Study English at 8pm tomorrow").',
    'SmartTask AI chưa nhận diện được công việc cụ thể. Hãy nhập tên việc cần làm nhé.':
        'SmartTask AI could not identify a specific task. Please enter a clear task to schedule.',
    'SmartTask AI chưa nhận diện được công việc cụ thể. Bạn hãy nhập hoặc nói tên việc cần làm nhé!':
        'SmartTask AI could not identify a specific task. Please type or speak the task you need to do!',
  };

  ({String vi, String? en}) _localizeAiChatReply(String? validation) {
    final trimmed = validation?.trim() ?? '';
    if (trimmed.isEmpty) {
      return (
        vi: 'Chào bạn! SmartTask AI rất vui được hỗ trợ bạn. Bạn có công việc gì cần mình xếp lịch hôm nay không?',
        en: 'Hello! SmartTask AI is happy to help. What task would you like me to schedule today?',
      );
    }
    return (
      vi: trimmed,
      en: _knownAiChatRepliesEn[trimmed] ?? trimmed,
    );
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    _promptFocusNode.dispose();
    _speech.stop();
    super.dispose();
  }

  void _applyRecognizedText(String recognized) {
    final clean = recognized.trim();
    if (clean.isEmpty) return;
    final current = _promptCtrl.text.trim();
    final nextText = current.isEmpty ? clean : '$current $clean';
    setState(() {
      _promptCtrl.text = nextText;
      _promptCtrl.selection = TextSelection.collapsed(offset: nextText.length);
      _error = null;
      _chatReply = null;
    });
  }

  Future<Map<String, dynamic>> _checkNativeVoiceCapabilities() async {
    if (!Platform.isAndroid) {
      return {
        'hasPermission': true,
        'hasRealService': true,
        'hasDialogActivity': false,
        'hasPlayStore': false,
      };
    }
    try {
      final res = await _voiceChannel.invokeMapMethod<String, dynamic>(
        'checkVoiceCapabilities',
      );
      if (res != null) return res;
    } catch (_) {}
    return {
      'hasPermission': true,
      'hasRealService': true,
      'hasDialogActivity': false,
      'hasPlayStore': true,
    };
  }

  Future<String?> _launchSystemVoiceDialog() async {
    try {
      final isEn = mounted && context.isEn;
      final spoken = await _voiceChannel.invokeMethod<String>(
        'startSystemVoiceDialog',
        {
          'locale': isEn ? 'en-US' : 'vi-VN',
          'prompt': isEn
              ? 'Speak the task you want AI Assistant to schedule...'
              : 'Nói công việc bạn muốn Trợ lý AI lập lịch...',
        },
      );
      return spoken;
    } catch (_) {
      return null;
    }
  }

  Future<void> _toggleVoice() async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    if (Platform.isAndroid) {
      final caps = await _checkNativeVoiceCapabilities();
      if (!mounted) return;

      final hasDialogActivity = caps['hasDialogActivity'] == true;
      final hasPlayStore = caps['hasPlayStore'] == true;

      // Nếu thiết bị chưa cài trình nhập liệu giọng nói Google -> hiện prompt cài từ cửa hàng ứng dụng ngay
      if (!hasDialogActivity) {
        await _showInstallGoogleVoicePrompt(hasPlayStore: hasPlayStore);
        return;
      }

      // Gọi trực tiếp trình nhập liệu giọng nói của Google lên luôn
      final isEn = context.isEn;
      setState(() => _isListening = true);
      try {
        final spoken = await _voiceChannel.invokeMethod<String>(
          'startSystemVoiceDialog',
          {
            'locale': isEn ? 'en-US' : 'vi-VN',
            'prompt': isEn
                ? 'Speak the task you want AI Assistant to schedule...'
                : 'Nói công việc bạn muốn Trợ lý AI lập lịch...',
          },
        );
        if (!mounted) return;
        setState(() => _isListening = false);
        if (spoken != null && spoken.trim().isNotEmpty) {
          _applyRecognizedText(spoken);
        }
      } on PlatformException catch (_) {
        if (!mounted) return;
        setState(() => _isListening = false);
        await _showInstallGoogleVoicePrompt(hasPlayStore: hasPlayStore);
      } catch (_) {
        if (mounted) setState(() => _isListening = false);
      }
      return;
    }

    // Fallback cho nền tảng không phải Android
    setState(() => _isListening = true);
    final result = await showSmoothBottomSheet<String>(
      context: context,
      builder: (_) => _VoiceListeningSheet(
        speech: _speech,
        hasDialogFallback: false,
        onLaunchSystemDialog: _launchSystemVoiceDialog,
      ),
    );
    if (!mounted) return;
    setState(() => _isListening = false);

    if (result != null &&
        result != '__NO_ENGINE__' &&
        result.trim().isNotEmpty) {
      _applyRecognizedText(result);
    }
  }

  Future<void> _showInstallGoogleVoicePrompt({
    required bool hasPlayStore,
  }) async {
    final palette = context.palette;
    await showSmoothDialog<void>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.mic_off_rounded, color: palette.warning, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                dlgCtx.tr(
                  'Cài Nhập liệu giọng nói Google',
                  'Install Google Voice Input',
                ),
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          dlgCtx.tr(
            'Thiết bị hiện chưa có trình nhập liệu giọng nói của Google ("Speech Recognition & Synthesis from Google"). Bạn cần cài đặt từ cửa hàng ứng dụng để nói và nhập trực tiếp bằng micro.',
            'This device does not have "Speech Recognition & Synthesis from Google" installed. Install it from the app store to dictate directly using the microphone.',
          ),
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: 13.5,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(),
            child: Text(dlgCtx.tr('Để sau', 'Later')),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dlgCtx).pop();
              FocusScope.of(context).requestFocus(_promptFocusNode);
              showValidationSnackBar(
                context,
                context.tr(
                  'Hãy nhấn biểu tượng Micro trên bàn phím để nhập bằng giọng nói.',
                  'Tap the Microphone icon on your keyboard to dictate.',
                ),
                isError: false,
              );
            },
            child: Text(dlgCtx.tr('Mic bàn phím', 'Keyboard Mic')),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.of(dlgCtx).pop();
              try {
                await _voiceChannel.invokeMethod<bool>(
                  'openGoogleSpeechPlayStore',
                );
              } catch (_) {}
            },
            icon: const Icon(Icons.shop_rounded, size: 17),
            label: Text(
              hasPlayStore
                  ? dlgCtx.tr('Cài từ CH Play', 'Install on Play Store')
                  : dlgCtx.tr('Mở cửa hàng', 'Open Store'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _parsePrompt() async {
    final prompt = _promptCtrl.text.trim();
    if (prompt.isEmpty) {
      final msg = (
        vi: 'Vui lòng nhập mô tả công việc hoặc dùng micro nói nội dung trước khi phân tích.',
        en: 'Please describe a task or use the microphone before analyzing.',
      );
      setState(() {
        _error = msg;
        _chatReply = null;
      });
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    final tp = context.read<TaskProvider>();
    if (!tp.isCurrentWorkspaceAiAllowed) {
      setState(() {
        _chatReply = null;
        _error = (
          vi: 'Không gian hiện tại đang khóa quyền AI. Nhấn "Quyền AI" để mở khóa.',
          en: 'AI access is locked for this workspace. Tap AI Privacy to unlock.',
        );
      });
      return;
    }
    setState(() {
      _parsing = true;
      _error = null;
      _chatReply = null;
      _parsedTasks = [];
      _noteSummary = null;
    });

    if (RegExp(
      r'(tổng hợp|tóm tắt|tổng kết|summarize|summary)[\s\S]{0,30}(ghi chú|notes?)',
      caseSensitive: false,
    ).hasMatch(prompt)) {
      await _runSummarizeNotes(prompt: prompt);
      return;
    }
    try {
      final isoNow = DateTimeUtils.formatIsoNowWithOffset();
      final res = await _aiService.parseTask(
        prompt: prompt,
        currentDateTime: isoNow,
        workspaceId: tp.selectedWorkspaceId,
      );
      final items = res.isValidTask
          ? (res.tasks.isNotEmpty ? res.tasks : [res])
                .where(
                  (t) => t.isValidTask && (t.title?.trim().isNotEmpty ?? false),
                )
                .toList()
          : <AiParseTaskResponse>[];
      if (!res.isValidTask) {
        if (mounted) {
          final valType = (res.validationType ?? '').trim().toUpperCase();
          final validation = res.validationMessage?.trim();
          final isChat = valType == 'CHAT' || valType == 'GREETING';
          setState(() {
            _parsedTasks = const [];
            if (isChat) {
              _chatReply = _localizeAiChatReply(validation);
              _error = null;
            } else {
              _chatReply = null;
              _error = (validation == null || validation.isEmpty)
                  ? (
                      vi: 'SmartTask AI chưa nhận diện được công việc cụ thể. Hãy nhập tên việc cần làm.',
                      en: 'SmartTask AI could not identify a concrete task. Please enter a clear task title.',
                    )
                  : (vi: validation, en: null);
            }
          });
        }
        return;
      }
      if (items.isEmpty) {
        if (mounted) {
          setState(() {
            _parsedTasks = const [];
            _error = null;
            _chatReply = _localizeAiChatReply(res.validationMessage);
          });
        }
        return;
      }
      if (mounted) {
        setState(() => _parsedTasks = items);
        if (tp.autoAddAi &&
            items.isNotEmpty &&
            items.every((t) => t.isValidTask && !t.hasConflict)) {
          var autoSaved = 0;
          String? autoErr;
          for (final item in items) {
            try {
              await _saveParsedTask(
                item,
                silent: true,
                bypassOffHours: true,
                refreshAfter: false,
              );
              autoSaved++;
            } catch (err) {
              autoErr ??= ApiErrorParser.parse(err);
            }
          }
          if (autoSaved > 0) {
            unawaited(tp.refreshTasksOnly());
          }
          if (mounted) {
            if (autoErr != null) {
              setState(() => _error = (vi: autoErr!, en: null));
            }
            if (autoSaved > 0) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    context.tr(
                      'AI đã tự động thêm $autoSaved công việc vào lịch!',
                      'AI automatically added $autoSaved task(s) to your calendar!',
                    ),
                  ),
                ),
              );
              if (autoSaved == items.length) {
                setState(() => _parsedTasks = []);
                _promptCtrl.clear();
              }
            }
          }
        }
      }
    } catch (e) {
      if (mounted)
        setState(() => _error = (vi: ApiErrorParser.parse(e), en: null));
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  Future<void> _runSummarizeNotes({String? prompt}) async {
    final tp = context.read<TaskProvider>();
    if (!tp.isCurrentWorkspaceAiAllowed) {
      setState(() {
        _parsing = false;
        _chatReply = null;
        _error = (
          vi: 'Không gian hiện tại đang khóa quyền AI. Nhấn "Quyền AI" để mở khóa.',
          en: 'AI access is locked for this workspace. Tap AI Privacy to unlock.',
        );
      });
      return;
    }
    setState(() {
      _parsing = true;
      _error = null;
      _chatReply = null;
      _parsedTasks = [];
      _noteSummary = null;
    });
    try {
      final res = await _aiService.summarizeNotes(
        workspaceId: tp.selectedWorkspaceId,
        prompt: prompt,
      );
      if (mounted) {
        setState(() => _noteSummary = res);
      }
    } catch (e) {
      if (mounted)
        setState(() => _error = (vi: ApiErrorParser.parse(e), en: null));
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  Future<void> _saveParsedTask(
    AiParseTaskResponse item, {
    bool useAlternative = false,
    bool silent = false,
    bool bypassOffHours = false,
    bool refreshAfter = true,
  }) async {
    if (!silent && (_savingTasks || _savingParsedItems.contains(item))) return;
    final tp = context.read<TaskProvider>();
    final start = useAlternative && item.suggestedAlternativeStartTime != null
        ? item.suggestedAlternativeStartTime
        : item.startTime;
    final end = useAlternative && item.suggestedAlternativeEndTime != null
        ? item.suggestedAlternativeEndTime
        : item.endTime;

    if (!bypassOffHours && !silent && start != null && start.isNotEmpty) {
      final startDt = DateTimeUtils.parseIsoToLocal(start) ?? DateTime.now();
      final startHm = DateTimeUtils.extractHHmm(start);
      final endHm = DateTimeUtils.extractHHmm(end, fallback: startHm);
      final check = checkWorkHoursConstraint(
        preferences: tp.preferences,
        date: startDt,
        startHHmm: startHm,
        endHHmm: endHm,
        categoryType: item.categoryType,
      );
      if (check.isOutsideWorkHours && mounted) {
        final proceed = await showSmoothDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: ctx.palette.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ctx.tr('Ngoài khung giờ làm việc', 'Outside working hours'),
                  ),
                ),
              ],
            ),
            content: Text(
              ctx.tr(
                '${check.reason}\n\nBạn vẫn muốn lưu công việc "${item.title ?? 'Công việc mới'}" vào khung giờ này chứ?',
                '${check.displayReason(isEnglish: true)}\n\nDo you still want to schedule "${item.title ?? 'New task'}" in this time slot?',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(ctx.tr('Chỉnh lại giờ', 'Adjust time')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(ctx.tr('Đồng ý lưu ngoài giờ', 'Save anyway')),
              ),
            ],
          ),
        );
        if (proceed != true) return;
      }
    }

    final normalizedCategory = normalizeCategoryType(item.categoryType);
    final resolvedQuadrant =
        item.eisenhowerQuadrant ??
        classifyEisenhower(
          title: item.title ?? '',
          note: item.note ?? item.description,
          categoryType: normalizedCategory,
          priority: item.priority,
          date: DateTimeUtils.parseIsoToLocal(start),
          startHHmm: start != null ? DateTimeUtils.extractHHmm(start) : '09:00',
        ).quadrant;

    if (!mounted) return;
    final fallbackTitle = context.tr('Công việc mới', 'New task');
    if (!silent) {
      setState(() {
        _savingParsedItems.add(item);
        _error = null;
      });
    }
    try {
      await tp.createTask(
        TaskModel(
          workspaceId: tp.selectedWorkspaceId ?? tp.resolveTargetWorkspaceId(),
          categoryType: normalizedCategory,
          title: item.title ?? fallbackTitle,
          description: item.note ?? item.description,
          note: item.note ?? item.description,
          priority: item.priority,
          eisenhowerQuadrant: resolvedQuadrant,
          startTime: start,
          endTime: end,
          estimatedDurationMinutes: item.estimatedDurationMinutes,
          isAutoScheduled: true,
        ),
        refreshAfter: refreshAfter,
      );
      if (!silent && mounted) {
        setState(() => _parsedTasks.remove(item));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'Đã thêm "${item.title}" vào lịch!',
                'Added "${item.title}" to calendar!',
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (!silent && mounted) {
        showValidationSnackBar(
          context,
          context.errorText(ApiErrorParser.parse(e)),
        );
      } else {
        rethrow;
      }
    } finally {
      if (!silent && mounted) {
        setState(() => _savingParsedItems.remove(item));
      }
    }
  }

  Future<void> _saveAllParsedTasks() async {
    if (_savingTasks) return;
    if (_parsedTasks.isEmpty) {
      showValidationSnackBar(
        context,
        context.tr(
          'Chưa có công việc nào từ AI để lưu vào lịch.',
          'No AI tasks available to save yet.',
        ),
      );
      return;
    }
    setState(() {
      _savingTasks = true;
      _error = null;
    });
    final tp = context.read<TaskProvider>();
    final items = List<AiParseTaskResponse>.from(_parsedTasks);
    var savedCount = 0;
    final failedItems = <AiParseTaskResponse>[];
    String? firstError;
    try {
      for (final item in items) {
        try {
          await _saveParsedTask(
            item,
            silent: true,
            bypassOffHours: true,
            refreshAfter: false,
          );
          savedCount++;
        } catch (e) {
          failedItems.add(item);
          firstError ??= ApiErrorParser.parse(e);
        }
      }
      if (savedCount > 0) {
        unawaited(tp.refreshTasksOnly());
      }
    } finally {
      if (mounted) {
        setState(() {
          _savingTasks = false;
          _parsedTasks = failedItems;
          if (firstError != null) _error = (vi: firstError, en: null);
        });
      }
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failedItems.isEmpty
                ? context.tr(
                    'Đã lưu $savedCount công việc vào lịch!',
                    'Saved $savedCount tasks to calendar!',
                  )
                : context.tr(
                    'Đã lưu $savedCount/${items.length} công việc. ${firstError ?? ""}',
                    'Saved $savedCount/${items.length} tasks. ${context.errorText(firstError ?? '')}',
                  ),
          ),
        ),
      );
    }
  }

  Future<void> _openTaskEditorForParsed(AiParseTaskResponse item) async {
    final startDt = DateTimeUtils.parseIsoToLocal(item.startTime);
    final startHm = DateTimeUtils.extractHHmm(
      item.startTime,
      fallback: '09:00',
    );
    final endHm = DateTimeUtils.extractHHmm(item.endTime, fallback: '10:00');
    final saved = await showTaskFormModal(
      context,
      initialTitle: item.title,
      initialNote: item.note ?? item.description,
      initialDate: startDt ?? DateTime.now(),
      initialStartHHmm: startHm,
      initialEndHHmm: endHm,
      initialPriority: item.priority,
      initialCategoryType: normalizeCategoryType(item.categoryType),
      initialQuadrant: item.eisenhowerQuadrant,
    );
    if (saved != null && mounted) {
      setState(() => _parsedTasks.remove(item));
    }
  }

  Future<void> _pickAndPreviewImport() async {
    final tp = context.read<TaskProvider>();
    if (!tp.isCurrentWorkspaceAiAllowed) {
      setState(
        () => _error = (
          vi: 'Không gian hiện tại đang khóa quyền AI.',
          en: 'AI access is locked for this workspace.',
        ),
      );
      return;
    }
    final picked = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: [
        'png',
        'jpg',
        'jpeg',
        'webp',
        'pdf',
        'docx',
        'xlsx',
        'txt',
      ],
    );
    if (picked == null || picked.files.isEmpty) return;
    setState(() => _attachedFiles = picked.files);
    await _runScheduleImportPreview();
  }

  Future<void> _runScheduleImportPreview() async {
    final tp = context.read<TaskProvider>();
    final paths = _attachedFiles
        .map((f) => f.path)
        .whereType<String>()
        .where((p) => p.isNotEmpty)
        .toList();
    if (paths.isEmpty) {
      final msg = (
        vi: 'Vui lòng chọn ít nhất 1 tệp ảnh, PDF, Word hoặc Excel trước khi quét lịch.',
        en: 'Please select at least 1 image, PDF, Word, or Excel file first.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }

    setState(() {
      _importing = true;
      _error = null;
      _chatReply = null;
      _importPreview = null;
      _importEntries = [];
    });
    try {
      final preview = await _aiService.previewScheduleImport(
        filePaths: paths,
        prompt: _promptCtrl.text.trim(),
      );
      if (!mounted) return;

      final entries = preview.entries
          .map(_EditableImportEntry.fromEntry)
          .toList();
      final decisions = <String, String>{};
      for (final e in entries) {
        decisions[e.key] = e.conflicts.isNotEmpty ? 'SKIP' : 'IMPORT';
      }

      final targetWsId = tp.resolveTargetWorkspaceId();
      if (tp.autoAddAi &&
          targetWsId != null &&
          tp.isWorkspaceAiAllowed(targetWsId) &&
          entries.isNotEmpty &&
          entries.every((e) => e.conflicts.isEmpty)) {
        final payload = entries
            .map(
              (e) => {
                'key': e.key,
                'action': 'IMPORT',
                'title': e.title,
                'startTime':
                    DateTimeUtils.formatOffsetDateTime(e.startTime) ??
                    e.startTime,
                'endTime':
                    DateTimeUtils.formatOffsetDateTime(e.endTime) ?? e.endTime,
                'note': e.note,
              },
            )
            .toList();
        final res = await _aiService.applyScheduleImport(
          workspaceId: targetWsId,
          decisions: payload,
        );
        unawaited(tp.refreshTasksOnly());
        if (mounted) {
          setState(() {
            _importPreview = null;
            _importEntries = [];
            _attachedFiles = [];
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.tr(
                  'AI đã tự động thêm ${res['imported'] ?? entries.length} mục TKB vào lịch!',
                  'AI automatically imported ${res['imported'] ?? entries.length} schedule item(s)!',
                ),
              ),
            ),
          );
        }
        return;
      }

      setState(() {
        _importPreview = preview;
        _importEntries = entries;
        _importDecisions
          ..clear()
          ..addAll(decisions);
      });
    } catch (e) {
      if (mounted)
        setState(() => _error = (vi: ApiErrorParser.parse(e), en: null));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _addManualImportEntry() {
    final now = DateTime.now();
    final key = 'manual-${now.millisecondsSinceEpoch}';
    final dateDdMmYyyy = DateTimeUtils.formatDateDDMMYYYY(now);
    final entry = _EditableImportEntry(
      key: key,
      title: context.tr('Mục lịch mới', 'New schedule item'),
      startTime:
          DateTimeUtils.normalizeToIsoDateTime(dateDdMmYyyy, '08:00') ?? '',
      endTime:
          DateTimeUtils.normalizeToIsoDateTime(dateDdMmYyyy, '09:30') ?? '',
      note: '',
      confidence: 1.0,
      conflicts: const [],
    );
    setState(() {
      _importPreview ??= ScheduleImportPreview(
        entries: const [],
        sourceName: context.tr('Thủ công', 'Manual'),
        message: context.tr(
          'Đã thêm mục lịch thủ công',
          'Added manual schedule item',
        ),
        modelUsed: 'manual',
      );
      _importEntries.add(entry);
      _importDecisions[key] = 'IMPORT';
    });
  }

  Future<void> _editImportEntry(_EditableImportEntry entry) async {
    final titleCtrl = TextEditingController(text: entry.title);
    final noteCtrl = TextEditingController(text: entry.note);
    var date = DateTimeUtils.parseIsoToLocal(entry.startTime) ?? DateTime.now();
    var startHm = DateTimeUtils.extractHHmm(entry.startTime, fallback: '08:00');
    var endHm = DateTimeUtils.extractHHmm(entry.endTime, fallback: '09:30');
    ({String vi, String? en})? err;

    await showSmoothDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(ctx.tr('Chỉnh sửa mục lịch nhập', 'Edit imported item')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: ctx.tr('Tiêu đề *', 'Title *'),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: ctx,
                            initialDate: date,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null && ctx.mounted) {
                            setDlg(() => date = d);
                          }
                        },
                        icon: const Icon(
                          Icons.calendar_today_rounded,
                          size: 15,
                        ),
                        label: Text(
                          (ctx.isEn
                              ? MaterialLocalizations.of(ctx)
                                    .formatShortDate(date)
                              : DateTimeUtils.formatDateDDMMYYYY(date)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final p = startHm.split(':');
                          final t = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay(
                              hour:
                                  (p.isNotEmpty ? int.tryParse(p[0]) : null) ??
                                  8,
                              minute:
                                  (p.length > 1 ? int.tryParse(p[1]) : null) ??
                                  0,
                            ),
                            builder: (c, child) => MediaQuery(
                              data: MediaQuery.of(c)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: child!,
                            ),
                          );
                          if (t != null && ctx.mounted) {
                            setDlg(
                              () => startHm =
                                  '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
                            );
                          }
                        },
                        child: Text(
                          ctx.tr('Bắt đầu: $startHm', 'Start: $startHm'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final p = endHm.split(':');
                          final t = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay(
                              hour:
                                  (p.isNotEmpty ? int.tryParse(p[0]) : null) ??
                                  9,
                              minute:
                                  (p.length > 1 ? int.tryParse(p[1]) : null) ??
                                  30,
                            ),
                            builder: (c, child) => MediaQuery(
                              data: MediaQuery.of(c)
                                  .copyWith(alwaysUse24HourFormat: true),
                              child: child!,
                            ),
                          );
                          if (t != null && ctx.mounted) {
                            setDlg(
                              () => endHm =
                                  '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
                            );
                          }
                        },
                        child: Text(ctx.tr('Kết thúc: $endHm', 'End: $endHm')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: ctx.tr('Ghi chú', 'Note'),
                  ),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    ctx.tr(err!.vi, err!.en ?? ctx.errorText(err!.vi)),
                    style: TextStyle(color: ctx.palette.danger, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ctx.tr('Hủy', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                final t = titleCtrl.text.trim();
                if (t.isEmpty) {
                  setDlg(
                    () => err = (
                      vi: 'Tiêu đề không được để trống',
                      en: 'Title cannot be empty',
                    ),
                  );
                  return;
                }
                if (DateTimeUtils.parseTimeToMinutes(endHm) <=
                    DateTimeUtils.parseTimeToMinutes(startHm)) {
                  setDlg(
                    () => err = (
                      vi: 'Giờ kết thúc phải lớn hơn giờ bắt đầu',
                      en: 'End time must be after start time',
                    ),
                  );
                  return;
                }
                final dStr = DateTimeUtils.formatDateDDMMYYYY(date);
                setState(() {
                  entry.title = t;
                  entry.note = noteCtrl.text.trim();
                  entry.startTime =
                      DateTimeUtils.normalizeToIsoDateTime(dStr, startHm) ??
                      entry.startTime;
                  entry.endTime =
                      DateTimeUtils.normalizeToIsoDateTime(dStr, endHm) ??
                      entry.endTime;
                });
                Navigator.pop(ctx);
              },
              child: Text(ctx.tr('Lưu mục', 'Save item')),
            ),
          ],
        ),
      ),
    );
    disposeAfterDialogTransition([titleCtrl, noteCtrl]);
  }

  Future<void> _applyImport() async {
    if (_importEntries.isEmpty) {
      showValidationSnackBar(
        context,
        context.tr(
          'Chưa có mục lịch nào để nhập.',
          'No schedule items to import yet.',
        ),
      );
      return;
    }
    final hasAnyActive = _importEntries.any(
      (e) => (_importDecisions[e.key] ?? 'IMPORT') != 'SKIP',
    );
    if (!hasAnyActive) {
      final msg = (
        vi: 'Tất cả mục đang ở trạng thái Bỏ qua. Hãy chọn ít nhất 1 mục để nhập vào lịch.',
        en: 'All items are set to Skip. Select at least 1 item to import.',
      );
      setState(() => _error = msg);
      showValidationSnackBar(context, context.tr(msg.vi, msg.en));
      return;
    }
    for (final e in _importEntries) {
      final act = _importDecisions[e.key] ?? 'IMPORT';
      if (act == 'SKIP') continue;
      final s = DateTimeUtils.parseIsoToLocal(e.startTime);
      final en = DateTimeUtils.parseIsoToLocal(e.endTime);
      if (s != null && en != null && !en.isAfter(s)) {
        setState(
          () => _error = (
            vi: 'Mục "${e.title}" có giờ kết thúc phải lớn hơn giờ bắt đầu.',
            en: 'Item "${e.title}" must end after its start time.',
          ),
        );
        return;
      }
    }

    final tp = context.read<TaskProvider>();
    final targetWsId = tp.resolveTargetWorkspaceId();
    if (targetWsId == null) {
      setState(
        () => _error = (
          vi: 'Không tìm thấy không gian làm việc để lưu lịch.',
          en: 'No workspace found to save schedule.',
        ),
      );
      return;
    }
    if (!tp.isWorkspaceAiAllowed(targetWsId)) {
      setState(
        () => _error = (
          vi: 'Không gian mục tiêu đang khóa quyền AI. Nhấn "Quyền AI" để mở khóa.',
          en: 'Target workspace has AI locked. Tap AI Privacy to unlock.',
        ),
      );
      return;
    }

    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      final decisions = _importEntries.map((e) {
        return {
          'key': e.key,
          'action': _importDecisions[e.key] ?? 'IMPORT',
          'title': e.title,
          'startTime':
              DateTimeUtils.formatOffsetDateTime(e.startTime) ?? e.startTime,
          'endTime': DateTimeUtils.formatOffsetDateTime(e.endTime) ?? e.endTime,
          'note': e.note,
        };
      }).toList();
      final res = await _aiService.applyScheduleImport(
        workspaceId: targetWsId,
        decisions: decisions,
      );
      unawaited(tp.refreshTasksOnly());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'Đã nhập ${res['imported'] ?? 0} lịch • Bỏ qua ${res['skipped'] ?? 0} • Dời lịch cũ ${res['movedExisting'] ?? 0}',
                'Imported ${res['imported'] ?? 0} • Skipped ${res['skipped'] ?? 0} • Moved existing ${res['movedExisting'] ?? 0}',
              ),
            ),
          ),
        );
        setState(() {
          _importPreview = null;
          _importEntries = [];
          _attachedFiles = [];
        });
      }
    } catch (e) {
      if (mounted)
        setState(() => _error = (vi: ApiErrorParser.parse(e), en: null));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _openWorkspaceSelector(TaskProvider tp) async {
    dismissKeyboard(context);
    final effectiveId = tp.selectedWorkspaceId ?? tp.resolveTargetWorkspaceId();
    await showWorkspacePickerSheet(
      context,
      allowAllOption: false,
      currentWorkspaceId: effectiveId,
      onSelected: (wsId) {
        tp.selectWorkspace(wsId);
        String? wsName;
        for (final w in tp.workspaces) {
          if (w.id == wsId) {
            wsName = w.name;
            break;
          }
        }
        context.read<NoteProvider>().fetchNotes(
          workspaceId: wsId,
          workspaceName: wsName,
        );
      },
    );
  }

  Widget _aiQuickToolTile({
    required SmartTaskPalette palette,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
    bool loading = false,
  }) {
    return TapScaleEffect(
      pressedScale: 0.94,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: palette.glassSurface.withValues(alpha: 0.90),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.glassBorder, width: 1.0),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: color),
              )
            else
              Icon(icon, size: 18, color: color),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 11.4,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tp = context.watch<TaskProvider>();
    final aiAllowed = tp.isCurrentWorkspaceAiAllowed;

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listBottomPadding = bottomInset + 20.0;
    final isEn = context.isEn;
    final quickPrompts = isEn
        ? const [
            'Tomorrow 8am team meeting 60 mins',
            'Tonight 7:30pm English study and 9pm reading',
            'Saturday 9am coffee with friends',
          ]
        : const [
            'Sáng mai 8h họp nhóm 60 phút',
            'Tối nay 19h30 học tiếng Anh và 21h đọc sách',
            'Thứ 7 9h đi cà phê với bạn',
          ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => tp.fetchAllData(silent: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, 10, 16, listBottomPadding),
            children: [
              // 1. Unified Compact Top Bar: Workspace picker | Trợ lý AI | AI Privacy | Notifications
              Row(
                children: [
                  IconButton(
                    key: const Key('ai_workspace_button'),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 38,
                    ),
                    tooltip: context.tr(
                      'Chọn không gian làm việc',
                      'Select workspace',
                    ),
                    onPressed: () => _openWorkspaceSelector(tp),
                    icon: Icon(
                      Icons.workspaces_outlined,
                      size: 23,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('Trợ lý AI', 'AI Assistant'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 38,
                    ),
                    tooltip: context.tr('Quyền riêng tư AI', 'AI Privacy'),
                    onPressed: () => showAiPrivacyModal(context),
                    icon: SmoothIconSwap(
                      child: Icon(
                        aiAllowed ? Icons.shield_outlined : Icons.lock_rounded,
                        key: ValueKey<bool>(aiAllowed),
                        size: 21,
                        color: aiAllowed ? palette.primary : palette.warning,
                      ),
                    ),
                  ),
                  const NotificationBellButton(boxed: false, size: 40),
                ],
              ),
              const SizedBox(height: 12),

              SmoothExpandable(
                expanded: !aiAllowed,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: palette.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: palette.warning.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lock_outline_rounded, color: palette.warning),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          context.tr(
                            'Không gian hiện tại đang khóa AI.',
                            'AI is currently locked for this workspace.',
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 36,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => showAiPrivacyModal(context),
                          child: Text(context.tr('Mở khóa', 'Unlock')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 2. Compact 3-Tile Quick AI Tools Strip (matches Tasks/Notes KPI tile geometry)
              Row(
                children: [
                  Expanded(
                    child: _aiQuickToolTile(
                      palette: palette,
                      icon: Icons.auto_fix_high_rounded,
                      label: context.tr('Xếp lịch', 'Auto-Schedule'),
                      color: palette.primary,
                      onTap: () => showAutoScheduleModal(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _aiQuickToolTile(
                      palette: palette,
                      icon: Icons.view_timeline_rounded,
                      label: context.tr('Khung giờ', 'Time Blocks'),
                      color: palette.info,
                      onTap: () => showKhungGioModal(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _aiQuickToolTile(
                      palette: palette,
                      icon: Icons.upload_file_rounded,
                      label: context.tr('Nhập lịch', 'Import'),
                      color: palette.warning,
                      loading: _importing,
                      onTap: _importing ? null : _pickAndPreviewImport,
                    ),
                  ),
                ],
              ),

              if (_attachedFiles.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ..._attachedFiles.map((f) {
                      final lower = f.name.toLowerCase();
                      final isImage =
                          lower.endsWith('.png') ||
                          lower.endsWith('.jpg') ||
                          lower.endsWith('.jpeg') ||
                          lower.endsWith('.webp') ||
                          lower.endsWith('.gif');
                      final filePath = f.path;
                      if (isImage && filePath != null && filePath.isNotEmpty) {
                        return Container(
                          padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
                          decoration: BoxDecoration(
                            color: palette.glassSurface.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: palette.glassBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.file(
                                  File(filePath),
                                  width: 34,
                                  height: 34,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    width: 34,
                                    height: 34,
                                    color: palette.bgMid,
                                    alignment: Alignment.center,
                                    child: Icon(
                                      Icons.image_outlined,
                                      size: 16,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 240,
                                ),
                                child: Text(
                                  f.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                onTap: () => setState(() {
                                  _attachedFiles.remove(f);
                                }),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      return Chip(
                        avatar: const Icon(Icons.attach_file_rounded, size: 15),
                        label: Text(
                          f.name,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        onDeleted: () => setState(() {
                          _attachedFiles.remove(f);
                        }),
                      );
                    }),
                    ActionChip(
                      avatar: const Icon(Icons.autorenew_rounded, size: 15),
                      label: Text(
                        context.tr('Phân tích lại tệp', 'Re-analyze files'),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      onPressed: _importing ? null : _runScheduleImportPreview,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),

              // Prompt Card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.glassSurface.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: palette.glassBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _promptCtrl,
                      focusNode: _promptFocusNode,
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: context.tr(
                          'Mô tả công việc hoặc lịch trình cần xếp...\nVD: Sáng mai 9h họp nhóm 1 tiếng, chiều 15h ôn bài và 19h đi chạy bộ...',
                          'Describe tasks or schedule to plan...\nE.g. Tomorrow 9am team meeting 1h, 3pm study and 7pm jogging...',
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SmoothSwitchTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      dense: true,
                      title: Text(
                        context.tr(
                          'Tự động thêm vào lịch nếu không trùng',
                          'Auto-add to calendar if no conflicts',
                        ),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      value: tp.autoAddAi,
                      activeColor: palette.primary,
                      onChanged: (v) => tp.setAutoAddAi(v),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        IconButton(
                          tooltip: context.tr(
                            'Nhập bằng giọng nói Google',
                            'Google voice input',
                          ),
                          onPressed: _toggleVoice,
                          icon: SmoothIconSwap(
                            child: Icon(
                              _isListening
                                  ? Icons.mic_rounded
                                  : Icons.mic_none_rounded,
                              key: ValueKey<bool>(_isListening),
                              size: 24,
                              color: _isListening
                                  ? palette.danger
                                  : palette.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TapScaleEffect(
                            pressedScale: 0.97,
                            child: SizedBox(
                              height: 44,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(44),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                ),
                                onPressed: _parsing ? null : _parsePrompt,
                                icon: _parsing
                                    ? SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: palette.onPrimary,
                                        ),
                                      )
                                    : const Icon(Icons.auto_awesome_rounded),
                                label: Text(
                                  _parsing
                                      ? context.tr(
                                          'AI đang bóc tách...',
                                          'AI analyzing...',
                                        )
                                      : context.tr(
                                          'Phân tích bằng AI',
                                          'Analyze with AI',
                                        ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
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
              // Compact horizontal quick suggestions strip
              SizedBox(
                height: 36,
                child: HorizontalFadeEdge(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _parsing ? null : () => _runSummarizeNotes(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: palette.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: palette.primary.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.sticky_note_2_outlined,
                                size: 14,
                                color: palette.primary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                context.tr(
                                  'Tổng hợp ghi chú',
                                  'Summarize notes',
                                ),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: palette.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      ...quickPrompts.map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(left: 7),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              _promptCtrl.text = s;
                              _parsePrompt();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: palette.glassSurface.withValues(
                                  alpha: 0.85,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: palette.glassBorder),
                              ),
                              child: Text(
                                s,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              SmoothAnimatedSwitcher(
                child: _noteSummary == null
                    ? const SizedBox.shrink()
                    : Padding(
                        key: ValueKey(
                          'note_summary_${_noteSummary!.noteCount}',
                        ),
                        padding: const EdgeInsets.only(top: 14),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: palette.glassSurface.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: palette.primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.sticky_note_2_outlined,
                                    color: palette.primary,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      context.tr(
                                        'Tổng hợp ${_noteSummary!.noteCount} ghi chú',
                                        _noteSummary!.noteCount == 1
                                            ? 'Summary of one note'
                                            : 'Summary of ${_noteSummary!.noteCount} notes',
                                      ),
                                      style: TextStyle(
                                        color: palette.primary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      dismissKeyboard(context);
                                      setState(() => _noteSummary = null);
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _noteSummary!.summary,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 13,
                                  height: 1.45,
                                ),
                              ),
                              if (_noteSummary!.skippedLockedCount > 0) ...[
                                const SizedBox(height: 6),
                                Text(
                                  context.tr(
                                    'Đã bỏ qua ${_noteSummary!.skippedLockedCount} ghi chú đang khóa riêng tư.',
                                    _noteSummary!.skippedLockedCount == 1
                                        ? 'Skipped one locked private note.'
                                        : 'Skipped ${_noteSummary!.skippedLockedCount} locked private notes.',
                                  ),
                                  style: TextStyle(
                                    color: palette.textTertiary,
                                    fontSize: 11.5,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                              if (_noteSummary!.keyPoints.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                ..._noteSummary!.keyPoints.map(
                                  (pt) => Padding(
                                    padding: const EdgeInsets.only(bottom: 3),
                                    child: Text(
                                      '• $pt',
                                      style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              if (_noteSummary!.actionItems.isNotEmpty) ...[
                                const Divider(height: 18),
                                ..._noteSummary!.actionItems.asMap().entries.map(
                                  (entry) {
                                    final actIdx = entry.key;
                                    final act = entry.value;
                                    final isAdding = _savingActionIndices
                                        .contains(actIdx);
                                    return Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            act.title,
                                            style: TextStyle(
                                              color: palette.textPrimary,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        TextButton.icon(
                                          onPressed: isAdding
                                              ? null
                                              : () async {
                                                  setState(
                                                    () => _savingActionIndices
                                                        .add(actIdx),
                                                  );
                                                  final now = DateTime.now()
                                                      .add(
                                                        const Duration(
                                                          hours: 1,
                                                        ),
                                                      );
                                                  final start = DateTime(
                                                    now.year,
                                                    now.month,
                                                    now.day,
                                                    now.hour,
                                                    0,
                                                  );
                                                  final end = start.add(
                                                    Duration(
                                                      minutes: act
                                                          .estimatedDurationMinutes,
                                                    ),
                                                  );
                                                  try {
                                                    await tp.createTask(
                                                      TaskModel(
                                                        workspaceId:
                                                            tp.selectedWorkspaceId ??
                                                            tp.resolveTargetWorkspaceId(),
                                                        title: act.title,
                                                        priority: act.priority,
                                                        categoryType:
                                                            act.categoryType,
                                                        startTime: DateTimeUtils.normalizeToIsoDateTime(
                                                          DateTimeUtils.formatDateDDMMYYYY(
                                                            start,
                                                          ),
                                                          '${start.hour.toString().padLeft(2, '0')}:00',
                                                        ),
                                                        endTime: DateTimeUtils.normalizeToIsoDateTime(
                                                          DateTimeUtils.formatDateDDMMYYYY(
                                                            end,
                                                          ),
                                                          '${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}',
                                                        ),
                                                        isAutoScheduled: true,
                                                      ),
                                                    );
                                                    if (context.mounted) {
                                                      ScaffoldMessenger.of(
                                                        context,
                                                      ).showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            context.tr(
                                                              'Đã thêm "${act.title}" vào lịch!',
                                                              'Added "${act.title}" to calendar!',
                                                            ),
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  } catch (err) {
                                                    if (context.mounted) {
                                                      showValidationSnackBar(
                                                        context,
                                                        context.errorText(
                                                          ApiErrorParser.parse(
                                                            err,
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  } finally {
                                                    if (mounted) {
                                                      setState(
                                                        () =>
                                                            _savingActionIndices
                                                                .remove(actIdx),
                                                      );
                                                    }
                                                  }
                                                },
                                          icon: isAdding
                                              ? const SizedBox(
                                                  width: 14,
                                                  height: 14,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                              : const Icon(
                                                  Icons
                                                      .add_circle_outline_rounded,
                                                  size: 16,
                                                ),
                                          label: Text(
                                            context.tr('Thêm', 'Add'),
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
              ),

              SmoothExpandable(
                expanded: _chatReply != null,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: palette.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          color: palette.primary,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SmartTask AI',
                                style: TextStyle(
                                  color: palette.primary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _chatReply == null
                                    ? ''
                                    : context.tr(
                                        _chatReply!.vi,
                                        _chatReply!.en ?? _chatReply!.vi,
                                      ),
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 13,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          onPressed: () => setState(() => _chatReply = null),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 17,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              SmoothExpandable(
                expanded: _error != null,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.danger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      (_error == null
                          ? ''
                          : context.tr(
                              _error!.vi,
                              _error!.en ?? context.errorText(_error!.vi),
                            )),
                      style: TextStyle(
                        color: palette.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),

              // Parsed tasks preview
              if (_parsedTasks.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(
                          'Kết quả bóc tách (${_parsedTasks.length})',
                          'Parsed tasks (${_parsedTasks.length})',
                        ),
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    if (_parsedTasks.length > 1)
                      FilledButton.tonalIcon(
                        onPressed: _savingTasks ? null : _saveAllParsedTasks,
                        icon: _savingTasks
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.done_all_rounded, size: 16),
                        label: Text(
                          context.tr('Lưu tất cả', 'Save all'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                ..._parsedTasks.map((item) {
                  final isItemSaving =
                      _savingTasks || _savingParsedItems.contains(item);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.glassSurface.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: item.hasConflict
                            ? palette.warning
                            : palette.primary.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title ?? context.tr('Công việc', 'Task'),
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: palette.primary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                AppStrings.of(context)
                                    .priorityLabel(item.priority),
                                style: TextStyle(
                                  color: palette.primary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_displayScheduleDate(context, item.startTime)} • ${DateTimeUtils.extractHHmm(item.startTime)} - ${DateTimeUtils.extractHHmm(item.endTime)} (${item.estimatedDurationMinutes}${isEn ? 'm' : 'p'})',
                          style: TextStyle(
                            color: palette.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                        if ((item.note ?? item.description ?? '')
                            .isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            item.note ?? item.description ?? '',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        if (item.hasConflict &&
                            item.conflictMessage != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            '⚠️ ${item.conflictMessage}',
                            style: TextStyle(
                              color: palette.warning,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: isItemSaving
                                  ? null
                                  : () => _openTaskEditorForParsed(item),
                              icon: const Icon(Icons.edit_outlined, size: 15),
                              label: Text(
                                context.tr('Sửa chi tiết', 'Edit details'),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (item.hasConflict &&
                                item.suggestedAlternativeStartTime != null) ...[
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: isItemSaving
                                      ? null
                                      : () => _saveParsedTask(
                                            item,
                                            useAlternative: true,
                                          ),
                                  child: Text(
                                    context.tr(
                                      'Dùng ${DateTimeUtils.extractHHmm(item.suggestedAlternativeStartTime)}',
                                      'Use ${DateTimeUtils.extractHHmm(item.suggestedAlternativeStartTime)}',
                                    ),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: FilledButton(
                                onPressed: isItemSaving
                                    ? null
                                    : () => _saveParsedTask(item),
                                child: isItemSaving
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(
                                        context.tr(
                                          'Lưu vào lịch',
                                          'Add to calendar',
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],

              // Schedule Import Preview
              if (_importPreview != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.glassSurface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: palette.primary),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr(
                                    'Xem trước TKB từ ${_importPreview!.sourceName} (${_importEntries.length} mục)',
                                    'Schedule preview from ${_importPreview!.sourceName} (${_importEntries.length} items)',
                                  ),
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                  ),
                                ),
                                if (_importPreview!.modelUsed.isNotEmpty ||
                                    _importPreview!.message.isNotEmpty)
                                  Text(
                                    '${_importPreview!.modelUsed.isNotEmpty ? 'Model: ${_importPreview!.modelUsed} • ' : ''}${_importPreview!.message}',
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _addManualImportEntry,
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: Text(
                              context.tr('Thêm mục', 'Add item'),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ..._importEntries.map((e) {
                        final action = _importDecisions[e.key] ?? 'IMPORT';
                        final hasConflict = e.conflicts.isNotEmpty;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: palette.bgMid.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: hasConflict
                                  ? palette.warning.withValues(alpha: 0.6)
                                  : palette.glassBorder,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      e.title,
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: context.tr('Sửa mục', 'Edit item'),
                                    onPressed: () => _editImportEntry(e),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 17,
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: context.tr(
                                      'Xóa mục',
                                      'Delete item',
                                    ),
                                    onPressed: () => setState(() {
                                      _importEntries.remove(e);
                                      _importDecisions.remove(e.key);
                                    }),
                                    icon: Icon(
                                      Icons.delete_outline,
                                      size: 17,
                                      color: palette.danger,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                '${_displayScheduleDate(context, e.startTime)} • ${DateTimeUtils.extractHHmm(e.startTime)}-${DateTimeUtils.extractHHmm(e.endTime)}',
                                style: TextStyle(
                                  color: palette.primary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                              if (e.note.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    e.note,
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              if (hasConflict) ...[
                                const SizedBox(height: 4),
                                Text(
                                  context.tr(
                                    '⚠️ Trùng ${e.conflicts.length} lịch: ${e.conflicts.map((c) => c.title).join(', ')}',
                                    '⚠️ Conflicts with ${e.conflicts.length}: ${e.conflicts.map((c) => c.title).join(', ')}',
                                  ),
                                  style: TextStyle(
                                    color: palette.warning,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              DropdownButtonFormField<String>(
                                initialValue: action,
                                isDense: true,
                                decoration: InputDecoration(
                                  labelText: context.tr(
                                    'Hành động xử lý',
                                    'Resolution action',
                                  ),
                                  isDense: true,
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: 'IMPORT',
                                    child: Text(
                                      context.tr(
                                        'Nhập vào lịch',
                                        'Import to calendar',
                                      ),
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: 'SKIP',
                                    child: Text(context.tr('Bỏ qua', 'Skip')),
                                  ),
                                  if (hasConflict) ...[
                                    DropdownMenuItem(
                                      value: 'REPLACE',
                                      child: Text(
                                        context.tr(
                                          'Ghi đè lịch trùng',
                                          'Replace conflicting event',
                                        ),
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: 'MOVE_EXISTING',
                                      child: Text(
                                        context.tr(
                                          'Dời lịch cũ sang giờ khác',
                                          'Reschedule existing event',
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _importDecisions[e.key] = v);
                                  }
                                },
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _importing
                                  ? null
                                  : () => setState(() {
                                      _importPreview = null;
                                      _importEntries = [];
                                      _attachedFiles = [];
                                    }),
                              child: Text(context.tr('Hủy bản nhập', 'Cancel')),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              onPressed: _importing ? null : _applyImport,
                              child: Text(
                                context.tr(
                                  'Xác nhận nhập lịch trình',
                                  'Confirm import',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _VoiceListeningSheet extends StatefulWidget {
  final SpeechToText speech;
  final bool hasDialogFallback;
  final Future<String?> Function() onLaunchSystemDialog;

  const _VoiceListeningSheet({
    required this.speech,
    required this.hasDialogFallback,
    required this.onLaunchSystemDialog,
  });

  @override
  State<_VoiceListeningSheet> createState() => _VoiceListeningSheetState();
}

class _VoiceListeningSheetState extends State<_VoiceListeningSheet> {
  bool _listening = false;
  bool _initializing = true;
  String _recognized = '';
  ({String vi, String en})? _statusError;
  double _soundLevel = 0.0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _startListening();
  }

  @override
  void dispose() {
    widget.speech.stop();
    super.dispose();
  }

  Future<void> _startListening() async {
    if (!mounted) return;
    setState(() {
      _initializing = true;
      _statusError = null;
    });

    try {
      final available = await widget.speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'listening') {
            setState(() => _listening = true);
          } else if (status == 'done' || status == 'notListening') {
            setState(() => _listening = false);
            if (_recognized.trim().isNotEmpty && !_closing) {
              _closing = true;
              Future<void>.delayed(const Duration(milliseconds: 280), () {
                if (mounted) {
                  Navigator.of(context).pop(_recognized.trim());
                }
              });
            }
          }
        },
        onError: (err) {
          if (!mounted) return;
          final msg = err.errorMsg.toLowerCase();
          if (msg.contains('not_available') ||
              msg.contains('recognizer') ||
              msg.contains('client')) {
            if (!_closing) {
              _closing = true;
              Navigator.of(context).pop('__NO_ENGINE__');
            }
            return;
          }
          setState(() {
            _listening = false;
            _initializing = false;
            _statusError = msg.contains('no_match') || msg.contains('timeout')
                ? (
                    vi: 'Chưa nghe rõ giọng nói. Nhấn Micro để nói lại nhé.',
                    en: 'Could not hear clearly. Tap the microphone to try again.',
                  )
                : (
                    vi: 'Không thể thu âm (${err.errorMsg}). Hãy thử lại.',
                    en: 'Recording failed. Please try again.',
                  );
          });
        },
      );

      if (!mounted) return;
      if (!available) {
        if (!_closing) {
          _closing = true;
          Navigator.of(context).pop('__NO_ENGINE__');
        }
        return;
      }

      String? targetLocale;
      final wantEn = context.isEn;
      try {
        final locales = await widget.speech.locales();
        for (final loc in locales) {
          final id = loc.localeId.toLowerCase();
          if (wantEn
              ? (id == 'en_us' || id == 'en-us' || id.startsWith('en'))
              : (id == 'vi_vn' || id == 'vi-vn' || id.startsWith('vi'))) {
            targetLocale = loc.localeId;
            break;
          }
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _initializing = false;
        _listening = true;
      });

      await widget.speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: targetLocale,
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
        ),
        onSoundLevelChange: (level) {
          if (!mounted) return;
          final normalized = ((level + 2) / 12).clamp(0.0, 1.0);
          if ((normalized - _soundLevel).abs() > 0.06) {
            setState(() => _soundLevel = normalized);
          }
        },
        onResult: (result) {
          if (!mounted) return;
          setState(() {
            _recognized = result.recognizedWords;
          });
          if (result.finalResult &&
              result.recognizedWords.trim().isNotEmpty &&
              !_closing) {
            _closing = true;
            Navigator.of(context).pop(result.recognizedWords.trim());
          }
        },
      );
    } catch (_) {
      if (mounted && !_closing) {
        _closing = true;
        Navigator.of(context).pop('__NO_ENGINE__');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final pulseScale = _listening ? (1.0 + _soundLevel * 0.28) : 1.0;

    return Container(
      decoration: BoxDecoration(
        color: palette.glassSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: palette.glassBorder)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: palette.textSecondary.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Text(
            _initializing
                ? context.tr(
                    'Đang khởi động Micro...',
                    'Starting microphone...',
                  )
                : (_listening
                      ? context.tr('Đang lắng nghe...', 'Listening...')
                      : context.tr(
                          'Nhấn Micro để nói lại',
                          'Tap microphone to speak again',
                        )),
            style: TextStyle(
              color: _listening ? palette.primary : palette.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _statusError != null
                ? context.tr(_statusError!.vi, _statusError!.en)
                : context.tr(
                    'VD: "Chiều mai 2 giờ họp nhóm Flutter 90 phút"',
                    'E.g. "Tomorrow 2pm Flutter team meeting 90 minutes"',
                  ),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _statusError != null
                  ? palette.danger
                  : palette.textSecondary,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: () {
              if (_listening) {
                widget.speech.stop();
                setState(() => _listening = false);
              } else {
                _startListening();
              }
            },
            child: AnimatedScale(
              scale: pulseScale,
              duration: const Duration(milliseconds: 140),
              child: Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (_listening ? palette.danger : palette.primary)
                      .withValues(alpha: 0.16),
                  border: Border.all(
                    color: _listening ? palette.danger : palette.primary,
                    width: 2,
                  ),
                ),
                child: Icon(
                  _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                  size: 36,
                  color: _listening ? palette.danger : palette.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: palette.bgMid.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.glassBorder),
            ),
            child: Text(
              _recognized.trim().isEmpty
                  ? context.tr(
                      'Nội dung bạn nói sẽ hiện trực tiếp ở đây...',
                      'Your spoken text will appear here...',
                    )
                  : _recognized,
              style: TextStyle(
                color: _recognized.trim().isEmpty
                    ? palette.textSecondary
                    : palette.textPrimary,
                fontSize: 14,
                fontWeight: _recognized.trim().isEmpty
                    ? FontWeight.w400
                    : FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    widget.speech.stop();
                    Navigator.of(context).pop();
                  },
                  child: Text(context.tr('Hủy', 'Cancel')),
                ),
              ),
              if (widget.hasDialogFallback) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      await widget.speech.stop();
                      final spoken = await widget.onLaunchSystemDialog();
                      if (!context.mounted) return;
                      if (spoken != null && spoken.trim().isNotEmpty) {
                        Navigator.of(context).pop(spoken.trim());
                      }
                    },
                    child: const Text('Google Mic'),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: _recognized.trim().isEmpty
                      ? null
                      : () {
                          widget.speech.stop();
                          Navigator.of(context).pop(_recognized.trim());
                        },
                  child: Text(context.tr('Nhập vào', 'Insert')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _displayScheduleDate(BuildContext context, String? iso) {
  final date = DateTimeUtils.parseIsoToLocal(iso);
  return context.isEn && date != null
      ? MaterialLocalizations.of(context).formatShortDate(date)
      : DateTimeUtils.formatIsoToDisplayDate(iso);
}
