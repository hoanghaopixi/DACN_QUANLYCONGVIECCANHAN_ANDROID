import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/utils/api_error_parser.dart';
import '../../../data/models/team_models.dart';
import '../../../data/services/ai_service.dart';
import '../../../providers/team_provider.dart';
import '../../widgets/ai/ai_privacy_modal.dart';

class TeamAssistantScreen extends StatefulWidget {
  final TeamWorkspaceSummary? workspace;

  const TeamAssistantScreen({super.key, required this.workspace});

  @override
  State<TeamAssistantScreen> createState() => _TeamAssistantScreenState();
}

class _TeamAssistantScreenState extends State<TeamAssistantScreen> {
  static const _autoAddKey = 'smarttask_team_auto_add';
  static const _voice = MethodChannel('com.hhpc.smarttask_android/voice_input');
  final _prompt = TextEditingController();
  final _ai = AiService();
  final _proposals = <Map<String, dynamic>>[];
  bool? _autoAdd;
  bool _busy = false;
  String _message = '';
  String? _savedProjectKey;
  String _error = '';
  bool _accessLocked = false;

  @override
  void initState() {
    super.initState();
    _loadPreference();
  }

  Future<void> _loadPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => _autoAdd = prefs.getBool(_autoAddKey) ?? false);
  }

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  bool get _current {
    if (!mounted) return false;
    final team = context.read<TeamProvider>();
    return team.isTeamMode && team.activeWorkspace?.id == widget.workspace?.id;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy || !_current) return;
    final activeWs = context.read<TeamProvider>().activeWorkspace ?? widget.workspace;
    if (activeWs != null && !activeWs.aiAllowed) {
      setState(() {
        _error = '';
        _accessLocked = true;
      });
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() { _busy = true; _error = ''; _accessLocked = false; });
    try {
      await action();
    } catch (e) {
      if (_current) setState(() => _error = ApiErrorParser.parse(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _analyse() async {
    final result = await _ai.teamAssist(widget.workspace!.id, _prompt.text.trim());
    if (!_current) return;
    final alerts = (result['riskAlerts'] as List? ?? []).map((r) => '• $r');
    setState(() {
      _savedProjectKey = null;
      _message = [result['aiMessage'], ...alerts].whereType<String>().join('\n');
      _proposals.clear();
      for (final issue in (result['proposedIssues'] as List? ?? []).whereType<Map>()) {
        _proposals.add(Map<String, dynamic>.from(issue));
      }
    });
    if (_autoAdd == true && _proposals.isNotEmpty) await _save();
  }

  Future<void> _attach() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowMultiple: true,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'pdf', 'docx', 'xlsx', 'txt'],
    );
    if (!_current || picked == null) return;
    final paths = picked.files.map((f) => f.path).whereType<String>().toList();
    if (paths.isEmpty) return;
    final preview = await _ai.previewScheduleImport(filePaths: paths, prompt: _prompt.text);
    if (!_current) return;
    setState(() {
      _savedProjectKey = null;
      _message = preview.message;
      _proposals.clear();
      for (final entry in preview.entries) {
        _proposals.add({
          'title': entry.title, 'description': entry.note,
          if (entry.startTime.isNotEmpty) 'startTime': entry.startTime,
          if (entry.startTime.isNotEmpty && entry.endTime.isNotEmpty) 'endTime': entry.endTime,
        });
      }
    });
    if (_autoAdd == true && _proposals.isNotEmpty) await _save();
  }

  Future<void> _dictate() async {
    final words = await _voice.invokeMethod<String>('startSystemVoiceDialog', {
      'locale': context.tr('vi-VN', 'en-US'),
      'prompt': context.tr('Mô tả công việc cho nhóm', 'Describe a team issue'),
    });
    if (_current && words != null && words.trim().isNotEmpty) {
      _prompt.text = [_prompt.text.trim(), words.trim()].where((s) => s.isNotEmpty).join(' ');
    }
  }

  Future<void> _save() async {
    final team = context.read<TeamProvider>();
    final ws = widget.workspace!;
    while (_proposals.isNotEmpty && _current) {
      final p = _proposals.first;
      final due = p['dueDate']?.toString();
      await team.createIssue(ws.id, {
        'title': p['title'], 'description': p['description'] ?? '',
        'issueType': p['issueType'] ?? 'TASK', 'priority': p['priority'] ?? 'MEDIUM',
        'boardStatus': 'TODO',
        if (due != null && due.isNotEmpty) 'dueDate': due.contains('T') ? due : '${due}T23:59:00+07:00',
        'assigneeId': ?p['suggestedAssigneeId'], 'storyPoints': ?p['storyPoints'],
        'startTime': ?p['startTime'], 'endTime': ?p['endTime'],
      });
      if (!_current) return;
      setState(() => _proposals.removeAt(0));
    }
    if (!_current) return;
    setState(() {
      _prompt.clear();
      _message = '';
      _savedProjectKey = ws.projectKey;
    });
  }

  @override
  Widget build(BuildContext context) {
    final team = context.watch<TeamProvider>();
    final ws = team.activeWorkspace ?? widget.workspace;
    if (ws == null) return Center(child: Text(context.tr('Hãy chọn hoặc tạo nhóm để dùng trợ lý AI.', 'Select or create a team to use its assistant.')));
    final aiAllowed = ws.aiAllowed;
    final key = _savedProjectKey;
    final message = key == null
        ? _message
        : context.tr('Đã thêm công việc vào bảng $key.', 'Issues added to $key.');
    final error = _accessLocked
        ? context.tr(
            'Trưởng nhóm đã khóa quyền truy cập Trợ lý AI đối với nhóm này.',
            'The team owner has locked AI Assistant access for this workspace.',
          )
        : context.errorText(_error);
    final enabled = !_busy && _autoAdd != null && aiAllowed;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.paddingOf(context).bottom + 12),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.auto_awesome),
            title: Text('AI · ${ws.projectKey}'),
            subtitle: Text(ws.name),
            trailing: OutlinedButton.icon(
              onPressed: () => showTeamAiPrivacyModal(context),
              icon: Icon(
                aiAllowed ? Icons.shield_outlined : Icons.lock_rounded,
                size: 16,
              ),
              label: Text(
                aiAllowed
                    ? '${team.teamWorkspaces.where((w) => w.aiAllowed).length}/${team.teamWorkspaces.isEmpty ? 1 : team.teamWorkspaces.length}'
                    : context.tr('Đã khóa', 'Locked'),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          if (!aiAllowed)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(Icons.lock_rounded, size: 18, color: Theme.of(context).colorScheme.onErrorContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr(
                          'Nhóm "${ws.name}" đang khóa quyền truy cập Trợ lý AI.',
                          'AI Assistant access is locked for "${ws.name}".',
                        ),
                        style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onErrorContainer),
                      ),
                    ),
                    TextButton(
                      onPressed: () => showTeamAiPrivacyModal(context),
                      child: Text(context.tr('Cài đặt quyền', 'Permissions')),
                    ),
                  ],
                ),
              ),
            ),
          Card(child: SwitchListTile.adaptive(
            title: Text(context.tr('Tự động thêm vào nhóm', 'Automatically add to team')),
            value: _autoAdd ?? false,
            onChanged: enabled ? (value) => _run(() async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool(_autoAddKey, value);
              if (_current) setState(() => _autoAdd = value);
            }) : null,
          )),
          const SizedBox(height: 10),
          TextField(controller: _prompt, minLines: 2, maxLines: 5, enabled: enabled,
            decoration: InputDecoration(hintText: context.tr('Mô tả công việc cho nhóm ${ws.projectKey}...', 'Describe issues for ${ws.projectKey}...'))),
          Row(children: [
            IconButton(tooltip: context.tr('Đính kèm tệp', 'Attach files'), onPressed: enabled ? () => _run(_attach) : null, icon: const Icon(Icons.attach_file)),
            IconButton(tooltip: context.tr('Nhập bằng giọng nói', 'Dictate'), onPressed: enabled ? () => _run(_dictate) : null, icon: const Icon(Icons.mic_none)),
            const Spacer(),
            ValueListenableBuilder<TextEditingValue>(valueListenable: _prompt, builder: (_, value, child) => FilledButton(
              onPressed: enabled && value.text.trim().isNotEmpty ? () => _run(_analyse) : null,
              child: Text(context.tr('Phân tích', 'Analyze')))),
          ]),
          if (_busy) const LinearProgressIndicator(),
          if (error.isNotEmpty) Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (message.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(message)),
          for (final p in _proposals) Card(child: ListTile(
            title: Text(p['title']?.toString() ?? ''),
            subtitle: Text([p['description'], if (p['priority'] is String) (context.isEn ? AppStrings.of(context).priorityLabel(p['priority'] as String) : p['priority']), p['suggestedAssigneeName'], p['assigneeReason'], p['dueDate'], p['startTime'], p['endTime']].whereType<String>().where((s) => s.isNotEmpty).join('\n')),
            trailing: IconButton(tooltip: context.tr('Bỏ qua', 'Skip'), onPressed: enabled ? () => setState(() => _proposals.remove(p)) : null, icon: const Icon(Icons.close)),
          )),
          if (_proposals.isNotEmpty) FilledButton(onPressed: enabled ? () => _run(_save) : null,
            child: Text(context.tr('Xác nhận & thêm vào nhóm', 'Confirm & add to team'))),
        ],
      ),
    );
  }
}
