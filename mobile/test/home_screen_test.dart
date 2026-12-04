import 'package:ai_home_decor/bloc/auth/auth_bloc.dart';
import 'package:ai_home_decor/core/theme.dart';
import 'package:ai_home_decor/features/home/home_screen.dart';
import 'package:ai_home_decor/models/photo_source.dart';
import 'package:ai_home_decor/models/project.dart';
import 'package:ai_home_decor/models/user_model.dart';
import 'package:ai_home_decor/network/api_client.dart';
import 'package:ai_home_decor/network/token_store.dart';
import 'package:ai_home_decor/repositories/exceptions.dart';
import 'package:ai_home_decor/repositories/project_repository.dart';
import 'package:ai_home_decor/repositories/user_repository.dart';
import 'package:ai_home_decor/services/photo_picker_service.dart';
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

class _FakePhotoPickerService implements PhotoPickerService {
  @override
  Future<PickedPhoto?> pick(RoomPhotoSource source) async => null;
}

class _FakeProjectRepository extends ProjectRepository {
  _FakeProjectRepository({this.error})
    : super(ApiClient(tokenStore: _MemoryTokenStore()));

  final Object? error;

  @override
  String get baseUrl => 'http://test.local';

  @override
  Future<Map<String, String>> imageHeaders() async => const {};

  @override
  Future<List<Project>> listProjects() async {
    if (error != null) throw error!;
    return const [];
  }
}

/// Returns a fixed authenticated session so the account sheet can be tested
/// without a live backend.
class _FakeUserRepository extends UserRepository {
  _FakeUserRepository() : super(ApiClient(tokenStore: _MemoryTokenStore()));

  @override
  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    return AuthResponse(
      accessToken: 'access-token',
      refreshToken: 'refresh-token',
      tokenType: 'bearer',
      expiresIn: 3600,
      refreshExpiresIn: 7200,
      user: UserDetailsResponse(
        id: 'user-1',
        email: email,
        role: 'user',
        isActive: true,
      ),
    );
  }
}

Future<void> _pump(WidgetTester tester, ProjectRepository repository) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ProjectRepository>.value(value: repository),
          RepositoryProvider<PhotoPickerService>.value(
            value: _FakePhotoPickerService(),
          ),
        ],
        child: const HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('home reads projects through the provided repository', (
    tester,
  ) async {
    await _pump(tester, _FakeProjectRepository());

    expect(find.text('Start with your room'), findsOneWidget);
  });

  testWidgets('home shows a friendly connection error from the repository', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeProjectRepository(
        error: NoInternetException('Could not reach http://test.local.'),
      ),
    );

    expect(find.text('Cannot reach the studio'), findsOneWidget);
    expect(find.text('Could not reach http://test.local.'), findsOneWidget);
  });

  testWidgets('account sheet shows the signed-in identity in ink', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final authBloc = AuthBloc(userRepository: _FakeUserRepository());
    addTearDown(authBloc.close);
    authBloc.add(
      const LoginUser(email: 'jane.doe@example.com', password: 'secret123'),
    );
    await authBloc.stream.firstWhere((state) => state is AuthAuthenticated);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ProjectRepository>.value(
              value: _FakeProjectRepository(),
            ),
            RepositoryProvider<PhotoPickerService>.value(
              value: _FakePhotoPickerService(),
            ),
          ],
          child: BlocProvider<AuthBloc>.value(
            value: authBloc,
            child: const HomeScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();

    expect(find.text('Jane Doe'), findsOneWidget);
    expect(find.text('jane.doe@example.com'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Jane Doe')).style?.color, ink);
  });
}
