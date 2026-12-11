import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../auth_cubit.dart';

import '../auth_manager.dart';
import '../services/api_client.dart';
import 'role_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool isLogin = true;
  bool registering = false;
  bool acceptTerms = false;
  bool showPassword = false;
  bool showConfirmPassword = false;
  String role = 'Customer';
  String? termsError;

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void switchMode() {
    setState(() {
      isLogin = !isLogin;
      acceptTerms = false;
      termsError = null;
      _formKey.currentState?.reset();
      _nameController.clear();
      _usernameController.clear();
      _emailController.clear();
      _passwordController.clear();
      _confirmPasswordController.clear();
    });
  }

  String? validateUsername(String? value) {
    final username = value?.trim() ?? '';
    if (username.isEmpty) return 'Username is required';
    if (!isLogin) {
      if (username.length < 3) return 'At least 3 characters';
      if (username.contains(RegExp(r'\s'))) return 'No spaces allowed';
    }
    return null;
  }

  String? validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) {
      return 'Email is required';
    }

    if (!email.contains('@') || !email.contains('.')) {
      return 'Enter a valid email address';
    }

    return null;
  }

  String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }

    if (value.length < 6) {
      return 'Password must contain at least 6 characters';
    }

    return null;
  }

  void _showMessage(String text, Color color) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> submitForm() async {
    FocusScope.of(context).unfocus();

    final isValid = _formKey.currentState!.validate();
    final termsOk = isLogin || acceptTerms;
    setState(() {
      termsError = termsOk ? null : 'You must accept the terms to register';
    });
    if (!isValid || !termsOk) return;

    final auth = context.read<AuthManager>();
    final username = _usernameController.text.trim();
    if (isLogin) {
      await context.read<AuthCubit>().login(username, _passwordController.text);
      return;
    }
    setState(() => registering = true);
    try {
      await auth.register(
        fullName: _nameController.text.trim(),
        username: username,
        email: _emailController.text.trim(),
        password: _passwordController.text,
        role: role,
      );
      if (!mounted) return;
      _showMessage(
        'Registration successful! You can now log in.',
        Colors.green,
      );
      setState(() {
        isLogin = true;
        acceptTerms = false;
        termsError = null;
        _nameController.clear();
        _emailController.clear();
        _passwordController.clear();
        _confirmPasswordController.clear();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      _showMessage(e.message, Colors.red);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Something went wrong. Please try again.', Colors.red);
    } finally {
      if (mounted) setState(() => registering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AuthError) _showMessage(state.message, Colors.red);
        if (state is AuthSuccess) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const RoleScreen()),
          );
        }
      },
      builder: (context, state) =>
          _buildForm(registering || state is AuthLoading),
    );
  }

  Widget _buildForm(bool busy) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? null
          : const Color(0xFFF5F3FA),
      appBar: AppBar(title: const Text('User Account'), centerTitle: true),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                elevation: 3,
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Form(
                    key: _formKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          isLogin ? Icons.lock_outline : Icons.person_add_alt_1,
                          size: 56,
                          color: Colors.deepPurple,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          isLogin ? 'Welcome Back' : 'Create Account',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          isLogin
                              ? 'Log in to your account'
                              : 'Register and set up your profile',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.grey),
                        ),
                        if (isLogin) ...[
                          const SizedBox(height: 8),
                          Center(
                            child: TextButton.icon(
                              onPressed: () {
                                _usernameController.text = 'emilys';
                                _passwordController.text = 'emilyspass';
                              },
                              icon: const Icon(Icons.bolt, size: 18),
                              label: const Text('Fill demo account (emilys)'),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),

                        if (!isLogin) ...[
                          TextFormField(
                            controller: _nameController,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Full Name',
                              prefixIcon: Icon(Icons.person_outline),
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Full name is required';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                        ],

                        TextFormField(
                          controller: _usernameController,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: isLogin
                                ? 'Username or email'
                                : 'Username',
                            prefixIcon: Icon(Icons.alternate_email),
                            border: OutlineInputBorder(),
                          ),
                          validator: validateUsername,
                        ),
                        const SizedBox(height: 16),

                        if (!isLogin) ...[
                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              hintText: 'name@narxoz.kz',
                              prefixIcon: Icon(Icons.email_outlined),
                              border: OutlineInputBorder(),
                            ),
                            validator: validateEmail,
                          ),
                          const SizedBox(height: 16),
                        ],

                        TextFormField(
                          controller: _passwordController,
                          obscureText: !showPassword,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline),
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              onPressed: () {
                                setState(() {
                                  showPassword = !showPassword;
                                });
                              },
                              icon: Icon(
                                showPassword
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                            ),
                          ),
                          validator: validatePassword,
                        ),

                        if (!isLogin) ...[
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _confirmPasswordController,
                            obscureText: !showConfirmPassword,
                            decoration: InputDecoration(
                              labelText: 'Confirm Password',
                              prefixIcon: const Icon(Icons.lock_reset_outlined),
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                onPressed: () {
                                  setState(() {
                                    showConfirmPassword = !showConfirmPassword;
                                  });
                                },
                                icon: Icon(
                                  showConfirmPassword
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                ),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Please confirm your password';
                              }

                              if (value != _passwordController.text) {
                                return 'Passwords do not match';
                              }

                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          DropdownButtonFormField<String>(
                            initialValue: role,
                            decoration: const InputDecoration(
                              labelText: 'Select Role',
                              prefixIcon: Icon(Icons.badge_outlined),
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'Customer',
                                child: Text('Покупатель'),
                              ),
                              DropdownMenuItem(
                                value: 'Seller',
                                child: Text('Продавец'),
                              ),
                              DropdownMenuItem(
                                value: 'Courier',
                                child: Text('Курьер'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value != null) {
                                setState(() {
                                  role = value;
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 8),

                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: acceptTerms,
                            title: const Text(
                              'I accept the Terms and Conditions',
                            ),
                            onChanged: (value) {
                              setState(() {
                                acceptTerms = value ?? false;
                                termsError = null;
                              });
                            },
                          ),

                          if (termsError != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                termsError!,
                                style: const TextStyle(
                                  color: Colors.red,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],

                        const SizedBox(height: 16),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: busy ? null : submitForm,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.deepPurple,
                              foregroundColor: Colors.white,
                            ),
                            child: busy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    isLogin ? 'Log In' : 'Register',
                                    style: const TextStyle(fontSize: 16),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        TextButton(
                          onPressed: busy ? null : switchMode,
                          child: Text(
                            isLogin
                                ? "Don't have an account? Register"
                                : 'Already have an account? Log in',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
