import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/laci_theme.dart';
import '../../../core/laci_widgets.dart';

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
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFAF5EE),
              Color(0xFFF6EFE6),
              Color(0xFFF2E9EE),
            ],
            stops: [0.0, 0.58, 1.0],
          ),
        ),
        child: Stack(
          children: [
            // Ornamen lingkaran pastel lembut ala layar onboarding referensi
            Positioned(
              top: -40,
              right: -32,
              child: _PastelOrb(
                size: 160,
                color: LaciColors.peachSoft.withValues(alpha: 0.75),
              ),
            ),
            Positioned(
              bottom: 60,
              left: -50,
              child: _PastelOrb(
                size: 180,
                color: LaciColors.lavenderSoft.withValues(alpha: 0.65),
              ),
            ),
            Positioned(
              top: 150,
              left: -24,
              child: _PastelOrb(
                size: 74,
                color: LaciColors.orangeSoft.withValues(alpha: 0.8),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 20,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: LaciColors.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color:
                                      LaciColors.border.withValues(alpha: 0.8),
                                ),
                                boxShadow: LaciColors.cardShadow,
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(13),
                                child: Image.asset(
                                  'assets/icon/logo.png',
                                  width: 44,
                                  height: 44,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: Icon(
                                      Icons.inventory_2_outlined,
                                      size: 26,
                                      color: LaciColors.ink,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Laci',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                    color: LaciColors.ink,
                                  ),
                                ),
                                Text(
                                  'Dompet & ruang bersama',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: LaciColors.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 26),
                        Text(
                          _isLoginMode
                              ? 'Kelola uang\ntanpa ribet.'
                              : 'Mulai catat\nlebih rapi.',
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.1,
                            height: 1.08,
                            color: LaciColors.ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Satu tempat untuk arus kas harian, target tabungan, '
                          'dan ruang keuangan bersama.',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: LaciColors.inkSecondary,
                                    height: 1.45,
                                  ),
                        ),
                        const SizedBox(height: 16),
                        // Ringkasan fitur singkat agar pengguna baru langsung paham
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: const [
                            _FeatureMiniPill(
                              icon: Icons.account_balance_wallet_outlined,
                              label: 'Catat Kas',
                              tint: LaciColors.positiveSoft,
                              iconColor: LaciColors.positiveDark,
                            ),
                            _FeatureMiniPill(
                              icon: Icons.savings_outlined,
                              label: 'Tabungan',
                              tint: LaciColors.orangeSoft,
                              iconColor: LaciColors.orangeDark,
                            ),
                            _FeatureMiniPill(
                              icon: Icons.auto_awesome_outlined,
                              label: 'Asisten AI',
                              tint: LaciColors.lavenderSoft,
                              iconColor: Color(0xFF6B4BB2),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        LaciSurfaceCard(
                          borderRadius: 26,
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              LaciPillSegment<bool>(
                                options: const [
                                  LaciSegmentedOption(
                                    value: true,
                                    label: 'Masuk',
                                  ),
                                  LaciSegmentedOption(
                                    value: false,
                                    label: 'Daftar Baru',
                                  ),
                                ],
                                selected: _isLoginMode,
                                onSelected: _isSubmitting
                                    ? null
                                    : (value) {
                                        setState(() {
                                          _isLoginMode = value;
                                          _errorText = null;
                                          _infoText = null;
                                        });
                                      },
                              ),
                              const SizedBox(height: 18),
                              if (!_isLoginMode) ...[
                                TextField(
                                  controller: _nameController,
                                  textCapitalization: TextCapitalization.words,
                                  enabled: !_isSubmitting,
                                  decoration: const InputDecoration(
                                    labelText: 'Nama Panggilan / Tampilan',
                                    hintText: 'Contoh: Budi',
                                    prefixIcon: Icon(Icons.person_outline),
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
                                  labelText: 'Alamat Email',
                                  hintText: 'nama@email.com',
                                  prefixIcon: Icon(Icons.email_outlined),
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
                                  hintText: 'Minimal 6 karakter',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword
                                        ? 'Lihat kata sandi'
                                        : 'Sembunyikan kata sandi',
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
                                const SizedBox(height: 14),
                                LaciNoticeBox(
                                  message: _errorText!,
                                  icon: Icons.error_outline_rounded,
                                  backgroundColor: LaciColors.dangerSoft,
                                  accentColor: LaciColors.dangerDark,
                                ),
                              ],
                              if (_infoText != null) ...[
                                const SizedBox(height: 14),
                                LaciNoticeBox(
                                  message: _infoText!,
                                  icon: Icons.check_circle_outline_rounded,
                                  backgroundColor: LaciColors.positiveSoft,
                                  accentColor: LaciColors.positiveDark,
                                ),
                              ],
                              const SizedBox(height: 18),
                              SizedBox(
                                height: 52,
                                child: FilledButton(
                                  onPressed: _isSubmitting ? null : _submit,
                                  child: _isSubmitting
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Text(
                                          _isLoginMode ? 'Masuk' : 'Buat Akun',
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PastelOrb extends StatelessWidget {
  final double size;
  final Color color;

  const _PastelOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
        ),
      ),
    );
  }
}

class _FeatureMiniPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color tint;
  final Color iconColor;

  const _FeatureMiniPill({
    required this.icon,
    required this.label,
    required this.tint,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: LaciColors.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: LaciColors.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: tint,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 13, color: iconColor),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: LaciColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
