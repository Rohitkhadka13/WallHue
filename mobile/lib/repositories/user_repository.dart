import 'package:ai_home_decor/models/user_model.dart';
import 'package:ai_home_decor/network/api_client.dart';
import 'package:ai_home_decor/network/token_interceptor.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:ai_home_decor/repositories/api_error_mapper.dart';
import 'package:dio/dio.dart';

/// Owns auth calls and token persistence.
class UserRepository {
  UserRepository(this._apiClient, {TokenStore? tokenStore})
    : _tokenStore = tokenStore ?? _apiClient.tokenStore;

  final ApiClient _apiClient;
  final TokenStore _tokenStore;

  /// The address every repository currently uses.
  String get baseUrl => _apiClient.baseUrl;

  Future<bool> hasTokens() async {
    final access = await _tokenStore.readAccess();
    final refresh = await _tokenStore.readRefresh();
    return access != null && refresh != null;
  }

  /// Drops local tokens without calling the backend (expired session).
  Future<void> clearSession() => _tokenStore.clear();

  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    final json = await _postPublic('/api/auth/login', {
      'email': email,
      'password': password,
    });
    return _persistAuth(json);
  }

  Future<AuthResponse> signup({
    required String email,
    required String password,
  }) async {
    final json = await _postPublic('/api/auth/signup', {
      'email': email,
      'password': password,
    });
    return _persistAuth(json);
  }

  Future<UserDetailsResponse> getUserDetails() async {
    final json = await guardApiCall(() async {
      final response = await _apiClient.dio.get<Map<String, dynamic>>(
        '/api/auth/me',
      );
      return response.data ?? <String, dynamic>{};
    });
    return UserDetailsResponse.fromJson(json);
  }

  /// Revokes the refresh token server-side, then clears local tokens even if
  /// the device is offline.
  Future<void> logout() async {
    final refresh = await _tokenStore.readRefresh();
    try {
      if (refresh != null) {
        await _apiClient.dio.post<void>(
          '/api/auth/logout',
          data: {'refresh_token': refresh},
          options: Options(extra: {skipAuthExtra: true}),
        );
      }
    } on DioException {
      // Best effort: local cleanup must still happen.
    } finally {
      await _tokenStore.clear();
    }
  }

  Future<AuthResponse> _persistAuth(Map<String, dynamic> json) async {
    final auth = AuthResponse.fromJson(json);
    await _tokenStore.save(
      access: auth.accessToken,
      refresh: auth.refreshToken,
    );
    return auth;
  }

  Future<Map<String, dynamic>> _postPublic(
    String path,
    Map<String, dynamic> body,
  ) {
    return guardApiCall(() async {
      final response = await _apiClient.dio.post<Map<String, dynamic>>(
        path,
        data: body,
        options: Options(extra: {skipAuthExtra: true}),
      );
      return response.data ?? <String, dynamic>{};
    });
  }
}
