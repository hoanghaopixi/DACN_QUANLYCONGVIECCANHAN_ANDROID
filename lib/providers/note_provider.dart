import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../core/utils/api_error_parser.dart';
import '../core/utils/lookup_maps.dart';
import '../data/models/note_models.dart';
import '../data/services/home_widget_sync_service.dart';
import '../data/services/note_service.dart';

class NoteProvider extends ChangeNotifier {
  final NoteService _service = NoteService();

  List<NoteModel> _notes = [];
  HashMap<int, NoteModel> _noteById = HashMap<int, NoteModel>();
  bool _isLoading = false;
  String? _error;
  final Set<int> _unlockedNoteIds = <int>{};
  int? _lastWorkspaceId;
  String? _lastWorkspaceName;
  int? _featuredWidgetNoteId;
  bool _lastIsEnglish = false;
  bool _hasWidgetNotes = false;
  int _sessionEpoch = 0;
  int _workspaceEpoch = 0;
  int _fetchSeq = 0;

  // Pending navigation intent triggered from Android Notes Home Screen Widget
  int? _pendingOpenNoteId;
  bool _pendingCreateNote = false;

  List<NoteModel> get notes => _notes;
  bool get isLoading => _isLoading;
  int? get workspaceId => _lastWorkspaceId;
  int get workspaceEpoch => _workspaceEpoch;
  String? get error => _error;
  Set<int> get unlockedNoteIds => _unlockedNoteIds;
  int? get featuredWidgetNoteId => _featuredWidgetNoteId;
  int? get pendingOpenNoteId => _pendingOpenNoteId;
  bool get pendingCreateNote => _pendingCreateNote;

  void _rebuildNoteIndex() {
    _noteById = LookupMaps.indexBy(_notes, (n) => n.id);
  }

  NoteModel? findNoteById(int? noteId) =>
      noteId == null ? null : _noteById[noteId];

  bool isNoteSessionUnlocked(NoteModel note) {
    return !note.isLocked || _unlockedNoteIds.contains(note.id);
  }

  void unlockNoteForSession(int noteId) {
    if (_unlockedNoteIds.add(noteId)) {
      notifyListeners();
    }
  }

  void requestOpenNoteFromWidget(int noteId) {
    _pendingOpenNoteId = noteId;
    _pendingCreateNote = false;
    notifyListeners();
  }

  Future<int?> lookupWidgetWorkspace(int noteId) async {
    final note = await _service.getNote(noteId);
    // Resolve routing only. Never insert a detail response into another list.
    return note.id == noteId ? note.workspaceId : null;
  }

  void requestCreateNoteFromWidget() {
    _pendingCreateNote = true;
    _pendingOpenNoteId = null;
    notifyListeners();
  }

  ({int? openNoteId, bool createNew}) consumePendingWidgetAction() {
    final res = (
      openNoteId: _pendingOpenNoteId,
      createNew: _pendingCreateNote,
    );
    _pendingOpenNoteId = null;
    _pendingCreateNote = false;
    return res;
  }

  Future<void> syncNoteWidgetNow({
    String? workspaceName,
    int? featuredNoteId,
    bool? isEnglish,
  }) async {
    _lastIsEnglish = isEnglish ?? _lastIsEnglish;
    if (workspaceName != null) {
      _lastWorkspaceName = workspaceName;
    }
    if (featuredNoteId != null) {
      _featuredWidgetNoteId = featuredNoteId;
    }
    await HomeWidgetSyncService.syncNoteWidget(
      notes: _notes,
      workspaceName: _lastWorkspaceName,
      featuredNoteId: _featuredWidgetNoteId,
      isEnglish: _lastIsEnglish,
    );
  }

  void updateWidgetLanguage(bool isEnglish, {required bool signedIn}) {
    if (_lastIsEnglish == isEnglish) return;
    _lastIsEnglish = isEnglish;
    if (signedIn && _hasWidgetNotes) _syncWidgetInBackground();
  }

  void _syncWidgetInBackground() {
    HomeWidgetSyncService.syncNoteWidget(
      notes: _notes,
      workspaceName: _lastWorkspaceName,
      featuredNoteId: _featuredWidgetNoteId,
      isEnglish: _lastIsEnglish,
    );
  }

  Future<void> fetchNotes({
    int? workspaceId,
    String? workspaceName,
    String? search,
  }) async {
    final epoch = _sessionEpoch;
    final fetchSeq = ++_fetchSeq;
    _isLoading = true;
    _error = null;
    if (_lastWorkspaceId != workspaceId) {
      _workspaceEpoch++;
      _lastWorkspaceId = workspaceId;
      _lastWorkspaceName = null;
      _hasWidgetNotes = false;
      _notes = [];
      _noteById.clear();
    }
    if (workspaceName != null) {
      _lastWorkspaceName = workspaceName;
    }
    notifyListeners();
    try {
      final loaded =
          await _service.listNotes(workspaceId: workspaceId, search: search);
      if (epoch != _sessionEpoch || fetchSeq != _fetchSeq) return;
      _notes = loaded;
      _hasWidgetNotes = true;
      _rebuildNoteIndex();
      _syncWidgetInBackground();
    } catch (e) {
      if (epoch == _sessionEpoch && fetchSeq == _fetchSeq) {
        _error = ApiErrorParser.parse(e);
      }
    } finally {
      if (epoch == _sessionEpoch && fetchSeq == _fetchSeq) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<NoteModel?> createNote({
    int? workspaceId,
    String title = 'Ghi chú mới',
    String contentHtml = '',
    String fontFamily = 'Inter',
    int fontSize = 15,
  }) async {
    final session = _sessionEpoch;
    final epoch = _workspaceEpoch;
    final target = workspaceId ?? _lastWorkspaceId;
    try {
      final created = await _service.createNote(
        NoteUpsertRequest(
          workspaceId: target,
          title: title,
          contentHtml: contentHtml,
          fontFamily: fontFamily,
          fontSize: fontSize,
        ),
      );
      if (session != _sessionEpoch) return null;
      // A successful POST still belongs to the caller, not necessarily this view.
      if (epoch != _workspaceEpoch ||
          (_lastWorkspaceId != null &&
              (created.workspaceId ?? target) != _lastWorkspaceId) ||
          _noteById.containsKey(created.id)) {
        return created;
      }
      _notes = [created, ..._notes];
      _rebuildNoteIndex();
      _error = null;
      notifyListeners();
      _syncWidgetInBackground();
      return created;
    } catch (e) {
      if (epoch == _workspaceEpoch) {
        _error = ApiErrorParser.parse(e);
        notifyListeners();
      }
      return null;
    }
  }

  Future<NoteModel?> updateNote(int noteId, NoteUpsertRequest request) async {
    final epoch = _workspaceEpoch;
    if (!_noteById.containsKey(noteId)) return null;
    try {
      final updated = await _service.updateNote(noteId, request);
      if (epoch != _workspaceEpoch) return null;
      _notes = _notes.map((n) => n.id == updated.id ? updated : n).toList();
      _rebuildNoteIndex();
      _error = null;
      notifyListeners();
      _syncWidgetInBackground();
      return updated;
    } catch (e) {
      if (epoch == _workspaceEpoch) {
        _error = ApiErrorParser.parse(e);
        notifyListeners();
      }
      return null;
    }
  }

  Future<bool> deleteNote(int noteId) async {
    final epoch = _workspaceEpoch;
    if (!_noteById.containsKey(noteId)) return false;
    try {
      await _service.deleteNote(noteId);
      if (epoch != _workspaceEpoch) return false;
      _notes = _notes.where((n) => n.id != noteId).toList();
      _rebuildNoteIndex();
      _unlockedNoteIds.remove(noteId);
      if (_featuredWidgetNoteId == noteId) {
        _featuredWidgetNoteId = null;
      }
      _error = null;
      notifyListeners();
      await HomeWidgetSyncService.removeNoteFromWidgetCache(noteId);
      if (epoch != _workspaceEpoch) return false;
      _syncWidgetInBackground();
      return true;
    } catch (e) {
      if (epoch == _workspaceEpoch) {
        _error = ApiErrorParser.parse(e);
        notifyListeners();
      }
      return false;
    }
  }

  Future<NoteModel?> togglePin(NoteModel note) async {
    final epoch = _workspaceEpoch;
    if (!_noteById.containsKey(note.id)) return null;
    try {
      final updated = await _service.togglePin(note.id, !note.isPinned);
      if (epoch != _workspaceEpoch) return null;
      _notes = _notes.map((n) => n.id == updated.id ? updated : n).toList()
        ..sort((a, b) {
          if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
          final bTime = b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final aTime = a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bTime.compareTo(aTime);
        });
      _rebuildNoteIndex();
      notifyListeners();
      _syncWidgetInBackground();
      return updated;
    } catch (e) {
      if (epoch == _workspaceEpoch) {
        _error = ApiErrorParser.parse(e);
        notifyListeners();
      }
      return null;
    }
  }

  Future<NoteModel?> toggleLock(NoteModel note, bool nextLocked) async {
    final epoch = _workspaceEpoch;
    if (!_noteById.containsKey(note.id)) return null;
    try {
      final updated = await _service.toggleLock(note.id, nextLocked);
      if (epoch != _workspaceEpoch) return null;
      _notes = _notes.map((n) => n.id == updated.id ? updated : n).toList();
      _rebuildNoteIndex();
      if (nextLocked) {
        _unlockedNoteIds.remove(note.id);
      } else {
        _unlockedNoteIds.add(note.id);
      }
      notifyListeners();
      _syncWidgetInBackground();
      return updated;
    } catch (e) {
      if (epoch == _workspaceEpoch) {
        _error = ApiErrorParser.parse(e);
        notifyListeners();
      }
      return null;
    }
  }

  void clear() {
    _sessionEpoch++;
    _workspaceEpoch++;
    _fetchSeq++;
    _isLoading = false;
    _notes = [];
    _noteById = HashMap<int, NoteModel>();
    _unlockedNoteIds.clear();
    _error = null;
    _lastWorkspaceId = null;
    _hasWidgetNotes = false;
    _lastWorkspaceName = null;
    _featuredWidgetNoteId = null;
    _pendingOpenNoteId = null;
    _pendingCreateNote = false;
    HomeWidgetSyncService.clearNoteWidget();
    notifyListeners();
  }
}
