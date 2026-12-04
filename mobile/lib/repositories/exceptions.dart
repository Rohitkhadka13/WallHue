class ServerErrorException implements Exception {
  final String message;

  ServerErrorException([this.message = "A server error occurred"]);

  @override
  String toString() => "ServerErrorException: $message";
}

class ClientException implements Exception {
  final String message;
  ClientException(this.message);

  @override
  String toString() => message;
}

/// Raised for HTTP 401 so callers can distinguish an expired session.
class UnauthorizedException implements Exception {
  final String message;
  UnauthorizedException([
    this.message = 'Your session has expired. Please sign in again.',
  ]);

  @override
  String toString() => message;
}

class NoInternetException implements Exception {
  final String message;
  NoInternetException([
    this.message =
        'No internet connection. Please check your network and try again.',
  ]);

  @override
  String toString() => message;
}

/// A short message suitable for a snackbar or error card.
String apiErrorMessage(Object error) {
  return switch (error) {
    ServerErrorException(:final message) => message,
    ClientException(:final message) => message,
    UnauthorizedException(:final message) => message,
    NoInternetException(:final message) => message,
    _ => error.toString(),
  };
}
