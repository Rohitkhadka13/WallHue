import 'package:ai_home_decor/network/token_store.dart';
import 'package:dio/dio.dart';
import 'package:jwt_decoder/jwt_decoder.dart';

/// Marks requests that must not carry (or refresh) the access token.
const String skipAuthExtra = 'skip_auth';

/// Retry marker so a failed retry cannot loop.
const String _authRetriedExtra = 'auth_retried';

/// Attaches the Bearer access token and keeps it fresh.
///
/// Refreshes are single-flight so concurrent 401s cannot reuse an
/// already-rotated token.
class TokenInterceptor extends Interceptor {
  TokenInterceptor({
    required Dio dio,
    required TokenStore tokenStore,
    required this.onSessionExpired,
  }) : _dio = dio,
       _tokenStore = tokenStore;

  final Dio _dio;
  final TokenStore _tokenStore;
  final void Function() onSessionExpired;

  Future<String?>? _refreshInFlight;
  bool _sessionExpired = false;

  bool _isPublic(RequestOptions options) =>
      options.extra[skipAuthExtra] == true;

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (_isPublic(options)) return handler.next(options);

    try {
      final access = await _tokenStore.readAccess();
      if (access == null) return handler.next(options);

      // A token was found, so a previous expiry has been resolved.
      _sessionExpired = false;

      var token = access;
      if (_isExpiringSoon(access)) {
        final refreshed = await _refreshAccessToken();
        if (refreshed == null) {
          await _expireSession();
          return handler.reject(_unauthorized(options));
        }
        token = refreshed;
      }

      options.headers['Authorization'] = 'Bearer $token';
      return handler.next(options);
    } catch (error) {
      return handler.reject(
        DioException(
          requestOptions: options,
          error: error,
          type: DioExceptionType.unknown,
        ),
      );
    }
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final isAuthError = err.response?.statusCode == 401;

    if (!isAuthError || _isPublic(options)) return handler.next(err);

    if (options.extra[_authRetriedExtra] == true) {
      await _expireSession();
      return handler.next(err);
    }

    // If another request already refreshed while this one was in flight,
    // retry with the newer token instead of rotating again.
    final current = await _tokenStore.readAccess();
    final alreadyRotated =
        current != null &&
        options.headers['Authorization'] != 'Bearer $current' &&
        !_isExpiringSoon(current);

    final token = alreadyRotated ? current : await _refreshAccessToken();
    if (token == null) {
      await _expireSession();
      return handler.next(err);
    }

    options.headers['Authorization'] = 'Bearer $token';
    options.extra[_authRetriedExtra] = true;

    try {
      final response = await _dio.fetch<dynamic>(options);
      return handler.resolve(response);
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        await _expireSession();
      }
      return handler.next(error);
    }
  }

  bool _isExpiringSoon(String token) {
    try {
      final expiresAt = JwtDecoder.getExpirationDate(token);
      return DateTime.now().isAfter(
        expiresAt.subtract(const Duration(seconds: 30)),
      );
    } catch (_) {
      // Unreadable token: let the refresh endpoint decide.
      return true;
    }
  }

  /// Shares one refresh between all callers; the backend revokes the session
  /// if the same refresh token is presented twice.
  Future<String?> _refreshAccessToken() {
    return _refreshInFlight ??= _performRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
  }

  Future<String?> _performRefresh() async {
    final refresh = await _tokenStore.readRefresh();
    if (refresh == null) return null;

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/auth/refresh',
        data: {'refresh_token': refresh},
        options: Options(extra: {skipAuthExtra: true}),
      );

      final access = response.data?['access_token'];
      final rotated = response.data?['refresh_token'];
      if (access is! String || rotated is! String) return null;

      await _tokenStore.save(access: access, refresh: rotated);
      _sessionExpired = false;
      return access;
    } catch (_) {
      // Any refresh failure (network, 401, storage) means no new token.
      return null;
    }
  }

  Future<void> _expireSession() async {
    if (_sessionExpired) return;
    _sessionExpired = true;
    await _tokenStore.clear();
    onSessionExpired();
  }

  DioException _unauthorized(RequestOptions options) => DioException(
    requestOptions: options,
    response: Response<dynamic>(requestOptions: options, statusCode: 401),
    type: DioExceptionType.badResponse,
  );
}
