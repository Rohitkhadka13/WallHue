import 'dart:async';
import 'dart:io';

import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:dio/dio.dart';

/// Converts transport failures into a user-facing exception.
class NetworkExceptionHandler {
  /// Whether [error] is a connectivity problem rather than an API response.
  static bool isDioNetworkException(DioException error) {
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.connectionError) {
      return true;
    }
    if (error.error is SocketException) {
      return true;
    }
    if (error.error is HandshakeException) {
      return true;
    }
    if (error.error is TimeoutException) {
      return true;
    }
    if (error.message != null) {
      final message = error.message!.toLowerCase();
      if (message.contains('connection refused') ||
          message.contains('network is unreachable') ||
          message.contains('failed host lookup') ||
          message.contains('no address associated with hostname') ||
          message.contains('network failure') ||
          message.contains('failed to fetch') ||
          message.contains('connection error') ||
          message.contains('connection timeout')) {
        return true;
      }
    }
    return false;
  }

  static Future<T> handleDioCall<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (error) {
      if (isDioNetworkException(error)) {
        throw _noInternet(error);
      }
      rethrow;
    } on SocketException {
      throw NoInternetException();
    } on HandshakeException {
      throw NoInternetException();
    } on TimeoutException {
      throw NoInternetException();
    }
  }

  /// Includes the URL the app tried so "no internet" is actionable.
  static NoInternetException _noInternet(DioException error) {
    final target = error.requestOptions.baseUrl;
    final where = target.isEmpty ? 'the server' : target;
    return NoInternetException(
      "Can't reach $where. Check that the backend is running and the device "
      'is on the same Wi-Fi.',
    );
  }
}
