import 'package:ai_home_decor/bloc/auth/auth_bloc.dart';
import 'package:ai_home_decor/core/theme.dart';
import 'package:ai_home_decor/features/auth/auth_screen.dart';
import 'package:ai_home_decor/models/user_model.dart';
import 'package:ai_home_decor/network/api_client.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/user_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryTokenStore extends TokenStore {
  @override
  Future<String?> readAccess() async => null;

  @override
  Future<String?> readRefresh() async => null;

  @override
  Future<void> save({required String access, required String refresh}) async {}

  @override
  Future<void> clear() async {}
}

class _FakeUserRepository extends UserRepository {
  _FakeUserRepository() : super(ApiClient(tokenStore: _MemoryTokenStore()));

  int loginCalls = 0;
  int signupCalls = 0;
  String? lastEmail;
  String? lastPassword;
  Object? loginError;
  Object? signupError;

  AuthResponse _response(String email) {
    return AuthResponse(
      accessToken: 'access-1',
      refreshToken: 'refresh-1',
      tokenType: 'bearer',
      expiresIn: 900,
      refreshExpiresIn: 2592000,
      user: UserDetailsResponse(
        id: 'user-1',
        email: email,
        role: 'user',
        isActive: true,
      ),
    );
  }

  @override
  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    loginCalls++;
    lastEmail = email;
    lastPassword = password;
    if (loginError != null) throw loginError!;
    return _response(email);
  }

  @override
  Future<AuthResponse> signup({
    required String email,
    required String password,
  }) async {
    signupCalls++;
    lastEmail = email;
    lastPassword = password;
    if (signupError != null) throw signupError!;
    return _response(email);
  }
}

Future<AuthBloc> _pumpScreen(
  WidgetTester tester,
  _FakeUserRepository repository,
) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final bloc = AuthBloc(userRepository: repository);
  addTearDown(bloc.close);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: RepositoryProvider<UserRepository>.value(
        value: repository,
        child: BlocProvider<AuthBloc>.value(
          value: bloc,
          child: const AuthScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return bloc;
}

Future<void> _tapSubmit(WidgetTester tester) async {
  final submit = find.byKey(const Key('auth-submit'));
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

Future<void> _enableSignUp(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('auth-mode-signup')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sign in sends trimmed credentials to the repository', (
    tester,
  ) async {
    final repository = _FakeUserRepository();
    final bloc = await _pumpScreen(tester, repository);

    await tester.enterText(
      find.byKey(const Key('auth-email')),
      '  ada@example.com  ',
    );
    await tester.enterText(
      find.byKey(const Key('auth-password')),
      'correct horse',
    );
    await _tapSubmit(tester);

    expect(repository.loginCalls, 1);
    expect(repository.lastEmail, 'ada@example.com');
    expect(repository.lastPassword, 'correct horse');
    expect(bloc.state, isA<AuthAuthenticated>());
  });

  testWidgets('sign in blocks empty fields', (tester) async {
    final repository = _FakeUserRepository();
    await _pumpScreen(tester, repository);

    await _tapSubmit(tester);

    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(repository.loginCalls, 0);
  });

  testWidgets('sign up sends credentials and authenticates', (tester) async {
    final repository = _FakeUserRepository();
    final bloc = await _pumpScreen(tester, repository);

    await _enableSignUp(tester);
    expect(find.byKey(const Key('auth-confirm')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'new@example.com',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'secret123');
    await tester.enterText(find.byKey(const Key('auth-confirm')), 'secret123');
    await _tapSubmit(tester);

    expect(repository.signupCalls, 1);
    expect(repository.lastEmail, 'new@example.com');
    expect(repository.lastPassword, 'secret123');
    expect(bloc.state, isA<AuthAuthenticated>());
  });

  testWidgets('sign up requires matching passwords', (tester) async {
    final repository = _FakeUserRepository();
    await _pumpScreen(tester, repository);

    await _enableSignUp(tester);
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'new@example.com',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'secret123');
    await tester.enterText(find.byKey(const Key('auth-confirm')), 'secret124');
    await _tapSubmit(tester);

    expect(find.text('Passwords do not match.'), findsOneWidget);
    expect(repository.signupCalls, 0);
  });

  testWidgets('server errors are shown inline and clear on mode switch', (
    tester,
  ) async {
    final repository = _FakeUserRepository()
      ..loginError = UnauthorizedException('Invalid email or password');
    final bloc = await _pumpScreen(tester, repository);

    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'ada@example.com',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'wrongpass');
    await _tapSubmit(tester);

    expect(bloc.state, isA<AuthFailure>());
    expect(find.text('Invalid email or password'), findsOneWidget);

    await _enableSignUp(tester);
    expect(find.text('Invalid email or password'), findsNothing);
  });
}
