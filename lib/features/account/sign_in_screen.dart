import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

String accountError(Object error) {
  switch (error is FirebaseAuthException ? error.code : '') {
    case 'invalid-email':
      return 'Enter a valid email address.';
    case 'invalid-credential':
    case 'wrong-password':
    case 'user-not-found':
      return 'Check your email and password.';
    case 'email-already-in-use':
      return 'That email already has an account. Try signing in.';
    case 'weak-password':
      return 'Choose a password with at least 8 characters.';
    case 'too-many-requests':
      return 'Too many attempts. Try again later.';
    case 'network-request-failed':
      return 'Check your internet connection and try again.';
    case 'operation-not-allowed':
      return 'Enable email and password sign-in in Firebase.';
    default:
      return 'Could not complete the request. Please try again.';
  }
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({
    required this.onGuest,
    required this.firebaseReady,
    super.key,
  });

  final VoidCallback onGuest;
  final bool firebaseReady;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _register = false, _reset = false, _busy = false, _visible = false;
  String? _notice;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _switch({bool register = false, bool reset = false}) {
    setState(() {
      _register = register;
      _reset = reset;
      _notice = null;
      _password.clear();
      _visible = false;
    });
  }

  Future<void> _submit() async {
    if (!widget.firebaseReady || _busy || !_form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    final password = _password.text;
    final name = _name.text.trim();
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      if (_reset) {
        try {
          await auth.sendPasswordResetEmail(email: email);
        } on FirebaseAuthException catch (e) {
          if (e.code != 'user-not-found') rethrow;
        }
        if (mounted) {
          setState(
            () => _notice = 'If an account exists for this email, you’ll receive a reset link.',
          );
        }
      } else if (_register) {
        final result = await auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        // The account is valid once created; users can retry email verification
        // or edit their profile from Account if network requests fail here.
        try {
          await result.user!.updateDisplayName(name);
          await result.user!.sendEmailVerification();
        } on FirebaseAuthException catch (_) {
          if (mounted)
            setState(
              () => _notice = 'Account created. You can resend the verification email from your profile.',
            );
        }
        TextInput.finishAutofillContext();
      } else {
        await auth.signInWithEmailAndPassword(email: email, password: password);
        TextInput.finishAutofillContext();
      }
    } catch (error) {
      if (mounted) setState(() => _notice = accountError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = _reset
        ? 'Reset password'
        : _register
        ? 'Create your account'
        : 'Welcome back';
    final submit = _reset
        ? 'Send reset link'
        : _register
        ? 'Create account'
        : 'Sign in';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Cover(theme: theme),
                  const SizedBox(height: 16),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(23),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: AutofillGroup(
                        child: Form(
                          key: _form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_reset)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed: _busy ? null : () => _switch(),
                                    icon: const Icon(
                                      Icons.arrow_back_rounded,
                                      size: 17,
                                    ),
                                    label: const Text('Back to sign in'),
                                  ),
                                )
                              else
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: ChapterTag(
                                    _register
                                        ? 'CHAPTER 01  /  CREATE ACCOUNT'
                                        : 'CHAPTER 01  /  YOUR ACCOUNT',
                                    ink: colors.primary,
                                  ),
                                ),
                              const SizedBox(height: 7),
                              Text(title, style: theme.textTheme.headlineSmall),
                              const SizedBox(height: 5),
                              Text(
                                _reset
                                    ? 'We’ll email you a link to choose a new password.'
                                    : _register
                                    ? 'Keep your plans, notes and progress together.'
                                    : 'Sign in to pick up where you left off.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              if (!widget.firebaseReady) ...[
                                const SizedBox(height: 13),
                                Container(
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: colors.secondaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.cloud_off_outlined,
                                        color: colors.onSecondaryContainer,
                                        size: 19,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Cloud sign-in isn’t available in this build. The app needs Firebase Email/Password setup. You can still use your study tools on this device.',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color:
                                                    colors.onSecondaryContainer,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 15),
                              if (_register) ...[
                                TextFormField(
                                  key: const ValueKey('account-name'),
                                  controller: _name,
                                  enabled: !_busy && widget.firebaseReady,
                                  autofillHints: const [AutofillHints.name],
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                    labelText: 'Full name',
                                    prefixIcon: Icon(
                                      Icons.person_outline_rounded,
                                    ),
                                  ),
                                  validator: (value) =>
                                      (value?.trim().length ?? 0) < 2
                                      ? 'Enter your name.'
                                      : null,
                                ),
                                const SizedBox(height: 11),
                              ],
                              TextFormField(
                                key: const ValueKey('account-email'),
                                controller: _email,
                                enabled: !_busy && widget.firebaseReady,
                                autofillHints: const [AutofillHints.email],
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: _reset
                                    ? TextInputAction.done
                                    : TextInputAction.next,
                                enableSuggestions: false,
                                autocorrect: false,
                                decoration: const InputDecoration(
                                  labelText: 'Email address',
                                  prefixIcon: Icon(Icons.mail_outline_rounded),
                                ),
                                validator: (value) =>
                                    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                        .hasMatch(value?.trim() ?? '')
                                    ? null
                                    : 'Enter a valid email.',
                                onFieldSubmitted: _reset
                                    ? (_) => _submit()
                                    : null,
                              ),
                              if (!_reset) ...[
                                const SizedBox(height: 11),
                                TextFormField(
                                  key: const ValueKey('account-password'),
                                  controller: _password,
                                  enabled: !_busy && widget.firebaseReady,
                                  autofillHints: [
                                    _register
                                        ? AutofillHints.newPassword
                                        : AutofillHints.password,
                                  ],
                                  obscureText: !_visible,
                                  enableSuggestions: false,
                                  autocorrect: false,
                                  textInputAction: TextInputAction.done,
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    prefixIcon: const Icon(
                                      Icons.lock_outline_rounded,
                                    ),
                                    suffixIcon: IconButton(
                                      tooltip: _visible
                                          ? 'Hide password'
                                          : 'Show password',
                                      onPressed: _busy || !widget.firebaseReady
                                          ? null
                                          : () => setState(
                                              () => _visible = !_visible,
                                            ),
                                      icon: Icon(
                                        _visible
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                      ),
                                    ),
                                  ),
                                  validator: (value) =>
                                      (value?.length ?? 0) < (_register ? 8 : 1)
                                      ? (_register
                                            ? 'Use at least 8 characters.'
                                            : 'Enter your password.')
                                      : null,
                                  onFieldSubmitted: (_) => _submit(),
                                ),
                              ],
                              if (!_register && !_reset)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _switch(reset: true),
                                    child: const Text('Forgot password?'),
                                  ),
                                )
                              else
                                const SizedBox(height: 14),
                              if (_notice case final notice?) ...[
                                const SizedBox(height: 8),
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    notice,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                              FilledButton.icon(
                                onPressed: _busy || !widget.firebaseReady
                                    ? null
                                    : _submit,
                                icon: _busy
                                    ? const SizedBox.square(
                                        dimension: 17,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 18,
                                      ),
                                label: Text(submit),
                              ),
                              if (!_reset)
                                Center(
                                  child: TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _switch(register: !_register),
                                    child: Text(
                                      _register
                                          ? 'Back to sign in'
                                          : 'Create an account',
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : widget.onGuest,
                    icon: const Icon(Icons.phone_android_rounded, size: 18),
                    label: const Text('Continue on this device'),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'No account needed for local study tools.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.theme});
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    const paper = Color(0xffffedde);
    const gold = Color(0xfff8ca83);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff31211e), Color(0xff4c2c25), Color(0xff6e3c2d)],
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: CustomPaint(painter: _PaperRules())),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      StudyMark(size: 40),
                      SizedBox(width: 11),
                      Expanded(
                        child: ChapterTag(
                          'THE STUDY EDITION  /  VOL. 01',
                          ink: gold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  Text(
                    'StudySync AI',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: paper,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'A little progress, every day.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: paper),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaperRules extends CustomPainter {
  const _PaperRules();
  @override
  void paint(Canvas canvas, Size size) {
    final rules = Paint()
      ..color = const Color(0x22ffcf95)
      ..strokeWidth = 1;
    final x = size.width * .71;
    for (var i = 0; i < 6; i++) {
      final y = 23.0 + i * 21;
      canvas.drawLine(Offset(x, y), Offset(size.width, y), rules);
    }
    canvas.drawLine(Offset(x + 13, 0), Offset(x + 13, size.height), rules);
  }

  @override
  bool shouldRepaint(_PaperRules oldDelegate) => false;
}
