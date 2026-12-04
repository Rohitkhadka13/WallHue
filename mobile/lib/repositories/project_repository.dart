import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../models/project.dart';
import '../network/api_client.dart';
import 'api_error_mapper.dart';
import 'exceptions.dart';

/// All project, mask, render, and media calls.
class ProjectRepository {
  ProjectRepository(this._apiClient);

  final ApiClient _apiClient;

  String get baseUrl => _apiClient.baseUrl;

  /// Absolute URL for a project photo, thumbnail, mask, or render.
  String imageUrl(String path) => _apiClient.absoluteUrl(path);

  /// Headers for `CachedNetworkImage`; media routes are authenticated.
  Future<Map<String, String>> imageHeaders() => _apiClient.authHeaders();

  Future<List<Project>> listProjects() {
    return guardApiCall(() async {
      final response = await _apiClient.dio.get<List<dynamic>>('/api/projects');
      return (response.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Project.fromJson)
          .toList(growable: false);
    });
  }

  Future<Project> getProject(String id) {
    return guardApiCall(() async {
      final response = await _apiClient.dio.get<Map<String, dynamic>>(
        '/api/projects/$id',
      );
      return Project.fromJson(_requireJson(response.data));
    });
  }

  Future<Project> createProject({
    required List<int> bytes,
    required String filename,
  }) {
    return guardApiCall(() async {
      final form = FormData.fromMap({
        'photo': MultipartFile.fromBytes(bytes, filename: filename),
      });
      final response = await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/projects',
        data: form,
        options: Options(
          sendTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
      return Project.fromJson(_requireJson(response.data));
    });
  }

  Future<Project> uploadMask(String projectId, List<int> pngBytes) {
    return guardApiCall(() async {
      final form = FormData.fromMap({
        'mask': MultipartFile.fromBytes(pngBytes, filename: 'mask.png'),
      });
      final response = await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/projects/$projectId/mask',
        data: form,
        options: Options(
          sendTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
      return Project.fromJson(_requireJson(response.data));
    });
  }

  Future<RenderJob> createRender(
    String projectId, {
    required String color,
    required double strength,
  }) {
    return guardApiCall(() async {
      final response = await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/projects/$projectId/renders',
        data: {'kind': 'color', 'color': color, 'strength': strength},
        // Rendering happens inside the request; the default 15s is too short.
        options: Options(receiveTimeout: const Duration(seconds: 120)),
      );
      return RenderJob.fromJson(_requireJson(response.data));
    });
  }

  Future<RenderJob> getRender(String id) {
    return guardApiCall(() async {
      final response = await _apiClient.dio.get<Map<String, dynamic>>(
        '/api/renders/$id',
      );
      return RenderJob.fromJson(_requireJson(response.data));
    });
  }

  Future<void> deleteProject(String id) {
    return guardApiCall(() async {
      await _apiClient.dio.delete<void>('/api/projects/$id');
    });
  }

  /// Downloads a protected photo, mask, or render for local decoding/saving.
  Future<Uint8List> downloadImage(String path) {
    return guardApiCall(() async {
      final bytes = await _apiClient.fetchBytes(path);
      if (bytes.isEmpty) {
        throw ClientException('The server returned an empty image.');
      }
      return bytes;
    });
  }

  Map<String, dynamic> _requireJson(Map<String, dynamic>? data) {
    if (data == null) {
      throw ClientException('The server returned an empty response.');
    }
    return data;
  }
}
