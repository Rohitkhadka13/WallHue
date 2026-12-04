import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ai_home_decor/network/api_client.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryTokenStore extends TokenStore {
  String? storedAccess;
  String? storedRefresh;

  @override
  Future<String?> readAccess() async => storedAccess;

  @override
  Future<String?> readRefresh() async => storedRefresh;

  @override
  Future<void> save({required String access, required String refresh}) async {
    storedAccess = access;
    storedRefresh = refresh;
  }

  @override
  Future<void> clear() async {
    storedAccess = null;
    storedRefresh = null;
  }
}

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this.handler);

  FutureOr<ResponseBody> Function(RequestOptions options) handler;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int status = 200]) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      'content-type': ['application/json'],
    },
  );
}

Map<String, dynamic> _projectJson({
  String id = 'project-1',
  String? maskUrl,
  List<Map<String, dynamic>> renders = const [],
}) => {
  'id': id,
  'width': 800,
  'height': 600,
  'photo_url': '/api/media/projects/$id/photo.jpg',
  'thumb_url': '/api/media/projects/$id/thumb.jpg',
  'mask_url': maskUrl,
  'created_at': '2026-01-02T03:04:05Z',
  'renders': renders,
};

Map<String, dynamic> _renderJson({String id = 'render-1'}) => {
  'id': id,
  'project_id': 'project-1',
  'kind': 'color',
  'status': 'done',
  'params': {'kind': 'color', 'color': '#C0603C', 'strength': 1.0},
  'result_url': '/api/media/projects/project-1/renders/$id.jpg',
  'error': null,
  'completed_at': '2026-01-02T03:05:05Z',
};

/// Builds an unsigned JWT-shaped token; the interceptor only reads `exp`.
String _jwt({required DateTime expiresAt}) {
  String encode(Map<String, dynamic> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final header = encode({'alg': 'HS256', 'typ': 'JWT'});
  final payload = encode({
    'sub': 'user-1',
    'type': 'access',
    'iat': now,
    'exp': expiresAt.millisecondsSinceEpoch ~/ 1000,
  });
  return '$header.$payload.signature';
}

void main() {
  late _MemoryTokenStore store;
  late _RecordingAdapter adapter;
  late ProjectRepository repository;

  setUp(() {
    store = _MemoryTokenStore()
      ..storedAccess = _jwt(
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      )
      ..storedRefresh = 'refresh-1';
    final client = ApiClient(tokenStore: store);
    adapter = _RecordingAdapter((_) => _json(_projectJson()));
    client.dio.httpClientAdapter = adapter;
    repository = ProjectRepository(client);
  });

  group('projects', () {
    test('lists projects with the Bearer token and parses renders', () async {
      adapter.handler = (_) => _json([
        _projectJson(
          renders: [
            {..._renderJson(), 'status': 'done'},
          ],
        ),
      ]);

      final projects = await repository.listProjects();

      final request = adapter.requests.single;
      expect(request.method, 'GET');
      expect(request.path, '/api/projects');
      expect(request.headers['Authorization'], 'Bearer ${store.storedAccess}');
      expect(projects, hasLength(1));
      expect(projects.single.id, 'project-1');
      expect(projects.single.thumbUrl, contains('/thumb.jpg'));
      expect(projects.single.renders.single.isDone, isTrue);
    });

    test('uploads the photo as multipart form data', () async {
      adapter.handler = (_) => _json(_projectJson(), 201);

      final project = await repository.createProject(
        bytes: [1, 2, 3, 4],
        filename: 'room.jpg',
      );

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/api/projects');
      final form = request.data as FormData;
      expect(form.files, hasLength(1));
      expect(form.files.single.key, 'photo');
      expect(form.files.single.value.filename, 'room.jpg');
      expect(project.id, 'project-1');
    });

    test('uploads the mask as the mask field', () async {
      adapter.handler = (_) => _json(_projectJson(maskUrl: '/mask.png'));

      final project = await repository.uploadMask('project-1', [9, 9, 9]);

      final request = adapter.requests.single;
      expect(request.path, '/api/projects/project-1/mask');
      final form = request.data as FormData;
      expect(form.files.single.key, 'mask');
      expect(form.files.single.value.filename, 'mask.png');
      expect(project.hasMask, isTrue);
    });

    test('deletes a project and accepts the empty 204 response', () async {
      adapter.handler = (_) => ResponseBody.fromBytes([], 204);

      await repository.deleteProject('project-1');

      final request = adapter.requests.single;
      expect(request.method, 'DELETE');
      expect(request.path, '/api/projects/project-1');
    });
  });

  group('renders', () {
    test('posts color params with a render-length timeout', () async {
      adapter.handler = (_) => _json(_renderJson(), 201);

      final render = await repository.createRender(
        'project-1',
        color: '#C0603C',
        strength: 0.8,
      );

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/api/projects/project-1/renders');
      expect(request.data, {
        'kind': 'color',
        'color': '#C0603C',
        'strength': 0.8,
      });
      expect(
        request.receiveTimeout,
        greaterThanOrEqualTo(const Duration(seconds: 90)),
      );
      expect(render.isDone, isTrue);
    });
  });

  group('media', () {
    test('downloads protected image bytes with the Bearer token', () async {
      adapter.handler = (_) => ResponseBody.fromBytes(
        [0xFF, 0xD8, 0xFF, 0xE0],
        200,
        headers: {
          'content-type': ['image/jpeg'],
        },
      );

      final bytes = await repository.downloadImage(
        '/api/media/projects/project-1/photo.jpg',
      );

      expect(bytes, equals([0xFF, 0xD8, 0xFF, 0xE0]));
      expect(
        adapter.requests.single.headers['Authorization'],
        'Bearer ${store.storedAccess}',
      );
    });

    test('exposes absolute image URLs for the authenticated base URL', () {
      expect(
        repository.imageUrl('/api/media/projects/project-1/thumb.jpg'),
        'http://127.0.0.1:8000/api/media/projects/project-1/thumb.jpg',
      );
      expect(
        repository.imageUrl('https://cdn.example.com/thumb.jpg'),
        'https://cdn.example.com/thumb.jpg',
      );
    });
  });

  test('maps a 401 to UnauthorizedException', () async {
    adapter.handler = (_) => _json({'detail': 'Not authenticated'}, 401);

    await expectLater(
      repository.listProjects(),
      throwsA(
        isA<UnauthorizedException>().having(
          (error) => error.message,
          'message',
          'Not authenticated',
        ),
      ),
    );
  });
}
