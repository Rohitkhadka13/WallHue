import 'package:dio/dio.dart';

import '../network/network_exception_handler.dart';
import 'exceptions.dart';

/// Shared Dio error translation for every repository.
Future<T> guardApiCall<T>(Future<T> Function() call) async {
  try {
    return await NetworkExceptionHandler.handleDioCall(call);
  } on DioException catch (error) {
    throw mapDioException(error);
  }
}

Exception mapDioException(DioException error) {
  final status = error.response?.statusCode;
  final detail = fastApiDetail(error.response?.data);

  switch (status) {
    case 401:
      return UnauthorizedException(
        detail ?? 'Your session has expired. Please sign in again.',
      );
    case 403:
      return ClientException(detail ?? 'This account is not allowed.');
    case 404:
      return ClientException(detail ?? 'That item could not be found.');
    case 409:
      return ClientException(
        detail ?? 'An account with this email already exists.',
      );
    case 413:
      return ClientException(detail ?? 'That file is too large.');
    case 422:
      return ClientException(detail ?? 'Please check the details you entered.');
    case 429:
      return ClientException(
        detail ?? 'Too many attempts. Please try again later.',
      );
    case final int code when code >= 500:
      return ServerErrorException(
        detail ?? 'The server could not complete the request.',
      );
    default:
      return ClientException(detail ?? 'Request failed. Please try again.');
  }
}

/// FastAPI sends `{"detail": "..."}`; validation errors send a list of
/// `{loc, msg, type}` objects under `detail`.
String? fastApiDetail(dynamic data) {
  if (data is! Map) return null;

  final detail = data['detail'];
  if (detail is String && detail.isNotEmpty) return detail;

  if (detail is List && detail.isNotEmpty) {
    final first = detail.first;
    if (first is Map && first['msg'] is String) {
      return first['msg'] as String;
    }
  }
  return null;
}
