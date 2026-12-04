import 'package:ai_home_decor/models/user_model.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/user_repository.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'auth_event.dart';
part 'auth_state.dart';

/// Session flow: login, signup, restore, and logout.
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc({required UserRepository userRepository})
    : _userRepository = userRepository,
      super(const AuthInitial()) {
    on<LoadAuthState>(_onLoadAuthState);
    on<LoginUser>(_onLogin);
    on<SignUpUser>(_onSignUp);
    on<AuthErrorCleared>(_onErrorCleared);
    on<LogOutUser>(_onLogout);
    on<SessionExpired>(_onSessionExpired);
  }

  final UserRepository _userRepository;

  Future<void> _onLoadAuthState(
    LoadAuthState event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthCheckingSession());
    try {
      if (!await _userRepository.hasTokens()) {
        emit(const AuthUnauthenticated());
        return;
      }

      final user = await _userRepository.getUserDetails();
      emit(AuthAuthenticated(userData: user));
    } on UnauthorizedException {
      // The interceptor already cleared the stale token pair.
      emit(const AuthUnauthenticated());
    } catch (error) {
      emit(AuthFailure(_messageFor(error)));
    }
  }

  Future<void> _onLogin(LoginUser event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    try {
      final auth = await _userRepository.login(
        email: event.email,
        password: event.password,
      );
      emit(AuthAuthenticated(userData: auth.user));
    } catch (error) {
      emit(AuthFailure(_messageFor(error)));
    }
  }

  Future<void> _onSignUp(SignUpUser event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    try {
      final auth = await _userRepository.signup(
        email: event.email,
        password: event.password,
      );
      emit(AuthAuthenticated(userData: auth.user));
    } catch (error) {
      emit(AuthFailure(_messageFor(error)));
    }
  }

  void _onErrorCleared(AuthErrorCleared event, Emitter<AuthState> emit) {
    if (state is AuthFailure) emit(const AuthUnauthenticated());
  }

  Future<void> _onLogout(LogOutUser event, Emitter<AuthState> emit) async {
    emit(const AuthLoading());
    try {
      await _userRepository.logout();
    } catch (_) {
      // The repository clears local tokens even if revocation fails.
    } finally {
      emit(const AuthUnauthenticated());
    }
  }

  Future<void> _onSessionExpired(
    SessionExpired event,
    Emitter<AuthState> emit,
  ) async {
    await _userRepository.clearSession();
    emit(const AuthUnauthenticated());
  }

  String _messageFor(Object error) {
    return switch (error) {
      UnauthorizedException(:final message) => message,
      ClientException(:final message) => message,
      ServerErrorException(:final message) => message,
      NoInternetException(:final message) => message,
      _ => 'Something went wrong. Please try again.',
    };
  }
}
