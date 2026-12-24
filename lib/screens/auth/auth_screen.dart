import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isRegister = false;
  bool _obscurePassword = true;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  bool _awaitingOtp = false;
  String _pendingEmail = '';
  int _resendSeconds = 0;
  Timer? _resendTimer;

  String? _feedbackMessage;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    final savedEmail = state.pendingOtpEmail;
    if (savedEmail != null && savedEmail.isNotEmpty) {
      _awaitingOtp = true;
      _pendingEmail = savedEmail;
      _emailController.text = savedEmail;
      _feedbackMessage =
          '$savedEmail adresine gönderilen 6 haneli kodu girin.';
      _feedbackIsError = false;
      final remaining = state.pendingOtpResendRemainingSeconds;
      if (remaining > 0) {
        _resendSeconds = remaining;
        _startResendCooldown(initialSeconds: remaining);
      }
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _startResendCooldown({int initialSeconds = 60}) {
    _resendTimer?.cancel();
    _resendSeconds = initialSeconds;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final state = context.read<AppState>();
    setState(() {
      _feedbackMessage = null;
      _feedbackIsError = false;
    });

    final email = _emailController.text.trim();
    if (_isRegister) {
      final result = await state.signUp(
        fullName: _fullNameController.text,
        email: email,
        password: _passwordController.text,
      );
      if (!mounted) return;
      if (result.requiresEmailVerification) {
        _otpController.clear();
        setState(() {
          _awaitingOtp = true;
          _pendingEmail = email;
          _feedbackMessage = result.message;
          _feedbackIsError = false;
        });
        _startResendCooldown();
      } else if (!result.ok && result.message != null) {
        setState(() {
          _feedbackMessage = result.message;
          _feedbackIsError = true;
        });
      }
    } else {
      final result = await state.signIn(
        email: email,
        password: _passwordController.text,
      );
      if (!mounted) return;
      if (result.requiresEmailVerification) {
        _otpController.clear();
        setState(() {
          _awaitingOtp = true;
          _pendingEmail = email;
          _feedbackMessage = result.message;
          _feedbackIsError = true;
        });
      } else if (!result.ok && result.message != null) {
        setState(() {
          _feedbackMessage = result.message;
          _feedbackIsError = true;
        });
      }
    }
  }

  Future<void> _verifyOtp() async {
    final code = _otpController.text.trim();
    if (code.length != 6) {
      setState(() {
        _feedbackMessage = 'Lütfen e-postana gelen 6 haneli kodu eksiksiz gir.';
        _feedbackIsError = true;
      });
      return;
    }

    setState(() {
      _feedbackMessage = null;
      _feedbackIsError = false;
    });

    final err = await context.read<AppState>().verifySignupOtp(
          email: _pendingEmail,
          token: code,
        );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _feedbackMessage = err;
        _feedbackIsError = true;
      });
    }
  }

  Future<void> _resendOtp() async {
    if (_resendSeconds > 0 || _pendingEmail.isEmpty) return;
    final err = await context.read<AppState>().resendSignupOtp(_pendingEmail);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _feedbackMessage = err;
        _feedbackIsError = true;
      });
    } else {
      setState(() {
        _feedbackMessage = 'Yeni 6 haneli doğrulama kodu gönderildi.';
        _feedbackIsError = false;
      });
      _startResendCooldown();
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

  Future<void> _submitNewPassword() async {
    final newPwd = _newPasswordController.text;
    final confirmPwd = _confirmPasswordController.text;
    if (newPwd.length < 6) {
      setState(() {
        _feedbackMessage = 'Yeni şifre en az 6 karakter olmalı.';
        _feedbackIsError = true;
      });
      return;
    }
    if (newPwd != confirmPwd) {
      setState(() {
        _feedbackMessage = 'Girilen şifreler birbiriyle eşleşmiyor.';
        _feedbackIsError = true;
      });
      return;
    }

    setState(() {
      _feedbackMessage = null;
      _feedbackIsError = false;
    });

    final err =
        await context.read<AppState>().completePasswordReset(newPwd);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _feedbackMessage = err;
        _feedbackIsError = true;
      });
    } else {
      _newPasswordController.clear();
      _confirmPasswordController.clear();
    }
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
                            'Üniversite Ajandam',
                            style: TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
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
                              'Şimdi Yerel Demo Modu ile tüm özellikleri hemen deneyebilirsiniz.',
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
                    child: state.passwordRecoveryPending
                        ? _buildPasswordRecoveryView(state, theme)
                        : _awaitingOtp
                            ? _buildOtpView(state, theme)
                            : _buildAuthFormView(state),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Ders programın, sınav geri sayımın, devamsızlık ve notların tek yerde.',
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

  Widget _buildPasswordRecoveryView(AppState state, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(
          Icons.lock_reset_rounded,
          size: 42,
          color: KtuColors.secondary,
        ),
        const SizedBox(height: 12),
        Text(
          'Yeni Şifre Belirle',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Yeni şifreni belirledikten sonra telefon, bilgisayar ve web '
          'sürümünde aynı şifreyle giriş yapabilirsin.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _newPasswordController,
          obscureText: _obscureNewPassword,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Yeni Şifre',
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            suffixIcon: IconButton(
              onPressed: () {
                setState(() {
                  _obscureNewPassword = !_obscureNewPassword;
                });
              },
              icon: Icon(
                _obscureNewPassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirmPasswordController,
          obscureText: _obscureConfirmPassword,
          onSubmitted: (_) => _submitNewPassword(),
          decoration: InputDecoration(
            labelText: 'Yeni Şifre (Tekrar)',
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            suffixIcon: IconButton(
              onPressed: () {
                setState(() {
                  _obscureConfirmPassword = !_obscureConfirmPassword;
                });
              },
              icon: Icon(
                _obscureConfirmPassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (_feedbackMessage != null) ...[
          _buildFeedbackBanner(),
          const SizedBox(height: 12),
        ],
        FilledButton(
          onPressed: state.busy ? null : _submitNewPassword,
          child: state.busy
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Şifreyi Güncelle'),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: state.busy
              ? null
              : () async {
                  _newPasswordController.clear();
                  _confirmPasswordController.clear();
                  setState(() {
                    _feedbackMessage = null;
                    _feedbackIsError = false;
                  });
                  await context.read<AppState>().cancelPasswordReset();
                },
          child: const Text('İptal Et ve Giriş Ekranına Dön'),
        ),
      ],
    );
  }

  Widget _buildOtpView(AppState state, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(
          Icons.mark_email_read_outlined,
          size: 42,
          color: KtuColors.secondary,
        ),
        const SizedBox(height: 12),
        Text(
          'E-posta Doğrulama',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '$_pendingEmail adresine gönderilen 6 haneli doğrulama kodunu aşağıya gir.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _otpController,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
          ],
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: 10,
          ),
          decoration: const InputDecoration(
            hintText: '000000',
            counterText: '',
            labelText: '6 Haneli Kod',
          ),
          onSubmitted: (_) => _verifyOtp(),
        ),
        const SizedBox(height: 14),
        if (_feedbackMessage != null) ...[
          _buildFeedbackBanner(),
          const SizedBox(height: 12),
        ],
        FilledButton(
          onPressed: state.busy ? null : _verifyOtp,
          child: state.busy
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Doğrula ve Giriş Yap'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed:
              (state.busy || _resendSeconds > 0) ? null : _resendOtp,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: Text(
            _resendSeconds > 0
                ? 'Tekrar gönder ($_resendSeconds sn)'
                : 'Kodu Tekrar Gönder',
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: state.busy
              ? null
              : () async {
                  _resendTimer?.cancel();
                  await context.read<AppState>().clearPendingOtp();
                  if (!mounted) return;
                  setState(() {
                    _awaitingOtp = false;
                    _resendSeconds = 0;
                    _feedbackMessage = null;
                  });
                },
          child: const Text('Farklı e-posta ile geri dön'),
        ),
      ],
    );
  }

  Widget _buildAuthFormView(AppState state) {
    return Form(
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
              validator: (v) => _isRegister && (v == null || v.trim().isEmpty)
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
              hintText: 'ornek@eposta.com',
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
                onPressed: state.isCloudConfigured && !state.busy
                    ? _forgotPassword
                    : null,
                child: const Text('Şifremi unuttum'),
              ),
            ),
          ] else
            const SizedBox(height: 16),
          if (_feedbackMessage != null) ...[
            _buildFeedbackBanner(),
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed: state.isCloudConfigured && !state.busy ? _submit : null,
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
    );
  }

  Widget _buildFeedbackBanner() {
    final color = _feedbackIsError ? KtuColors.danger : KtuColors.success;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        _feedbackMessage!,
        style: TextStyle(
          fontSize: 12.5,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
