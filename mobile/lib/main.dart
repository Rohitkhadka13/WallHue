import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'bloc/auth/auth_bloc.dart';
import 'core/theme.dart';
import 'features/auth/auth_gate.dart';
import 'network/api_client.dart';
import 'network/api_config.dart';
import 'network/token_store.dart';
import 'repositories/project_repository.dart';
import 'repositories/user_repository.dart';
import 'services/photo_picker_service.dart';
import 'services/result_export_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The expiry callback needs the bloc, so assign it after construction.
  final tokenStore = TokenStore();

  // Pick a reachable backend before the first request.
  final baseUrl = await ApiConfig.resolve();

  late final AuthBloc authBloc;
  final apiClient = ApiClient(
    tokenStore: tokenStore,
    baseUrl: baseUrl,
    onSessionExpired: () => authBloc.add(const SessionExpired()),
  );
  final userRepository = UserRepository(apiClient, tokenStore: tokenStore);
  final projectRepository = ProjectRepository(apiClient);
  authBloc = AuthBloc(userRepository: userRepository);
  authBloc.add(const LoadAuthState());

  runApp(
    WallhueApp(
      authBloc: authBloc,
      userRepository: userRepository,
      projectRepository: projectRepository,
    ),
  );
}

class WallhueApp extends StatelessWidget {
  const WallhueApp({
    super.key,
    required this.authBloc,
    required this.userRepository,
    required this.projectRepository,
  });

  final AuthBloc authBloc;
  final UserRepository userRepository;
  final ProjectRepository projectRepository;

  @override
  Widget build(BuildContext context) {
    // Features read repositories from here; `AuthGate` picks the screen.
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<UserRepository>.value(value: userRepository),
        RepositoryProvider<ProjectRepository>.value(value: projectRepository),
        // Platform capabilities live in services so blocs and screens never
        // import plugins directly.
        RepositoryProvider<PhotoPickerService>.value(
          value: const PlatformPhotoPickerService(),
        ),
        RepositoryProvider<ResultExportService>.value(
          value: const PlatformResultExportService(),
        ),
      ],
      child: BlocProvider<AuthBloc>.value(
        value: authBloc,
        child: MaterialApp(
          title: 'Wallhue',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          home: const AuthGate(),
        ),
      ),
    );
  }
}
