import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/czytella_provider.dart';
import '../services/content_filter_service.dart';

class AuthDialog extends StatefulWidget {
  final int initialTabIndex; // 0 = login, 1 = register

  const AuthDialog({super.key, this.initialTabIndex = 0});

  static Future<bool?> show(BuildContext context, {int initialTabIndex = 0}) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AuthDialog(initialTabIndex: initialTabIndex),
    );
  }

  @override
  State<AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<AuthDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Login form
  final _loginFormKey = GlobalKey<FormState>();
  final _loginEmailController = TextEditingController();
  final _loginPasswordController = TextEditingController();
  bool _loginObscure = true;
  bool _loginLoading = false;
  bool _stayLoggedIn = true;

  // Register form
  final _registerFormKey = GlobalKey<FormState>();
  final _registerNameController = TextEditingController();
  final _registerEmailController = TextEditingController();
  final _registerPasswordController = TextEditingController();
  final _registerCityController = TextEditingController(text: 'Warszawa');
  final _registerBioController = TextEditingController();
  bool _registerObscure = true;
  bool _registerLoading = false;
  bool _acceptTerms = true;

  // Email verification step
  final _verificationCodeController = TextEditingController();
  bool _awaitingVerification = false;
  String _verificationEmail = '';
  bool _verifyLoading = false;
  bool _resendLoading = false;
  String? _authErrorMessage;

  // Password reset step
  final _resetEmailController = TextEditingController();
  final _resetCodeController = TextEditingController();
  final _resetPasswordController = TextEditingController();
  bool _awaitingPasswordReset = false;
  bool _resetCodeSent = false;
  bool _resetLoading = false;
  bool _resetObscure = true;

  // Two-factor (Google Authenticator) login step
  final _totpCodeController = TextEditingController();
  bool _awaitingTwoFactor = false;
  bool _twoFactorLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex,
    );
  }

  @override
  void didUpdateWidget(AuthDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTabIndex != widget.initialTabIndex) {
      _tabController.animateTo(widget.initialTabIndex);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _loginEmailController.dispose();
    _loginPasswordController.dispose();
    _registerNameController.dispose();
    _registerEmailController.dispose();
    _registerPasswordController.dispose();
    _registerCityController.dispose();
    _registerBioController.dispose();
    _verificationCodeController.dispose();
    _resetEmailController.dispose();
    _resetCodeController.dispose();
    _resetPasswordController.dispose();
    _totpCodeController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_loginFormKey.currentState!.validate()) return;
    setState(() {
      _loginLoading = true;
      _authErrorMessage = null;
    });

    final provider = context.read<CzytellaProvider>();
    final success = await provider.login(
      email: _loginEmailController.text,
      password: _loginPasswordController.text,
      stayLoggedIn: _stayLoggedIn,
    );

    if (!mounted) return;
    setState(() => _loginLoading = false);

    if (success) {
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded,
                  color: Colors.white, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Witaj ponownie, ${provider.currentUser?.name ?? "Czytelniku"}!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF0A0A0B),
          behavior: SnackBarBehavior.floating,
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF66BB6A), width: 1.5),
          ),
        ),
      );
    } else if (provider.lastAuthRequiresVerification) {
      setState(() {
        _awaitingVerification = true;
        _verificationEmail = provider.pendingVerificationEmail ??
            _loginEmailController.text.trim().toLowerCase();
        _authErrorMessage = provider.lastAuthError;
      });
    } else if (provider.lastAuthRequiresTwoFactor) {
      setState(() {
        _awaitingTwoFactor = true;
        _totpCodeController.clear();
        _authErrorMessage = null;
      });
    } else {
      setState(() {
        _authErrorMessage =
            provider.lastAuthError ?? 'Nieprawidłowy adres e-mail lub hasło.';
      });
    }
  }

  Future<void> _handleTwoFactorLogin() async {
    final code = _totpCodeController.text.replaceAll(RegExp(r'\s+'), '');
    if (code.length != 6) {
      setState(() {
        _authErrorMessage =
            'Wpisz 6-cyfrowy kod z aplikacji Google Authenticator.';
      });
      return;
    }

    setState(() {
      _twoFactorLoading = true;
      _authErrorMessage = null;
    });

    final provider = context.read<CzytellaProvider>();
    final success = await provider.login(
      email: _loginEmailController.text,
      password: _loginPasswordController.text,
      totpCode: code,
      stayLoggedIn: _stayLoggedIn,
    );

    if (!mounted) return;
    setState(() => _twoFactorLoading = false);

    if (success) {
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded,
                  color: Colors.white, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Witaj ponownie, ${provider.currentUser?.name ?? "Czytelniku"}!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF0A0A0B),
          behavior: SnackBarBehavior.floating,
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF66BB6A), width: 1.5),
          ),
        ),
      );
    } else {
      setState(() {
        _authErrorMessage = provider.lastAuthError ??
            'Nieprawidłowy kod z Google Authenticator.';
      });
    }
  }

  Future<void> _handleRegister() async {
    if (!_registerFormKey.currentState!.validate()) return;
    if (!_acceptTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Proszę zaakceptować zasady bezpiecznej wymiany'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() {
      _registerLoading = true;
      _authErrorMessage = null;
    });
    final provider = context.read<CzytellaProvider>();
    final success = await provider.register(
      name: _registerNameController.text,
      email: _registerEmailController.text,
      password: _registerPasswordController.text,
      city: _registerCityController.text,
      bio: _registerBioController.text.isNotEmpty
          ? _registerBioController.text
          : null,
    );

    if (!mounted) return;
    setState(() => _registerLoading = false);

    if (success) {
      setState(() {
        _awaitingVerification = true;
        _verificationEmail = provider.pendingVerificationEmail ??
            _registerEmailController.text.trim().toLowerCase();
        _authErrorMessage = null;
      });
    } else {
      setState(() {
        _authErrorMessage =
            provider.lastAuthError ?? 'Nie udało się utworzyć konta.';
      });
    }
  }

  Future<void> _handleVerifyCode() async {
    final code = _verificationCodeController.text.trim();
    if (code.length < 6) {
      setState(() => _authErrorMessage = 'Wpisz 6-cyfrowy kod weryfikacyjny.');
      return;
    }

    setState(() {
      _verifyLoading = true;
      _authErrorMessage = null;
    });
    final provider = context.read<CzytellaProvider>();
    final success = await provider.verifyEmail(
      email: _verificationEmail,
      code: code,
    );

    if (!mounted) return;
    setState(() => _verifyLoading = false);

    if (success) {
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.verified_user_rounded,
                  color: Colors.white, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Konto zweryfikowane! Witaj w Czytella, ${provider.currentUser?.name ?? "Czytelniku"}!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF0A0A0B),
          behavior: SnackBarBehavior.floating,
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF66BB6A), width: 1.5),
          ),
        ),
      );
    } else {
      setState(() {
        _authErrorMessage =
            provider.lastAuthError ?? 'Nieprawidłowy kod weryfikacyjny.';
      });
    }
  }

  Future<void> _handleResendCode() async {
    setState(() {
      _resendLoading = true;
      _authErrorMessage = null;
    });
    final provider = context.read<CzytellaProvider>();
    final success =
        await provider.resendVerificationCode(email: _verificationEmail);
    if (!mounted) return;
    setState(() => _resendLoading = false);

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wysłaliśmy nowy kod weryfikacyjny na Twój e-mail.'),
          backgroundColor: Color(0xFF0A0A0B),
        ),
      );
    } else {
      setState(() {
        _authErrorMessage =
            provider.lastAuthError ?? 'Nie udało się wysłać nowego kodu.';
      });
    }
  }

  Future<void> _handleRequestPasswordReset() async {
    final email = _resetEmailController.text.trim().toLowerCase();
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      setState(() => _authErrorMessage = 'Podaj poprawny adres e-mail.');
      return;
    }

    setState(() {
      _resetLoading = true;
      _authErrorMessage = null;
    });
    final provider = context.read<CzytellaProvider>();
    final success = await provider.requestPasswordReset(email: email);
    if (!mounted) return;
    setState(() => _resetLoading = false);

    if (success) {
      setState(() => _resetCodeSent = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wysłaliśmy 6-cyfrowy kod do zmiany hasła.'),
          backgroundColor: Color(0xFF0A0A0B),
        ),
      );
    } else {
      setState(() {
        _authErrorMessage =
            provider.lastAuthError ?? 'Nie udało się wysłać kodu.';
      });
    }
  }

  Future<void> _handleConfirmPasswordReset() async {
    final email = _resetEmailController.text.trim().toLowerCase();
    final code = _resetCodeController.text.trim();
    final newPassword = _resetPasswordController.text;

    if (code.length < 6) {
      setState(() => _authErrorMessage = 'Wpisz 6-cyfrowy kod z wiadomości e-mail.');
      return;
    }
    if (newPassword.length < 6) {
      setState(() => _authErrorMessage = 'Nowe hasło musi mieć minimum 6 znaków.');
      return;
    }

    setState(() {
      _resetLoading = true;
      _authErrorMessage = null;
    });
    final provider = context.read<CzytellaProvider>();
    final success = await provider.resetPassword(
      email: email,
      code: code,
      newPassword: newPassword,
    );
    if (!mounted) return;
    setState(() => _resetLoading = false);

    if (success) {
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded,
                  color: Colors.white, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Hasło zostało ustawione! Witaj, ${provider.currentUser?.name ?? "Czytelniku"}!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF0A0A0B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      setState(() {
        _authErrorMessage =
            provider.lastAuthError ?? 'Nie udało się ustawić nowego hasła.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      elevation: 8,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 460,
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Material(
            color: theme.scaffoldBackgroundColor,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  color: theme.colorScheme.surface,
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.asset(
                              'assets/images/logo.png',
                              width: 24,
                              height: 24,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.menu_book_rounded,
                                color: theme.colorScheme.primary,
                                size: 22,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Konto w Czytella',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: theme.colorScheme.primary,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            icon: const Icon(Icons.close),
                            tooltip: 'Zamknij',
                          ),
                        ],
                      ),
                      if (!_awaitingVerification &&
                          !_awaitingPasswordReset &&
                          !_awaitingTwoFactor)
                        TabBar(
                          controller: _tabController,
                          indicatorColor: theme.colorScheme.primary,
                          indicatorWeight: 3,
                          labelColor: theme.colorScheme.primary,
                          unselectedLabelColor:
                              theme.brightness == Brightness.dark
                                  ? Colors.grey.shade400
                                  : Colors.grey.shade600,
                          labelStyle:
                              const TextStyle(fontWeight: FontWeight.bold),
                          onTap: (_) {
                            if (_authErrorMessage != null) {
                              setState(() => _authErrorMessage = null);
                            }
                          },
                          tabs: const [
                            Tab(
                              height: 44,
                              icon: Icon(Icons.login_rounded, size: 18),
                              text: 'Logowanie',
                            ),
                            Tab(
                              height: 44,
                              icon:
                                  Icon(Icons.person_add_alt_1_rounded, size: 18),
                              text: 'Rejestracja',
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                Flexible(
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeInOut,
                    alignment: Alignment.topCenter,
                    child: _awaitingVerification
                        ? _buildVerificationView(theme)
                        : _awaitingTwoFactor
                            ? _buildTwoFactorView(theme)
                            : _awaitingPasswordReset
                                ? _buildPasswordResetView(theme)
                                : AnimatedBuilder(
                            animation: _tabController,
                            builder: (context, _) {
                              return _tabController.index == 0
                                  ? _buildLoginTab(theme)
                                  : _buildRegisterTab(theme);
                            },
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

  Widget _buildLoginTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Form(
        key: _loginFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Zaloguj się do swojego profilu',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Zarządzaj swoimi książkami na półce, wystawiaj ogłoszenia i rozmawiaj z sąsiadami.',
              style: TextStyle(
                fontSize: 13,
                color: theme.brightness == Brightness.dark
                    ? Colors.grey.shade400
                    : Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 20),
            if (_authErrorMessage != null) ...[
              _buildErrorBanner(_authErrorMessage!),
              const SizedBox(height: 14),
            ],

            // Email
            TextFormField(
              controller: _loginEmailController,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'Adres e-mail',
                hintText: 'np. jan.kowalski@gmail.com',
                prefixIcon: const Icon(Icons.email_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'Podaj adres e-mail';
                }
                if (!val.contains('@') || !val.contains('.')) {
                  return 'Podaj poprawny adres e-mail';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Password
            TextFormField(
              controller: _loginPasswordController,
              obscureText: _loginObscure,
              decoration: InputDecoration(
                labelText: 'Hasło',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_loginObscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onPressed: () =>
                      setState(() => _loginObscure = !_loginObscure),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'Podaj hasło';
                }
                return null;
              },
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  setState(() {
                    _awaitingPasswordReset = true;
                    _resetCodeSent = false;
                    _authErrorMessage = null;
                    _resetCodeController.clear();
                    _resetPasswordController.clear();
                    if (_loginEmailController.text.trim().isNotEmpty) {
                      _resetEmailController.text =
                          _loginEmailController.text.trim();
                    }
                  });
                },
                child: const Text('Nie pamiętasz hasła?'),
              ),
            ),
            const SizedBox(height: 6),

            // Submit Button
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _loginLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.login_rounded, size: 20),
              label: Text(
                _loginLoading ? 'Logowanie...' : 'Zaloguj się',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              onPressed: _loginLoading ? null : _handleLogin,
            ),
            const SizedBox(height: 10),

            // Stay logged in
            Center(
              child: InkWell(
                onTap: () => setState(() => _stayLoggedIn = !_stayLoggedIn),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: _stayLoggedIn,
                          onChanged: (val) =>
                              setState(() => _stayLoggedIn = val ?? true),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Pozostań zalogowany',
                        style: TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Switch to register tab
            Center(
              child: TextButton(
                onPressed: () => _tabController.animateTo(1),
                child: const Text('Nie masz jeszcze konta? Zarejestruj się za darmo'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRegisterTab(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Form(
        key: _registerFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Utwórz darmowe konto',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Dołącz do lokalnej społeczności czytelników. Wymieniaj i kupuj książki w okolicy!',
              style: TextStyle(
                fontSize: 13,
                color: theme.brightness == Brightness.dark
                    ? Colors.grey.shade400
                    : Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 20),

            // Name
            TextFormField(
              controller: _registerNameController,
              decoration: InputDecoration(
                labelText: 'Imię lub pseudonim',
                hintText: 'np. Tomasz K.',
                prefixIcon: const Icon(Icons.person_outline),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'Wpisz swoje imię lub pseudonim';
                }
                return ContentFilterService.validateField(val);
              },
            ),
            const SizedBox(height: 14),

            // Email
            TextFormField(
              controller: _registerEmailController,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'Adres e-mail',
                hintText: 'np. tomasz@czytella.pl',
                prefixIcon: const Icon(Icons.email_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'Podaj adres e-mail';
                }
                if (!val.contains('@') || !val.contains('.')) {
                  return 'Podaj poprawny adres e-mail';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),

            // City
            TextFormField(
              controller: _registerCityController,
              decoration: InputDecoration(
                labelText: 'Twoje miasto / dzielnica',
                hintText: 'np. Warszawa, Mokotów',
                prefixIcon: const Icon(Icons.location_on_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'Podaj miasto, aby wyszukiwać książki w okolicy 5 km';
                }
                return ContentFilterService.validateField(val);
              },
            ),
            const SizedBox(height: 14),

            // Password
            TextFormField(
              controller: _registerPasswordController,
              obscureText: _registerObscure,
              decoration: InputDecoration(
                labelText: 'Hasło',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_registerObscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onPressed: () =>
                      setState(() => _registerObscure = !_registerObscure),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (val) {
                if (val == null || val.trim().length < 6) {
                  return 'Hasło musi mieć minimum 6 znaków';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),

            // Bio (optional)
            TextFormField(
              controller: _registerBioController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'O mnie (opcjonalnie)',
                hintText: 'np. Czytam głównie reportaże, kryminały i fantastykę.',
                prefixIcon: const Icon(Icons.info_outline),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Terms checkbox
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _acceptTerms,
              activeColor: theme.colorScheme.primary,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text(
                'Akceptuję zasady bezpiecznej i kulturalnej wymiany książek w Czytelli.',
                style: TextStyle(fontSize: 12),
              ),
              onChanged: (val) => setState(() => _acceptTerms = val ?? false),
            ),
            const SizedBox(height: 14),

            // Submit Button
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _registerLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.person_add_rounded, size: 20),
              label: Text(
                _registerLoading ? 'Rejestracja...' : 'Zarejestruj się',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              onPressed: _registerLoading ? null : _handleRegister,
            ),
            const SizedBox(height: 12),

            // Switch to login tab
            Center(
              child: TextButton(
                onPressed: () {
                  setState(() => _authErrorMessage = null);
                  _tabController.animateTo(0);
                },
                child: const Text('Masz już konto? Zaloguj się'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade300),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded,
              color: Colors.red.shade700, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: Colors.red.shade900,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTwoFactorView(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.security_rounded,
                size: 40,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Weryfikacja dwuetapowa (2FA)',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Otwórz aplikację Google Authenticator na telefonie i wpisz aktualny 6-cyfrowy kod dla konta ${_loginEmailController.text.trim().toLowerCase()}.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: theme.brightness == Brightness.dark
                  ? Colors.grey.shade400
                  : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 20),
          if (_authErrorMessage != null) ...[
            _buildErrorBanner(_authErrorMessage!),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: _totpCodeController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            autofocus: true,
            onFieldSubmitted: (_) {
              if (!_twoFactorLoading) {
                _handleTwoFactorLogin();
              }
            },
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              letterSpacing: 6,
            ),
            decoration: InputDecoration(
              labelText: 'Kod z Google Authenticator (6 cyfr)',
              hintText: '123456',
              counterText: '',
              prefixIcon: const Icon(Icons.phonelink_lock_rounded),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: _twoFactorLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.login_rounded, size: 20),
            label: Text(
              _twoFactorLoading ? 'Weryfikacja...' : 'Potwierdź i zaloguj się',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            onPressed: _twoFactorLoading ? null : _handleTwoFactorLogin,
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                setState(() {
                  _awaitingTwoFactor = false;
                  _authErrorMessage = null;
                  _totpCodeController.clear();
                });
              },
              child: const Text('Wróć do logowania'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationView(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.mark_email_read_outlined,
                size: 40,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Potwierdź adres e-mail',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Wysłaliśmy 6-cyfrowy kod weryfikacyjny na adres $_verificationEmail. Wpisz go poniżej lub kliknij link w wiadomości, aby aktywować konto czytelnika.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: theme.brightness == Brightness.dark
                  ? Colors.grey.shade400
                  : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 20),
          if (_authErrorMessage != null) ...[
            _buildErrorBanner(_authErrorMessage!),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: _verificationCodeController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              letterSpacing: 6,
            ),
            decoration: InputDecoration(
              labelText: 'Kod weryfikacyjny (6 cyfr)',
              hintText: '123456',
              counterText: '',
              prefixIcon: const Icon(Icons.verified_user_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: _verifyLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.check_circle_outline_rounded, size: 20),
            label: Text(
              _verifyLoading ? 'Weryfikacja...' : 'Zweryfikuj i zaloguj się',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            onPressed: _verifyLoading ? null : _handleVerifyCode,
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _resendLoading ? null : _handleResendCode,
                child: Text(
                  _resendLoading ? 'Wysyłanie...' : 'Wyślij kod ponownie',
                ),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    _awaitingVerification = false;
                    _authErrorMessage = null;
                    _verificationCodeController.clear();
                  });
                },
                child: const Text('Wróć do logowania'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordResetView(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.lock_reset_rounded,
                size: 40,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Ustaw nowe hasło',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _resetCodeSent
                ? 'Wpisz 6-cyfrowy kod wysłany na ${_resetEmailController.text.trim().toLowerCase()} oraz swoje nowe hasło.'
                : 'Podaj adres e-mail powiązany z Twoim kontem. Wyślemy 6-cyfrowy kod do ustawienia nowego hasła.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: theme.brightness == Brightness.dark
                  ? Colors.grey.shade400
                  : Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 20),
          if (_authErrorMessage != null) ...[
            _buildErrorBanner(_authErrorMessage!),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: _resetEmailController,
            enabled: !_resetCodeSent,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Adres e-mail',
              prefixIcon: const Icon(Icons.email_outlined),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          if (_resetCodeSent) ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: _resetCodeController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                letterSpacing: 6,
              ),
              decoration: InputDecoration(
                labelText: 'Kod z e-maila (6 cyfr)',
                hintText: '123456',
                counterText: '',
                prefixIcon: const Icon(Icons.verified_user_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _resetPasswordController,
              obscureText: _resetObscure,
              decoration: InputDecoration(
                labelText: 'Nowe hasło (min. 6 znaków)',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_resetObscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onPressed: () =>
                      setState(() => _resetObscure = !_resetObscure),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: _resetLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2),
                  )
                : Icon(
                    _resetCodeSent
                        ? Icons.check_circle_outline_rounded
                        : Icons.send_rounded,
                    size: 20,
                  ),
            label: Text(
              _resetLoading
                  ? 'Przetwarzanie...'
                  : _resetCodeSent
                      ? 'Ustaw hasło i zaloguj się'
                      : 'Wyślij kod',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            onPressed: _resetLoading
                ? null
                : (_resetCodeSent
                    ? _handleConfirmPasswordReset
                    : _handleRequestPasswordReset),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (_resetCodeSent)
                TextButton(
                  onPressed: _resetLoading ? null : _handleRequestPasswordReset,
                  child: const Text('Wyślij kod ponownie'),
                )
              else
                const SizedBox.shrink(),
              TextButton(
                onPressed: () {
                  setState(() {
                    _awaitingPasswordReset = false;
                    _resetCodeSent = false;
                    _authErrorMessage = null;
                  });
                },
                child: const Text('Wróć do logowania'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
