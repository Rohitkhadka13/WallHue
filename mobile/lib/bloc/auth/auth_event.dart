part of 'auth_bloc.dart';

@immutable
sealed class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => const [];
}

final class LoadAuthState extends AuthEvent {
  const LoadAuthState();
}

final class LoginUser extends AuthEvent {
  const LoginUser({required this.email, required this.password});

  final String email;
  final String password;

  @override
  List<Object?> get props => [email, password];

  @override
  String toString() => 'LoginUser(email: $email, password: <redacted>)';
}

final class SignUpUser extends AuthEvent {
  const SignUpUser({required this.email, required this.password});

  final String email;
  final String password;

  @override
  List<Object?> get props => [email, password];

  @override
  String toString() => 'SignUpUser(email: $email, password: <redacted>)';
}

/// Clears a visible failure when the user edits the form or switches modes.
final class AuthErrorCleared extends AuthEvent {
  const AuthErrorCleared();
}

final class LogOutUser extends AuthEvent {
  const LogOutUser();
}

/// Raised by the interceptor when refresh fails, so the UI can react without
/// attempting a server logout with an already-invalid token.
final class SessionExpired extends AuthEvent {
  const SessionExpired();
}
