import 'package:dio/dio.dart';
import '../../core/constants/api_constants.dart';
import '../../core/security/input_security_guard.dart';
import '../models/note_models.dart';
import 'api_client.dart';

class NoteService {
  final Dio _dio = ApiClient.instance.dio;

  Future<List<NoteModel>> listNotes({int? workspaceId, String? search}) async {
    final query = <String, dynamic>{};
    if (workspaceId != null) query['workspaceId'] = workspaceId;
    final safeSearch = InputSecurityGuard.sanitizeSearchKeyword(search);
    if (safeSearch != null) {
      query['search'] = safeSearch;
    }
    final res = await _dio.get(ApiConstants.notes, queryParameters: query);
    final raw = res.data as List? ?? [];
    return raw
        .whereType<Map>()
        .map((e) => NoteModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<NoteModel> getNote(int noteId) async {
    final res = await _dio.get('${ApiConstants.notes}/$noteId');
    return NoteModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<NoteModel> createNote(NoteUpsertRequest request) async {
    final res = await _dio.post(ApiConstants.notes, data: request.toJson());
    return NoteModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<NoteModel> updateNote(int noteId, NoteUpsertRequest request) async {
    final res = await _dio.put(
      '${ApiConstants.notes}/$noteId',
      data: request.toJson(),
    );
    return NoteModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> deleteNote(int noteId) async {
    await _dio.delete('${ApiConstants.notes}/$noteId');
  }

  Future<NoteModel> togglePin(int noteId, bool isPinned) async {
    final res = await _dio.patch(
      '${ApiConstants.notes}/$noteId/pin',
      data: {'isPinned': isPinned},
    );
    return NoteModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<NoteModel> toggleLock(int noteId, bool isLocked) async {
    final res = await _dio.patch(
      '${ApiConstants.notes}/$noteId/lock',
      data: {'isLocked': isLocked},
    );
    return NoteModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }
}
