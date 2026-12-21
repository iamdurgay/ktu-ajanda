import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/ktu_theme.dart';
import '../../state/app_state.dart';
import '../../widgets/ktu_cards.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isRegister = false;
  bool _obscurePassword = true;
  String? _feedbackMessage;
  bool _feedbackIsError = false;

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final state = context.read<AppState>();
    setState(() {
      _feedbackMessage = null;
      _feedbackIsError = false;
    });

    final String? msg;
    if (_isRegister) {
      msg = await state.signUp(
        fullName: _fullNameController.text,
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      if (msg != null) {
        setState(() {
          _feedbackMessage = msg;
          _feedbackIsError = !msg.startsWith('Kayıt başarılı');
        });
      }
    } else {
      msg = await state.signIn(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      if (msg != null) {
        setState(() {
          _feedbackMessage = msg;
          _feedbackIsError = true;
        });
      }
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _feedbackMessage =
            'Şifre sıfırlama için önce geçerli bir e-posta adresi girin.';
        _feedbackIsError = true;
      });
      return;
    }
    final err = await context.read<AppState>().resetPassword(email);
    if (!mounted) return;
    setState(() {
      _feedbackMessage = err ??
          'Şifre sıfırlama bağlantısı $email adresine gönderildi.';
      _feedbackIsError = err != null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      KtuLogoMark(size: 52),
                      SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'KTÜ Ajanda',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                            ),
                          ),
                          Text(
                            'Kişisel Akademik Takip',
                            style: TextStyle(
                              fontSize: 13,
                              color: KtuColors.textSecondaryLight,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  if (!state.isCloudConfigured) ...[
                    MinimalCard(
                      borderColor: KtuColors.secondary.withOpacity(0.35),
                      color: isDark
                          ? const Color(0xFF142A42)
                          : KtuColors.iceBlue,
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.cloud_off_rounded,
                            color: KtuColors.primary,
                            size: 20,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Bulut bağlantısı (Supabase) anahtarları henüz tanımlanmamış. '
                              'Şimdi Yerel Demo Modu ile tüm özellikleri hemen deneyebilirsiniz. '
                              'Anahtarları eklediğinizde telefon ve bilgisayarınız otomatik senkronize olur.',
                              style: TextStyle(fontSize: 12.5, height: 1.45),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  MinimalCard(
                    padding: const EdgeInsets.all(22),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment<bool>(
                                value: false,
                                label: Text('Giriş Yap'),
                                icon: Icon(Icons.login_rounded, size: 18),
                              ),
                              ButtonSegment<bool>(
                                value: true,
                                label: Text('Kayıt Ol'),
                                icon: Icon(Icons.person_add_outlined, size: 18),
                              ),
                            ],
                            selected: <bool>{_isRegister},
                            onSelectionChanged: (set) {
                              setState(() {
                                _isRegister = set.first;
                                _feedbackMessage = null;
                              });
                            },
                          ),
                          const SizedBox(height: 20),
                          if (_isRegister) ...[
                            TextFormField(
                              controller: _fullNameController,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Ad Soyad',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                              validator: (v) =>
                                  _isRegister && (v == null || v.trim().isEmpty)
                                      ? 'Lütfen adınızı girin'
                                      : null,
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'E-posta',
                              hintText: 'ogrenci@ktu.edu.tr',
                              prefixIcon: Icon(Icons.mail_outline_rounded),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return 'E-posta adresi gerekli';
                              }
                              if (!v.contains('@')) {
                                return 'Geçerli bir e-posta adresi girin';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: 'Şifre',
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.isEmpty) {
                                return 'Şifre gerekli';
                              }
                              if (_isRegister && v.length < 6) {
                                return 'Şifre en az 6 karakter olmalı';
                              }
                              return null;
                            },
                          ),
                          if (!_isRegister) ...[
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed:
                                    state.isCloudConfigured && !state.busy
                                        ? _forgotPassword
                                        : null,
                                child: const Text('Şifremi unuttum'),
                              ),
                            ),
                          ] else
                            const SizedBox(height: 16),
                          if (_feedbackMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: (_feedbackIsError
                                        ? KtuColors.danger
                                        : KtuColors.success)
                                    .withOpacity(0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _feedbackMessage!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: _feedbackIsError
                                      ? KtuColors.danger
                                      : KtuColors.success,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          FilledButton(
                            onPressed:
                                state.isCloudConfigured && !state.busy
                                    ? _submit
                                    : null,
                            child: state.busy
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(_isRegister ? 'Hesap Oluştur' : 'Giriş Yap'),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: state.busy
                                ? null
                                : () => context.read<AppState>().enterDemoMode(),
                            icon: const Icon(Icons.explore_outlined, size: 18),
                            label: const Text('Yerel Demo Modu ile Başla'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Karadeniz Teknik Üniversitesi ders, sınav, devamsızlık ve notlarınız tek yerde.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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
