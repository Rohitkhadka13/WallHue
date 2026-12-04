import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../bloc/auth/auth_bloc.dart';
import '../../core/theme.dart';
import 'widgets/auth_backdrop.dart';

/// Sign-in / sign-up route.
class AuthScreen extends StatelessWidget {
  const AuthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _AuthView();
  }
}

enum _AuthMode { signIn, signUp }

class _AuthView extends StatefulWidget {
  const _AuthView();

  @override
  State<_AuthView> createState() => _AuthViewState();
}

class _AuthViewState extends State<_AuthView> {
  final _signInFormKey = GlobalKey<FormState>();
  final _signUpFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();

  _AuthMode _mode = _AuthMode.signIn;
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  bool get _isSignUp => _mode == _AuthMode.signUp;

  GlobalKey<FormState> get _formKey =>
      _isSignUp ? _signUpFormKey : _signInFormKey;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _switchMode(_AuthMode mode) {
    if (_mode == mode) return;
    FocusScope.of(context).unfocus();
    context.read<AuthBloc>().add(const AuthErrorCleared());
    setState(() {
      _mode = mode;
      _confirmController.clear();
      _autovalidate = AutovalidateMode.disabled;
    });
  }

  void _clearErrorOnEdit(String _) {
    if (context.read<AuthBloc>().state is AuthFailure) {
      context.read<AuthBloc>().add(const AuthErrorCleared());
    }
  }

  void _submit() {
    final bloc = context.read<AuthBloc>();
    if (bloc.state is AuthLoading) return;

    FocusScope.of(context).unfocus();
    bloc.add(const AuthErrorCleared());

    if (_formKey.currentState?.validate() != true) {
      setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      return;
    }

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (_isSignUp) {
      bloc.add(SignUpUser(email: email, password: password));
    } else {
      bloc.add(LoginUser(email: email, password: password));
    }
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email.';
    final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
    if (!valid) return 'That email does not look right.';
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Enter your password.';
    if (value.length > 128) return 'That password is too long.';
    if (_isSignUp && value.length < 8) {
      return 'Use at least 8 characters.';
    }
    return null;
  }

  String? _validateConfirm(String? value) {
    if (value == null || value.isEmpty) return 'Repeat your password.';
    if (value != _passwordController.text) return 'Passwords do not match.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: paper,
      body: Stack(
        children: [
          const Positioned.fill(child: AuthBackdrop()),
          SafeArea(
            child: BlocConsumer<AuthBloc, AuthState>(
              listenWhen: (previous, current) =>
                  current is AuthAuthenticated &&
                  previous is! AuthAuthenticated,
              listener: (context, state) {
                // Let the platform save the credentials once signed in.
                TextInput.finishAutofillContext();
              },
              builder: (context, state) {
                final isLoading = state is AuthLoading;
                final error = state is AuthFailure ? state.message : null;

                return LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: math.max(0, constraints.maxHeight - 48),
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Align(
                                  alignment: Alignment.centerLeft,
                                  child: WallhueMark(),
                                ),
                                const SizedBox(height: 42),
                                _buildIntro(theme),
                                const SizedBox(height: 26),
                                _buildCard(theme, isLoading, error),

                                const SizedBox(height: 16),
                                _buildFooter(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntro(ThemeData theme) {
    final headline = _isSignUp ? 'Make a room yours.' : 'Welcome back.';
    final body = _isSignUp
        ? 'Bring a photo of your wall. Try colors before the paint dries.'
        : 'Your rooms, colors, and walls are right where you left them.';

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, animation) {
        final offset = Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: offset, child: child),
        );
      },
      child: Column(
        key: ValueKey(_mode),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            headline,
            style: theme.textTheme.displaySmall?.copyWith(
              fontSize: 38,
              fontWeight: FontWeight.w700,
              letterSpacing: -1.4,
              height: 1.04,
              color: ink,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            body,
            style: const TextStyle(color: muted, fontSize: 14.5, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(ThemeData theme, bool isLoading, String? errorMessage) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: hairline),
        boxShadow: [
          BoxShadow(
            color: ink.withValues(alpha: 0.05),
            blurRadius: 32,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          autovalidateMode: _autovalidate,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ModeToggle(
                mode: _mode,
                enabled: !isLoading,
                onChanged: _switchMode,
              ),
              const SizedBox(height: 22),
              _buildErrorBanner(theme, errorMessage),
              TextFormField(
                key: const Key('auth-email'),
                controller: _emailController,
                focusNode: _emailFocus,
                enabled: !isLoading,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                validator: _validateEmail,
                onChanged: _clearErrorOnEdit,
                onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                decoration: _fieldDecoration(
                  theme,
                  label: 'Email',
                  hint: 'you@example.com',
                  icon: Icons.mail_outline_rounded,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('auth-password'),
                controller: _passwordController,
                focusNode: _passwordFocus,
                enabled: !isLoading,
                obscureText: _obscurePassword,
                textInputAction: _isSignUp
                    ? TextInputAction.next
                    : TextInputAction.done,
                autofillHints: [
                  _isSignUp
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                ],
                autocorrect: false,
                enableSuggestions: false,
                validator: _validatePassword,
                onChanged: _clearErrorOnEdit,
                onFieldSubmitted: (_) {
                  if (_isSignUp) {
                    _confirmFocus.requestFocus();
                  } else {
                    _submit();
                  }
                },
                decoration:
                    _fieldDecoration(
                      theme,
                      label: 'Password',
                      icon: Icons.lock_outline_rounded,
                    ).copyWith(
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        tooltip: _obscurePassword
                            ? 'Show password'
                            : 'Hide password',
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 20,
                          color: muted,
                        ),
                      ),
                    ),
              ),
              if (_isSignUp) ...[
                const SizedBox(height: 10),
                _PasswordHint(controller: _passwordController),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('auth-confirm'),
                  controller: _confirmController,
                  focusNode: _confirmFocus,
                  enabled: !isLoading,
                  obscureText: _obscureConfirm,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.newPassword],
                  autocorrect: false,
                  enableSuggestions: false,
                  validator: _validateConfirm,
                  onChanged: _clearErrorOnEdit,
                  onFieldSubmitted: (_) => _submit(),
                  decoration:
                      _fieldDecoration(
                        theme,
                        label: 'Confirm password',
                        icon: Icons.lock_clock_outlined,
                      ).copyWith(
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscureConfirm = !_obscureConfirm,
                          ),
                          tooltip: _obscureConfirm
                              ? 'Show password'
                              : 'Hide password',
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 20,
                            color: muted,
                          ),
                        ),
                      ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('auth-submit'),
                onPressed: isLoading ? null : _submit,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: isLoading
                      ? const SizedBox(
                          key: ValueKey('auth-loading'),
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: ink,
                          ),
                        )
                      : Text(
                          _isSignUp ? 'Create account' : 'Sign in',
                          key: ValueKey(_mode),
                        ),
                ),
              ),
              const SizedBox(height: 14),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_outline_rounded, size: 13, color: muted),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Signed in securely on this device.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(ThemeData theme, String? message) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: message == null
          ? const SizedBox.shrink(key: ValueKey('auth-error-empty'))
          : Padding(
              key: const Key('auth-error'),
              padding: const EdgeInsets.only(bottom: 16),
              child: Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: theme.colorScheme.error.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: theme.colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          message,
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildFooter() {
    return const Column(
      children: [
        PaletteStrip(),
        SizedBox(height: 10),
        Text(
          'Colors that keep the light.',
          style: TextStyle(fontSize: 11, letterSpacing: 0.3, color: muted),
        ),
      ],
    );
  }

  InputDecoration _fieldDecoration(
    ThemeData theme, {
    required String label,
    required IconData icon,
    String? hint,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: hairline, width: 1.1),
    );

    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: paper,
      prefixIcon: Icon(icon, size: 20, color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: clay, width: 1.5),
      ),
      errorBorder: border.copyWith(
        borderSide: BorderSide(color: theme.colorScheme.error, width: 1.2),
      ),
      focusedErrorBorder: border.copyWith(
        borderSide: BorderSide(color: theme.colorScheme.error, width: 1.5),
      ),
      labelStyle: const TextStyle(color: muted, fontSize: 14),
      floatingLabelStyle: const TextStyle(
        color: clay,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: TextStyle(color: muted.withValues(alpha: 0.6), fontSize: 14),
      errorStyle: TextStyle(color: theme.colorScheme.error, fontSize: 12),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({
    required this.mode,
    required this.enabled,
    required this.onChanged,
  });

  final _AuthMode mode;
  final bool enabled;
  final ValueChanged<_AuthMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: hairline),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / 2;
          return Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: mode == _AuthMode.signIn
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                child: Container(
                  width: segmentWidth,
                  height: 40,
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: hairline.withValues(alpha: 0.7)),
                    boxShadow: [
                      BoxShadow(
                        color: ink.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _ModeOption(
                      optionKey: const Key('auth-mode-signin'),
                      label: 'Sign in',
                      selected: mode == _AuthMode.signIn,
                      enabled: enabled,
                      onTap: () => onChanged(_AuthMode.signIn),
                    ),
                  ),
                  Expanded(
                    child: _ModeOption(
                      optionKey: const Key('auth-mode-signup'),
                      label: 'Sign up',
                      selected: mode == _AuthMode.signUp,
                      enabled: enabled,
                      onTap: () => onChanged(_AuthMode.signUp),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.optionKey,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final Key optionKey;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: optionKey,
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(11),
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 180),
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? ink : muted,
              ),
              child: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}

class _PasswordHint extends StatelessWidget {
  const _PasswordHint({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final met = value.text.length >= 8;
        return Row(
          children: [
            Icon(
              met ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 14,
              color: met ? sage : muted,
            ),
            const SizedBox(width: 6),
            Text(
              'At least 8 characters',
              style: TextStyle(
                fontSize: 12,
                color: met ? sage : muted,
                fontWeight: met ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        );
      },
    );
  }
}
