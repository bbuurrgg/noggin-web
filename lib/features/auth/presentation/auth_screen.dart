import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/friendly_error_message.dart';
import '../data/auth_repository.dart';

/// Set to `false` at any time to revert to the original login design.
const bool _useTempDesign = true;

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSignUp = false;
  bool _passwordVisible = false;
  bool _submitting = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _usernameController.text.trim();
    final identity = _emailController.text.trim();
    final password = _passwordController.text;
    if (identity.isEmpty || password.isEmpty || _submitting) {
      return;
    }
    if (_isSignUp && !_isValidUsername(username)) {
      _showMessage(
        'Choose a username with 3-24 letters, numbers, or underscores.',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final auth = ref.read(authRepositoryProvider);
      if (_isSignUp) {
        final outcome = await auth.signUp(
          email: identity,
          password: password,
          username: username,
        );
        if (mounted && outcome == SignUpOutcome.confirmationRequired) {
          _showMessage('Check your email to confirm your account.');
        }
      } else {
        await auth.signIn(identity: identity, password: password);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showMessage(
        _isSignUp
            ? friendlyErrorMessage(error)
            : 'Invalid username/email or password.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _showResetPasswordDialog() async {
    final resetEmailController = TextEditingController(
      text: _emailController.text.trim(),
    );
    final sent = await showDialog<bool>(
      context: context,
      builder: (context) {
        var sending = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> submit() async {
              final email = resetEmailController.text.trim();
              if (email.isEmpty) return;
              setDialogState(() => sending = true);
              await ref.read(authRepositoryProvider).sendPasswordReset(email);
              if (context.mounted) Navigator.of(context).pop(true);
            }

            return AlertDialog(
              title: const Text('Reset Password'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Enter your email address and we will send you a link to reset your password.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: resetEmailController,
                    keyboardType: TextInputType.emailAddress,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Email',
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onSubmitted: sending ? null : (_) => submit(),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed:
                      sending ? null : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: sending ? null : submit,
                  child:
                      sending
                          ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : const Text('Send Reset Link'),
                ),
              ],
            );
          },
        );
      },
    );

    resetEmailController.dispose();

    if (sent == true && mounted) {
      _showMessage('If that email is registered, a reset link has been sent.');
    }
  }

  bool _isValidUsername(String username) {
    return RegExp(r'^[a-zA-Z0-9_]{3,24}$').hasMatch(username);
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_useTempDesign) {
      return _buildTempDesign(context);
    }
    return _buildOriginal(context);
  }

  Widget _buildTempDesign(BuildContext context) {
    const tempBgColor = Color(0xFFFCF3E2);
    const tempRedColor = Color(0xFFC53627);

    return Scaffold(
      backgroundColor: tempBgColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Illustration Header
                  if (!_isSignUp) ...[
                    Image.asset(
                      'images/login_temp_header.png',
                      fit: BoxFit.contain,
                    ),
                  ] else ...[
                    Image.asset(
                      'images/login_temp_art.png',
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Text(
                          'Create account',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w600,
                            color: Colors.black,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const Spacer(),
                        Image.asset(
                          'images/login_temp_peek.png',
                          height: 42,
                          fit: BoxFit.contain,
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),

                  // Username Field (Sign up only)
                  if (_isSignUp) ...[
                    const Text(
                      'Username',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _usernameController,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username],
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: tempBgColor,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Colors.black,
                            width: 2,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: tempRedColor,
                            width: 2.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Email Field
                  Text(
                    _isSignUp ? 'Email' : 'Email',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _emailController,
                    keyboardType:
                        _isSignUp
                            ? TextInputType.emailAddress
                            : TextInputType.text,
                    textInputAction: TextInputAction.next,
                    autofillHints:
                        _isSignUp
                            ? const [AutofillHints.email]
                            : const [
                              AutofillHints.username,
                              AutofillHints.email,
                            ],
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: tempBgColor,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: Colors.black,
                          width: 2,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: tempRedColor,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Password Field
                  const Text(
                    'Password',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _passwordController,
                    obscureText: !_passwordVisible,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: tempBgColor,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: Colors.black,
                          width: 2,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: tempRedColor,
                          width: 2.5,
                        ),
                      ),
                      suffixIcon: IconButton(
                        tooltip:
                            _passwordVisible
                                ? 'Hide password'
                                : 'Show password',
                        icon: Icon(
                          _passwordVisible
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          color: Colors.black,
                        ),
                        onPressed:
                            () => setState(
                              () => _passwordVisible = !_passwordVisible,
                            ),
                      ),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),

                  // Forgot Password Link
                  if (!_isSignUp) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: InkWell(
                        onTap: _submitting ? null : _showResetPasswordDialog,
                        child: const Text(
                          'Forgot password?',
                          style: TextStyle(
                            color: tempRedColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.underline,
                            decorationColor: tempRedColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),

                  // Log in / Sign Up Button
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tempRedColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _submitting ? null : _submit,
                      child:
                          _submitting
                              ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                              : Text(
                                _isSignUp ? 'Create account' : 'Log in',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.3,
                                ),
                              ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Toggle Sign Up / Sign In
                  Center(
                    child: TextButton(
                      onPressed:
                          _submitting
                              ? null
                              : () => setState(() => _isSignUp = !_isSignUp),
                      child: Text(
                        _isSignUp
                            ? 'Already have an account? Log in'
                            : "Don't have an account? Sign up",
                        style: const TextStyle(
                          color: Colors.black87,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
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

  Widget _buildOriginal(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset('images/logo_256.png', width: 128, height: 128),
                  const SizedBox(height: 16),
                  Text(
                    _isSignUp
                        ? 'Create your account to start syncing boards.'
                        : 'Sign in to your workspace.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 28),
                  if (_isSignUp) ...[
                    TextField(
                      controller: _usernameController,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username],
                      decoration: InputDecoration(
                        labelText: 'Username',
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _emailController,
                    keyboardType:
                        _isSignUp
                            ? TextInputType.emailAddress
                            : TextInputType.text,
                    textInputAction: TextInputAction.next,
                    autofillHints:
                        _isSignUp
                            ? const [AutofillHints.email]
                            : const [
                              AutofillHints.username,
                              AutofillHints.email,
                            ],
                    decoration: InputDecoration(
                      labelText: _isSignUp ? 'Email' : 'Email or username',
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passwordController,
                    obscureText: !_passwordVisible,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Password',
                      suffixIcon: IconButton(
                        tooltip:
                            _passwordVisible
                                ? 'Hide password'
                                : 'Show password',
                        icon: Icon(
                          _passwordVisible
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                        ),
                        onPressed:
                            () => setState(
                              () => _passwordVisible = !_passwordVisible,
                            ),
                      ),
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: _submitting ? null : _submit,
                      child:
                          _submitting
                              ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                              : Text(_isSignUp ? 'Create Account' : 'Sign In'),
                    ),
                  ),
                  if (!_isSignUp) ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed:
                            _submitting ? null : _showResetPasswordDialog,
                        child: const Text('Forgot password?'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed:
                        _submitting
                            ? null
                            : () => setState(() => _isSignUp = !_isSignUp),
                    child: Text(
                      _isSignUp
                          ? 'Already have an account? Sign in'
                          : 'Need an account? Create one',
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
