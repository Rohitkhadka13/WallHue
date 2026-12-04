import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ai_home_decor/network/api_client.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/user_repository.dart';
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

Map<String, dynamic> _userJson({String email = 'ada@example.com'}) => {
  'id': 'user-1',
  'email': email,
  'role': 'user',
  'is_active': true,
  'created_at': '2026-01-02T03:04:05Z',
  'last_login_at': null,
};

Map<String, dynamic> _authJson({
  String access = 'access-1',
  String refresh = 'refresh-1',
  String email = 'ada@example.com',
}) => {
  'access_token': access,
  'refresh_token': refresh,
  'token_type': 'bearer',
  'expires_in': 900,
  'refresh_expires_in': 2592000,
  'user': _userJson(email: email),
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
  late UserRepository repository;

  setUp(() {
    store = _MemoryTokenStore();
    final client = ApiClient(tokenStore: store);
    adapter = _RecordingAdapter((_) => _json(_authJson()));
    client.dio.httpClientAdapter = adapter;
    repository = UserRepository(client, tokenStore: store);
  });

  group('login', () {
    test('posts credentials and stores the token pair', () async {
      final auth = await repository.login(
        email: 'ada@example.com',
        password: 'correct horse',
      );

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/api/auth/login');
      expect(request.data, {
        'email': 'ada@example.com',
        'password': 'correct horse',
      });
      expect(request.headers['Authorization'], isNull);
      expect(auth.user.email, 'ada@example.com');
      expect(store.storedAccess, 'access-1');
      expect(store.storedRefresh, 'refresh-1');
    });

    test('surfaces the backend detail for bad credentials', () async {
      adapter.handler = (_) =>
          _json({'detail': 'Invalid email or password'}, 401);

      await expectLater(
        repository.login(email: 'ada@example.com', password: 'wrong'),
        throwsA(
          isA<UnauthorizedException>().having(
            (error) => error.message,
            'message',
            'Invalid email or password',
          ),
        ),
      );
    });
  });

  group('signup', () {
    test('sends a JSON object and stores the returned tokens', () async {
      adapter.handler = (_) =>
          _json(_authJson(access: 'new-access', refresh: 'new-refresh'), 201);

      final auth = await repository.signup(
        email: 'new@example.com',
        password: 'secret123',
      );

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/api/auth/signup');
      expect(request.data, {
        'email': 'new@example.com',
        'password': 'secret123',
      });
      expect(auth.user.email, 'ada@example.com');
      expect(store.storedAccess, 'new-access');
      expect(store.storedRefresh, 'new-refresh');
    });

    test('surfaces a duplicate-email conflict', () async {
      adapter.handler = (_) =>
          _json({'detail': 'An account with this email already exists'}, 409);

      await expectLater(
        repository.signup(email: 'ada@example.com', password: 'secret123'),
        throwsA(
          isA<ClientException>().having(
            (error) => error.message,
            'message',
            'An account with this email already exists',
          ),
        ),
      );
    });
  });

  group('current user', () {
    test('attaches the Bearer access token', () async {
      final access = _jwt(
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );
      store.storedAccess = access;
      store.storedRefresh = 'refresh-1';
      adapter.handler = (_) => _json(_userJson());

      final user = await repository.getUserDetails();

      expect(user.email, 'ada@example.com');
      expect(
        adapter.requests.single.headers['Authorization'],
        'Bearer $access',
      );
    });

    test('maps a 401 with no refresh token to UnauthorizedException', () async {
      store.storedAccess = _jwt(
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );
      adapter.handler = (_) => _json({'detail': 'Not authenticated'}, 401);

      await expectLater(
        repository.getUserDetails(),
        throwsA(isA<UnauthorizedException>()),
      );
      expect(store.storedAccess, isNull);
      expect(store.storedRefresh, isNull);
    });
  });

  group('refresh', () {
    test('retries a 401 once with rotated tokens', () async {
      final oldAccess = _jwt(
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );
      final newAccess = _jwt(
        expiresAt: DateTime.now().add(const Duration(minutes: 15)),
      );
      store.storedAccess = oldAccess;
      store.storedRefresh = 'refresh-1';

      var meCalls = 0;
      var refreshCalls = 0;
      adapter.handler = (options) {
        if (options.path == '/api/auth/me') {
          meCalls++;
          if (options.headers['Authorization'] == 'Bearer $oldAccess') {
            return _json({'detail': 'Not authenticated'}, 401);
          }
          return _json(_userJson());
        }
        if (options.path == '/api/auth/refresh') {
          refreshCalls++;
          expect(options.data, {'refresh_token': 'refresh-1'});
          return _json(_authJson(access: newAccess, refresh: 'refresh-2'));
        }
        fail('Unexpected request ${options.path}');
      };

      final user = await repository.getUserDetails();

      expect(user.email, 'ada@example.com');
      expect(meCalls, 2);
      expect(refreshCalls, 1);
      expect(store.storedAccess, newAccess);
      expect(store.storedRefresh, 'refresh-2');
      expect(
        adapter.requests.last.headers['Authorization'],
        'Bearer $newAccess',
      );
    });

    test('concurrent 401s share a single refresh request', () async {
      final oldAccess = _jwt(
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );
      final newAccess = _jwt(
        expiresAt: DateTime.now().add(const Duration(minutes: 15)),
      );
      store.storedAccess = oldAccess;
      store.storedRefresh = 'refresh-1';

      var refreshCalls = 0;
      adapter.handler = (options) async {
        if (options.path == '/api/auth/refresh') {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return _json(_authJson(access: newAccess, refresh: 'refresh-2'));
        }
        if (options.path == '/api/auth/me') {
          if (options.headers['Authorization'] == 'Bearer $oldAccess') {
            return _json({'detail': 'Not authenticated'}, 401);
          }
          return _json(_userJson());
        }
        fail('Unexpected request ${options.path}');
      };

      final users = await Future.wait([
        repository.getUserDetails(),
        repository.getUserDetails(),
      ]);

      expect(users, hasLength(2));
      expect(refreshCalls, 1);
    });
  });

  test('logout revokes the refresh token and clears local tokens', () async {
    store.storedAccess = 'access-1';
    store.storedRefresh = 'refresh-1';
    adapter.handler = (_) => ResponseBody.fromBytes(
      const [],
      204,
      headers: {
        'content-type': ['application/json'],
      },
    );

    await repository.logout();

    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.path, '/api/auth/logout');
    expect(request.data, {'refresh_token': 'refresh-1'});
    expect(store.storedAccess, isNull);
    expect(store.storedRefresh, isNull);
  });
}
