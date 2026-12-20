import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../constants/app_version.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';
import 'home_dashboard.dart';

class LoginScreen extends StatefulWidget {
  final Database db;
  final AuthService? authService;

  const LoginScreen({super.key, required this.db, this.authService});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _otpController = TextEditingController();
  final _passwordFocus = FocusNode();

  bool _isLoading = false;
  bool _showOtp = false;
  bool _rememberMe = false;
  bool _obscure = true;
  String? _errorMessage;
  Timer? _otpTimer;
  int _otpCountdown = 0;
  int? _otpUserId;

  @override
  void initState() {
    super.initState();
    _loadSavedCredentials();
  }

  Future<void> _loadSavedCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    // Security: passwords are never persisted anymore. Purge any copy
    // left by older versions of the app.
    await prefs.remove('saved_password');
    final savedUser = prefs.getString('saved_username');
    final remember = prefs.getBool('remember_me') ?? false;
    if (remember && savedUser != null && savedUser.isNotEmpty) {
      setState(() {
        _usernameController.text = savedUser;
        _rememberMe = true;
      });
    }
  }

  Future<void> _saveCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    if (_rememberMe) {
      // Remember the username only — the password is always typed in.
      await prefs.setString('saved_username', _usernameController.text);
      await prefs.remove('saved_password');
      await prefs.setBool('remember_me', true);
    } else {
      await prefs.remove('saved_username');
      await prefs.remove('saved_password');
      await prefs.setBool('remember_me', false);
    }
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final username = _usernameController.text.trim();
      final password = _passwordController.text;
      final maps = await widget.db
          .query('users', where: 'username = ?', whereArgs: [username]);
      if (maps.isEmpty) throw Exception('Invalid username or password');
      final user = maps.first;
      final storedHash = user['password_hash'] as String;
      final role = user['role'] as String;
      final userId = user['id'] as int;
      final auth = widget.authService ?? AuthService(widget.db);
      final isValid = await auth.verifyPassword(password, storedHash);
      if (!isValid) throw Exception('Invalid username or password');

      final hasFace = user['face_embedding'] != null;
      if (hasFace && !_showOtp) {
        _otpUserId = userId;
        _sendOtp(userId);
        return;
      }

      if (_showOtp) {
        final otp = _otpController.text.trim();
        final otpMaps = await widget.db.query(
          'otps',
          where: 'user_id = ? AND code = ? AND expires_at > ? AND verified = 0',
          whereArgs: [userId, otp, DateTime.now().millisecondsSinceEpoch],
        );
        if (otpMaps.isEmpty) throw Exception('Invalid or expired OTP');
        await widget.db.update('otps', {'verified': 1},
            where: 'id = ?', whereArgs: [otpMaps.first['id']]);
      }

      // Accounts still on the seeded default password must change it
      // before they can enter the workspace.
      final mustChange = (user['must_change_password'] as num?)?.toInt() ?? 0;
      if (mustChange == 1) {
        final changed = await _forcePasswordChange(userId);
        if (!changed) {
          if (mounted)
            setState(() {
              _isLoading = false;
              _errorMessage = null;
            });
          return;
        }
      }

      await _saveCredentials();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('logged_in_user_id', userId);
      await prefs.setString('logged_in_username', username);
      await prefs.setString('logged_in_role', role);
      if (mounted) {
        Navigator.pushReplacement(
            context,
            MaterialPageRoute(
                builder: (_) => HomeDashboard.fromLocator(
                    userId: userId, username: username, role: role)));
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  /// Modal that forces a password change for default-credential accounts.
  /// Returns true when the password was changed, false when declined.
  Future<bool> _forcePasswordChange(int userId) async {
    final auth = widget.authService ?? AuthService(widget.db);
    final newPass = TextEditingController();
    final confirmPass = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var busy = false;
    String? error;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Change default password'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This account is still using the factory default password. '
                  'Set a new password (at least 8 characters) to continue.',
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: newPass,
                  obscureText: true,
                  autofocus: true,
                  decoration: const InputDecoration(
                      labelText: 'New password',
                      prefixIcon: Icon(Icons.lock_outline)),
                  validator: (v) => (v == null || v.length < 8)
                      ? 'Use at least 8 characters'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: confirmPass,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: 'Confirm new password',
                      prefixIcon: Icon(Icons.lock_reset)),
                  validator: (v) =>
                      v != newPass.text ? 'Passwords do not match' : null,
                ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(error!,
                      style: TextStyle(
                          color: Theme.of(dialogContext).colorScheme.error,
                          fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  busy ? null : () => Navigator.of(dialogContext).pop(false),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await auth.changePassword(
                            userId, _passwordController.text, newPass.text);
                        await widget.db.update(
                            'users', {'must_change_password': 0},
                            where: 'id = ?', whereArgs: [userId]);
                        if (dialogContext.mounted)
                          Navigator.of(dialogContext).pop(true);
                      } catch (e) {
                        setDialogState(() {
                          busy = false;
                          error = e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              child: const Text('Change & continue'),
            ),
          ],
        ),
      ),
    );

    newPass.dispose();
    confirmPass.dispose();
    return result ?? false;
  }

  Future<void> _sendOtp(int userId) async {
    final otp = (100000 + Random().nextInt(900000)).toString();
    final expiresAt =
        DateTime.now().add(const Duration(minutes: 5)).millisecondsSinceEpoch;
    await widget.db.insert('otps', {
      'user_id': userId,
      'code': otp,
      'expires_at': expiresAt,
      'verified': 0
    });
    if (mounted) {
      // No SMS gateway is configured in this build, so the code is shown
      // in an explicit dialog (instead of a transient snackbar) — the
      // user must acknowledge it before continuing.
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Verification code'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                otp,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6),
              ),
              const SizedBox(height: 10),
              Text(
                'Demo mode: no SMS gateway is configured, so the code is shown here. '
                'It expires in 5 minutes.',
                textAlign: TextAlign.center,
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text("Got it"),
            ),
          ],
        ),
      );
    }
    setState(() {
      _showOtp = true;
      _isLoading = false;
      _startOtpCountdown();
    });
  }

  void _startOtpCountdown() {
    _otpTimer?.cancel();
    _otpCountdown = 300;
    _otpTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _otpCountdown--;
        if (_otpCountdown <= 0) {
          timer.cancel();
          _showOtp = false;
        }
      });
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    _passwordFocus.dispose();
    _otpTimer?.cancel();
    super.dispose();
  }

  Future<bool> _onWillPop() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Exit Cold Storage WMS?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Exit'),
          ),
        ],
      ),
    );
    return shouldExit ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final shouldPop = await _onWillPop();
        if (!mounted || !shouldPop) return;
        navigator.pop();
      },
      child: Scaffold(
        backgroundColor: AppColors.navy,
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: AppGradients.hero),
          child: Stack(
            children: [
              // Soft decorative glows.
              Positioned(
                top: -140,
                right: -100,
                child: IgnorePointer(
                  child: Container(
                    width: 380,
                    height: 380,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        AppColors.sky.withValues(alpha: 0.22),
                        AppColors.sky.withValues(alpha: 0)
                      ]),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -180,
                left: -120,
                child: IgnorePointer(
                  child: Container(
                    width: 460,
                    height: 460,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        AppColors.teal.withValues(alpha: 0.35),
                        AppColors.teal.withValues(alpha: 0)
                      ]),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1080),
                      child: LayoutBuilder(builder: (context, c) {
                        final wide = c.maxWidth >= 900;
                        if (!wide) {
                          return Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 460),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _compactBrand(),
                                  const SizedBox(height: 22),
                                  _loginCard(),
                                  const SizedBox(height: 18),
                                  _footer(),
                                ],
                              ),
                            ),
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Expanded(child: _BrandPanel()),
                            const SizedBox(width: 48),
                            SizedBox(
                              width: 450,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _loginCard(),
                                  const SizedBox(height: 16),
                                  _footer(),
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _compactBrand() {
    return Row(
      children: [
        const BrandMark(size: 44, dark: true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Cold Storage WMS',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.2)),
              const SizedBox(height: 2),
              Text('Cold-chain operations, beautifully organized',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.7))),
            ],
          ),
        ),
      ],
    );
  }

  Widget _footer() {
    return Center(
      child: Text(
        'Offline-first  •  Secure local access  •  ${AppVersion.display}',
        style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.55),
            letterSpacing: 0.2),
      ),
    );
  }

  Widget _loginCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 40,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      padding: const EdgeInsets.all(26),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: AppGradients.soft(AppColors.teal),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: AppColors.teal.withValues(alpha: 0.16)),
                  ),
                  child: const Icon(Icons.lock_outline_rounded,
                      color: AppColors.teal, size: 23),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Welcome back',
                          style: TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.3)),
                      const SizedBox(height: 2),
                      Text(
                          _showOtp
                              ? 'Enter the verification code to continue'
                              : 'Sign in to your workspace',
                          style: const TextStyle(
                              fontSize: 13, color: AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            if (_errorMessage != null) ...[
              InfoBanner(_errorMessage!, isError: true),
              const SizedBox(height: 14),
            ],
            TextFormField(
              controller: _usernameController,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
              decoration: const InputDecoration(
                labelText: 'Username',
                hintText: 'Enter username',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Please enter username'
                  : null,
            ),
            const SizedBox(height: 13),
            TextFormField(
              controller: _passwordController,
              focusNode: _passwordFocus,
              obscureText: _obscure,
              textInputAction:
                  _showOtp ? TextInputAction.next : TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) {
                if (!_showOtp && !_isLoading) _login();
              },
              decoration: InputDecoration(
                labelText: 'Password',
                hintText: 'Enter password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(_obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Please enter password' : null,
            ),
            if (_showOtp) ...[
              const SizedBox(height: 13),
              TextFormField(
                controller: _otpController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) {
                  if (!_isLoading) _login();
                },
                decoration: InputDecoration(
                  labelText: 'Verification code',
                  hintText: '6-digit code',
                  prefixIcon: const Icon(Icons.security_rounded),
                  suffixIcon: _otpCountdown > 0
                      ? Center(
                          widthFactor: 1,
                          child: Container(
                            margin: const EdgeInsets.only(right: 10),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                                color: AppColors.teal.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8)),
                            child: Text(
                              '${(_otpCountdown ~/ 60).toString().padLeft(2, '0')}:${(_otpCountdown % 60).toString().padLeft(2, '0')}',
                              style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.teal),
                            ),
                          ),
                        )
                      : null,
                  helperText: _otpCountdown <= 0
                      ? 'OTP expired — resend a new code'
                      : null,
                ),
                validator: (v) => (_showOtp && (v == null || v.trim().isEmpty))
                    ? 'Please enter OTP'
                    : null,
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  height: 26,
                  width: 26,
                  child: Checkbox(
                      value: _rememberMe,
                      onChanged: (v) =>
                          setState(() => _rememberMe = v ?? false)),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => setState(() => _rememberMe = !_rememberMe),
                  child: const Text('Remember me',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.slate)),
                ),
                const Spacer(),
                if (_showOtp)
                  TextButton(
                    onPressed:
                        _otpUserId == null ? null : () => _sendOtp(_otpUserId!),
                    child: const Text('Resend OTP'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Sign in',
              icon: Icons.arrow_forward_rounded,
              loading: _isLoading,
              height: 54,
              onPressed: _isLoading ? null : _login,
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    const features = [
      (Icons.inventory_2_outlined, 'Live inventory'),
      (Icons.badge_outlined, 'Gatepass workflow'),
      (Icons.account_balance_outlined, 'Finance & GST'),
      (Icons.thermostat_outlined, 'Cold-chain monitoring'),
      (Icons.qr_code_scanner_rounded, 'Barcode operations'),
      (Icons.cloud_sync_outlined, 'Offline sync'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const BrandMark(size: 54, dark: true),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('COLD STORAGE',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2.2,
                          color: AppColors.sky)),
                  Text('Warehouse OS',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.86))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 34),
          const Text(
            'Run your cold\nstorage with clarity.',
            style: TextStyle(
                fontSize: 42,
                fontWeight: FontWeight.w800,
                height: 1.08,
                letterSpacing: -1.0,
                color: Colors.white),
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Text(
              'One calm, beautifully organized workspace for inventory, gatepasses, dispatch, finance and temperature — built for fast warehouse floors.',
              style: TextStyle(
                  fontSize: 15,
                  height: 1.55,
                  color: Colors.white.withValues(alpha: 0.72)),
            ),
          ),
          const SizedBox(height: 30),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final f in features)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(13),
                    border:
                        Border.all(color: Colors.white.withValues(alpha: 0.12)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(f.$1, size: 17, color: AppColors.sky),
                      const SizedBox(width: 8),
                      Text(f.$2,
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 32),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.offline_bolt_rounded,
                    color: AppColors.sky, size: 20),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    'Works fully offline. Sync across devices when you are back online.',
                    style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.78)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
