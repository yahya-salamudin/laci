import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoginMode = true;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  String? _errorText;
  String? _infoText;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String _friendlyAuthError(Object error) {
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        return 'Email atau kata sandi salah.';
      }
      if (msg.contains('email not confirmed')) {
        return 'Email belum dikonfirmasi. Silakan periksa kotak masuk email Anda terlebih dahulu.';
      }
      if (msg.contains('user already registered')) {
        return 'Email ini sudah terdaftar. Silakan masuk.';
      }
      if (msg.contains('password should be at least')) {
        return 'Kata sandi minimal 6 karakter.';
      }
      return error.message;
    }
    return error.toString();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (!_isLoginMode && name.isEmpty) {
      setState(() {
        _errorText = 'Nama tampilan wajib diisi.';
        _infoText = null;
      });
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _errorText = 'Masukkan alamat email yang valid.';
        _infoText = null;
      });
      return;
    }
    if (password.length < 6) {
      setState(() {
        _errorText = 'Kata sandi minimal 6 karakter.';
        _infoText = null;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
      _infoText = null;
    });

    try {
      final auth = Supabase.instance.client.auth;
      if (_isLoginMode) {
        await auth.signInWithPassword(email: email, password: password);
      } else {
        final response = await auth.signUp(
          email: email,
          password: password,
          data: {'display_name': name},
        );
        if (!mounted) return;
        if (response.session == null) {
          setState(() {
            _isLoginMode = true;
            _infoText =
            'Akun berhasil dibuat. Periksa email Anda untuk verifikasi, lalu masuk.';
            _isSubmitting = false;
          });
          return;
        }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = _friendlyAuthError(error);
        _isSubmitting = false;
      });
      return;
    }

    if (mounted) {
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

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
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.asset(
                        'assets/icon/logo.png',
                        width: 84,
                        height: 84,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => CircleAvatar(
                          radius: 42,
                          backgroundColor: colorScheme.primaryContainer,
                          child: Icon(
                            Icons.inventory_2_outlined,
                            size: 40,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Laci',
                    textAlign: TextAlign.center,
                    style: textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Satu tempat untuk keuangan pribadi dan ruang bersama.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(value: true, label: Text('Masuk')),
                              ButtonSegment(
                                value: false,
                                label: Text('Daftar'),
                              ),
                            ],
                            selected: {_isLoginMode},
                            onSelectionChanged: _isSubmitting
                                ? null
                                : (selection) {
                              setState(() {
                                _isLoginMode = selection.first;
                                _errorText = null;
                                _infoText = null;
                              });
                            },
                          ),
                          const SizedBox(height: 16),
                          if (!_isLoginMode) ...[
                            TextField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              enabled: !_isSubmitting,
                              decoration: const InputDecoration(
                                labelText: 'Nama Tampilan',
                                prefixIcon: Icon(Icons.person_outline),
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            enabled: !_isSubmitting,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.email_outlined),
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            enabled: !_isSubmitting,
                            onSubmitted: (_) {
                              if (!_isSubmitting) _submit();
                            },
                            decoration: InputDecoration(
                              labelText: 'Kata Sandi',
                              prefixIcon: const Icon(Icons.lock_outline),
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                              ),
                            ),
                          ),
                          if (_errorText != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _errorText!,
                              style: TextStyle(color: colorScheme.error),
                            ),
                          ],
                          if (_infoText != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _infoText!,
                              style: TextStyle(color: Colors.green.shade800),
                            ),
                          ],
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _isSubmitting ? null : _submit,
                            child: _isSubmitting
                                ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                                : Text(_isLoginMode ? 'Masuk' : 'Buat Akun'),
                          ),
                        ],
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
}