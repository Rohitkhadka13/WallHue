import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../bloc/auth/auth_bloc.dart';
import '../../../core/theme.dart';

/// Shows the signed-in identity and the sign-out action.
Future<void> showAccountSheet(BuildContext context) async {
  final state = context.read<AuthBloc>().state;
  final user = state is AuthAuthenticated ? state.userData : null;
  final role = user?.role;
  final email = user?.email;

  await showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'SIGNED IN AS',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                color: muted,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              user?.displayName ?? 'Your Wallhue account',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            if (email != null && email.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(email, style: const TextStyle(color: muted, fontSize: 13)),
            ],
            if (role != null) ...[
              const SizedBox(height: 4),
              Text(role, style: const TextStyle(color: muted, fontSize: 12)),
            ],
            const SizedBox(height: 22),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(sheetContext);
                context.read<AuthBloc>().add(const LogOutUser());
              },
              icon: const Icon(Icons.logout_rounded, size: 20),
              label: const Text('Sign out'),
            ),
          ],
        ),
      ),
    ),
  );
}
