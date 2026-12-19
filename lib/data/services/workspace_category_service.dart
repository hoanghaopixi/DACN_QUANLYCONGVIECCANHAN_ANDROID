import 'package:dio/dio.dart';
import '../models/workspace_models.dart';
import 'api_client.dart';

class WorkspaceCategoryService {
  final Dio _dio = ApiClient.instance.dio;

  Future<List<WorkspaceModel>> getWorkspaces() async {
    final res = await _dio.get('/workspaces');
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => WorkspaceModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<WorkspaceModel> createWorkspace(String name,
      {String iconName = 'User'}) async {
    final res = await _dio.post('/workspaces', data: {
      'name': name.trim(),
      'iconName': iconName,
    });
    return WorkspaceModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<WorkspaceModel> updateWorkspace(int id,
      {String? name, bool? aiAllowed}) async {
    final res = await _dio.put('/workspaces/$id', data: {
      if (name != null) 'name': name.trim(),
      'aiAllowed': ?aiAllowed,
    });
    return WorkspaceModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<WorkspaceModel> updateWorkspaceAiPermission(
      int id, bool aiAllowed) async {
    final res = await _dio.put('/workspaces/$id/ai-permission', data: {
      'aiAllowed': aiAllowed,
    });
    return WorkspaceModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<List<WorkspaceModel>> updateWorkspaceAiPermissionsBatch(
      List<int> allowedWorkspaceIds) async {
    final res = await _dio.put('/workspaces/ai-permissions', data: {
      'allowedWorkspaceIds': allowedWorkspaceIds,
    });
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => WorkspaceModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> deleteWorkspace(int id) async {
    await _dio.delete('/workspaces/$id');
  }

  Future<List<CategoryModel>> getCategories({int? workspaceId}) async {
    final res = await _dio.get(
      '/categories',
      queryParameters: {
        'workspaceId': ?workspaceId,
      },
    );
    final list = res.data as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => CategoryModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<CategoryModel> createCategory(CategoryModel category,
      {int? workspaceId}) async {
    final res = await _dio.post(
      '/categories',
      queryParameters: {
        'workspaceId': ?workspaceId,
      },
      data: category.toJson(),
    );
    return CategoryModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<CategoryModel> updateCategory(int id, CategoryModel category) async {
    final res = await _dio.put('/categories/$id', data: category.toJson());
    return CategoryModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> deleteCategory(int id) async {
    await _dio.delete('/categories/$id');
  }
}
