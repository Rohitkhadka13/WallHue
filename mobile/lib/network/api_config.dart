import 'dart:io';

import 'package:dio/dio.dart';

/// Central API base URL.
///
/// [resolve] probes the emulator alias, an `adb reverse` tunnel, and the LAN
/// fallback before the client is created.
class ApiConfig {
  const ApiConfig._();

  /// Compile-time override, e.g.
  /// `flutter run --dart-define=API_BASE=http://192.168.1.10:8000`.
  static const String configured = String.fromEnvironment('API_BASE');

  /// Dev fallback for a physical phone on the same Wi-Fi as this Mac.
  ///
  /// Override with `--dart-define=LAN_BASE=...`.
  static const String lanFallback = String.fromEnvironment(
    'LAN_BASE',
    defaultValue: 'http://192.168.100.124:8000',
  );

  /// Priority order on Android: emulator alias, `adb reverse` tunnel, LAN.
  static List<String> get androidCandidates => const [
    'http://10.0.2.2:8000',
    'http://127.0.0.1:8000',
    lanFallback,
  ];

  static String get baseUrl {
    if (configured.isNotEmpty) return normalize(configured);

    // Android emulators reach the host machine through 10.0.2.2.
    if (Platform.isAndroid) return 'http://10.0.2.2:8000';
    return 'http://127.0.0.1:8000';
  }

  /// Kept short so a slow probe does not delay the first frame.
  static const Duration _probeTimeout = Duration(milliseconds: 900);

  /// Resolves the API base URL, probing Android candidates for `/health`.
  static Future<String> resolve() async {
    if (configured.isNotEmpty) return normalize(configured);
    if (!Platform.isAndroid) return baseUrl;

    final reachable = await _firstReachable(androidCandidates);
    return reachable ?? baseUrl;
  }

  /// Probes every candidate at once and keeps the priority order for the
  /// result, so the first reachable candidate wins without a serial wait.
  static Future<String?> _firstReachable(List<String> candidates) async {
    final results = await Future.wait(
      candidates.map(
        (candidate) => isReachable(candidate, timeout: _probeTimeout),
      ),
    );

    for (var index = 0; index < candidates.length; index++) {
      if (results[index]) return candidates[index];
    }
    return null;
  }

  /// Quick check used by startup discovery.
  ///
  /// `/health` is public, so this needs no credentials.
  static Future<bool> isReachable(
    String url, {
    Duration timeout = const Duration(milliseconds: 1500),
  }) async {
    final normalized = normalize(url);
    final dio = Dio(
      BaseOptions(
        baseUrl: normalized,
        connectTimeout: timeout,
        sendTimeout: timeout,
        receiveTimeout: timeout,
        validateStatus: (status) => status == 200,
      ),
    );

    try {
      final response = await dio.get<dynamic>('/health');
      return response.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      dio.close(force: true);
    }
  }

  /// Accepts `host:port` as well as a full URL and strips trailing slashes.
  static String normalize(String raw) {
    var value = raw.trim();
    if (value.isEmpty) {
      throw const FormatException('Enter a server address.');
    }
    if (!value.contains('://')) value = 'http://$value';

    final uri = Uri.tryParse(value);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const FormatException(
        'Use an address like http://192.168.1.10:8000.',
      );
    }
    if (uri.path.isNotEmpty && uri.path != '/') {
      throw const FormatException(
        'Enter only the server address, for example http://192.168.1.10:8000.',
      );
    }

    final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    final port = uri.hasPort ? ':${uri.port}' : '';
    return '${uri.scheme}://$host$port';
  }
}
