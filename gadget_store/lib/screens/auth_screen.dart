import 'server_dialog.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../services/lan_sync.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../providers/auth_cubit.dart';

import '../providers/auth_manager.dart';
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

  Future<void> configureServer() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ServerDialog(),
    );
    if (mounted && ok == true) setState(() {});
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
    if (username.isEmpty) return 'Укажите логин';
    if (!isLogin) {
      if (username.length < 3) return 'Минимум 3 символа';
      if (username.contains(RegExp(r'\s'))) {
        return 'Логин должен быть без пробелов';
      }
    }
    return null;
  }

  String? validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) {
      return 'Введите почту';
    }

    if (!email.contains('@') || !email.contains('.')) {
      return 'Проверьте адрес почты';
    }

    return null;
  }

  String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Введите пароль';
    }

    if (value.length < 6) {
      return 'Минимум 6 символов';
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
    if (lanSyncEnabled && !kIsWeb && lanServerAddress.isEmpty) {
      await configureServer();
      return;
    }
    FocusScope.of(context).unfocus();

    final isValid = _formKey.currentState!.validate();
    final termsOk = isLogin || acceptTerms;
    setState(() {
      termsError = termsOk ? null : 'Примите условия для регистрации';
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
      _showMessage('Аккаунт создан. Теперь можно войти.', Colors.green);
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
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shopping_bag_rounded),
            SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Gadget Store',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          if (lanSyncEnabled && !kIsWeb)
            IconButton(
              onPressed: configureServer,
              tooltip: 'Адрес сервера',
              icon: const Icon(Icons.dns_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width < 848
                    ? 490
                    : double.infinity,
              ),
              child: Card(
                elevation: 0,
                color: Theme.of(context).colorScheme.surface,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
                child: _AccountLayout(
                  form: Padding(
                    padding: EdgeInsets.all(
                      MediaQuery.sizeOf(context).width < 460 ? 20 : 36,
                    ),
                    child: Form(
                      key: _formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (lanSyncEnabled && !kIsWeb)
                            OutlinedButton.icon(
                              onPressed: busy ? null : configureServer,
                              icon: const Icon(Icons.wifi_find),
                              label: Text(
                                lanServerAddress.isEmpty
                                    ? 'Подключить магазин'
                                    : lanServerAddress,
                              ),
                            ),
                          if (!lanSyncEnabled)
                            const Text(
                              'Локальный режим · для общих заказов откройте сайт через START.cmd',
                            ),
                          Text(
                            isLogin ? 'Вход в магазин' : 'Регистрация',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isLogin
                                ? 'Войдите в свой аккаунт или попробуйте деморежим.'
                                : 'Выберите роль и заполните профиль.',
                          ),
                          const SizedBox(height: 24),
                          if (!isLogin) ...[
                            TextFormField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Имя и фамилия',
                                prefixIcon: Icon(Icons.person_outline),
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Укажите имя';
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
                              labelText: isLogin ? 'Логин или почта' : 'Логин',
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
                                labelText: 'Почта',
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
                              labelText: 'Пароль',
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
                                labelText: 'Повторите пароль',
                                prefixIcon: const Icon(
                                  Icons.lock_reset_outlined,
                                ),
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  onPressed: () {
                                    setState(() {
                                      showConfirmPassword =
                                          !showConfirmPassword;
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
                                  return 'Повторите пароль';
                                }

                                if (value != _passwordController.text) {
                                  return 'Пароли не совпадают';
                                }

                                return null;
                              },
                            ),
                            const SizedBox(height: 16),

                            DropdownButtonFormField<String>(
                              initialValue: role,
                              decoration: const InputDecoration(
                                labelText: 'Роль',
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
                                'Принимаю условия использования',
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
                                      isLogin ? 'Войти' : 'Зарегистрироваться',
                                      style: const TextStyle(fontSize: 16),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          if (isLogin)
                            OutlinedButton.icon(
                              onPressed: busy
                                  ? null
                                  : () {
                                      _usernameController.text =
                                          'student@narxoz.kz';
                                      _passwordController.text = '123456';
                                      submitForm();
                                    },
                              icon: const Icon(
                                Icons.shopping_bag_outlined,
                                size: 19,
                              ),
                              label: const Text('Демо для покупателя'),
                            ),
                          TextButton(
                            onPressed: busy ? null : switchMode,
                            child: Text(
                              isLogin
                                  ? 'Создать аккаунт'
                                  : 'Уже есть аккаунт? Войти',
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
      ),
    );
  }
}

class _AccountLayout extends StatelessWidget {
  const _AccountLayout({required this.form});
  final Widget form;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 800;
      final photo = Image.asset(
        'assets/store.png',
        fit: BoxFit.cover,
        width: double.infinity,
        excludeFromSemantics: true,
      );
      if (!wide) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: constraints.maxWidth < 450 ? 140 : 190,
              child: photo,
            ),
            form,
          ],
        );
      }
      return Row(
        children: [
          Expanded(
            child: SizedBox(
              height: (MediaQuery.sizeOf(context).height - 110).clamp(
                520.0,
                950.0,
              ),
              child: photo,
            ),
          ),
          Expanded(child: form),
        ],
      );
    },
  );
}
