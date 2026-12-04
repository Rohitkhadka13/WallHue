import 'dart:typed_data';

import 'package:ai_home_decor/network/api_config.dart';
import 'package:ai_home_decor/network/token_interceptor.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:dio/dio.dart';

/// HTTP client for the authenticated API.
class ApiClient {
  ApiClient({
    TokenStore? tokenStore,
    String? baseUrl,
    void Function()? onSessionExpired,
  }) : tokenStore = tokenStore ?? TokenStore() {
    dio = Dio(
      BaseOptions(
        baseUrl: baseUrl ?? ApiConfig.baseUrl,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        // Fail fast when the network is wrong; uploads and downloads override
        // these timeouts.
        connectTimeout: const Duration(seconds: 5),
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );

    dio.interceptors.add(
      TokenInterceptor(
        dio: dio,
        tokenStore: this.tokenStore,
        onSessionExpired: onSessionExpired ?? () {},
      ),
    );
  }

  final TokenStore tokenStore;
  late final Dio dio;

  String get baseUrl => dio.options.baseUrl;

  /// Changes the server for every call.
  void setBaseUrl(String url) {
    dio.options.baseUrl = ApiConfig.normalize(url);
  }

  /// Turns a relative media path into a URL the image widgets can load.
  String absoluteUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    return path.startsWith('/') ? '$baseUrl$path' : '$baseUrl/$path';
  }

  /// Headers for `CachedNetworkImage`: media routes are protected too.
  Future<Map<String, String>> authHeaders() async {
    final access = await tokenStore.readAccess();
    if (access == null) return const {};
    return {'Authorization': 'Bearer $access'};
  }

  /// Downloads protected media through the authenticated Dio instance.
  Future<Uint8List> fetchBytes(
    String path, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final response = await dio.get<dynamic>(
      path,
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: timeout,
      ),
    );

    final data = response.data;
    if (data is Uint8List) return data;
    if (data is List<int>) return Uint8List.fromList(data);
    if (data is List) return Uint8List.fromList(data.cast<int>());
    return Uint8List(0);
  }
}
