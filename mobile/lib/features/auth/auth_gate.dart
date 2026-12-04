import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../bloc/auth/auth_bloc.dart';
import '../../core/theme.dart';
import '../home/home_screen.dart';
import 'auth_screen.dart';
import 'widgets/auth_backdrop.dart';

/// Chooses between the session splash, the auth form, and the app.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthBloc, AuthState>(
      builder: (context, state) {
        final Widget child;
        if (state is AuthAuthenticated) {
          child = const HomeScreen(key: ValueKey('home'));
        } else if (state is AuthInitial || state is AuthCheckingSession) {
          child = const _AuthSplash(key: ValueKey('splash'));
        } else {
          child = const AuthScreen(key: ValueKey('auth'));
        }

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.985, end: 1).animate(animation),
                child: child,
              ),
            );
          },
          child: child,
        );
      },
    );
  }
}

class _AuthSplash extends StatelessWidget {
  const _AuthSplash({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: paper,
      body: Stack(
        children: [
          const Positioned.fill(child: AuthBackdrop()),
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) {
                return Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - value)),
                    child: child,
                  ),
                );
              },
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  WallhueMark(fontSize: 34),
                  SizedBox(height: 14),
                  Text(
                    'Repaint walls. Keep the light.',
                    style: TextStyle(
                      color: muted,
                      fontSize: 13,
                      letterSpacing: 0.2,
                    ),
                  ),
                  SizedBox(height: 30),
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: clay,
                      semanticsLabel: 'Restoring your session',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
