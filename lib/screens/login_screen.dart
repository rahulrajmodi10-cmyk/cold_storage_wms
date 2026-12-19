import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../services/auth_service.dart';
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
    final savedUser = prefs.getString('saved_username');
    final savedPass = prefs.getString('saved_password');
    final remember = prefs.getBool('remember_me') ?? false;
    if (remember && savedUser != null && savedPass != null) {
      setState(() {
        _usernameController.text = savedUser;
        _passwordController.text = savedPass;
        _rememberMe = true;
      });
    }
  }

  Future<void> _saveCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    if (_rememberMe) {
      await prefs.setString('saved_username', _usernameController.text);
      await prefs.setString('saved_password', _passwordController.text);
      await prefs.setBool('remember_me', true);
    } else {
      await prefs.remove('saved_username');
      await prefs.remove('saved_password');
      await prefs.setBool('remember_me', false);
    }
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _isLoading = true; _errorMessage = null; });
    try {
      final username = _usernameController.text.trim();
      final password = _passwordController.text;
      final maps = await widget.db.query('users', where: 'username = ?', whereArgs: [username]);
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
        await widget.db.update('otps', {'verified': 1}, where: 'id = ?', whereArgs: [otpMaps.first['id']]);
      }

      await _saveCredentials();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('logged_in_user_id', userId);
      await prefs.setString('logged_in_username', username);
      await prefs.setString('logged_in_role', role);
      if (mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => HomeDashboard.fromLocator(userId: userId, username: username, role: role)));
      }
    } catch (e) {
      setState(() { _errorMessage = e.toString().replaceFirst('Exception: ', ''); _isLoading = false; });
    }
  }

  Future<void> _sendOtp(int userId) async {
    final otp = (100000 + Random().nextInt(900000)).toString();
    final expiresAt = DateTime.now().add(const Duration(minutes: 5)).millisecondsSinceEpoch;
    await widget.db.insert('otps', {'user_id': userId, 'code': otp, 'expires_at': expiresAt, 'verified': 0});
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Demo OTP: $otp (expires in 5 min)'), behavior: SnackBarBehavior.floating));
    }
    setState(() { _showOtp = true; _isLoading = false; _startOtpCountdown(); });
  }

  void _startOtpCountdown() {
    _otpTimer?.cancel();
    _otpCountdown = 300;
    _otpTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) { timer.cancel(); return; }
      setState(() {
        _otpCountdown--;
        if (_otpCountdown <= 0) { timer.cancel(); _showOtp = false; }
      });
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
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
    final theme = Theme.of(context);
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
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF0FDFA), Color(0xFFF6F8FB), Color(0xFFEFF6FF)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: LayoutBuilder(builder: (context, c) {
                  final wide = c.maxWidth >= 860;
                  final card = _loginCard(theme);
                  if (!wide) return card;
                  return Row(
                    children: [
                      Expanded(child: _brandPanel()),
                      const SizedBox(width: 28),
                      SizedBox(width: 440, child: card),
                    ],
                  );
                }),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _brandPanel() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64, height: 64,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF0F766E), Color(0xFF14B8A6)]),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [BoxShadow(color: const Color(0xFF0F766E).withValues(alpha: 0.25), blurRadius: 20, offset: const Offset(0, 8))],
            ),
            child: const Icon(Icons.ac_unit_rounded, color: Colors.white, size: 34),
          ),
          const SizedBox(height: 24),
          const Text('Cold Storage\nWMS', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, height: 1.1, color: Color(0xFF0F172A))),
          const SizedBox(height: 14),
          const Text('Manage inventory, gatepasses, finance, logistics and temperature — all in one place.', style: TextStyle(fontSize: 16, color: Color(0xFF64748B), height: 1.5)),
          const SizedBox(height: 28),
          const Wrap(spacing: 10, runSpacing: 10, children: [
            _FeatureChip(icon: Icons.inventory_2_outlined, label: 'Inventory'),
            _FeatureChip(icon: Icons.badge_outlined, label: 'Gatepass'),
            _FeatureChip(icon: Icons.account_balance_outlined, label: 'Finance & GST'),
            _FeatureChip(icon: Icons.qr_code_scanner, label: 'Barcode'),
            _FeatureChip(icon: Icons.thermostat_outlined, label: 'Cold chain'),
          ]),
        ],
      ),
    );
  }

  Widget _loginCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Container(
                  width: 48, height: 48,
                  decoration: BoxDecoration(color: const Color(0xFF0F766E).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.lock_outline_rounded, color: Color(0xFF0F766E)),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Welcome back', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                    SizedBox(height: 2),
                    Text('Sign in to your workspace', style: TextStyle(color: Color(0xFF64748B))),
                  ]),
                ),
              ]),
              const SizedBox(height: 24),
              if (_errorMessage != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFECACA))),
                  child: Row(children: [
                    const Icon(Icons.error_outline, color: Color(0xFFDC2626), size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_errorMessage!, style: const TextStyle(color: Color(0xFFB91C1C)))),
                  ]),
                ),
              const Text('Username', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(height: 6),
              TextFormField(
                controller: _usernameController,
                decoration: const InputDecoration(hintText: 'Enter username', prefixIcon: Icon(Icons.person_outline)),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter username' : null,
              ),
              const SizedBox(height: 14),
              const Text('Password', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(height: 6),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscure,
                decoration: InputDecoration(
                  hintText: 'Enter password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined), onPressed: () => setState(() => _obscure = !_obscure)),
                ),
                validator: (v) => (v == null || v.isEmpty) ? 'Please enter password' : null,
              ),
              if (_showOtp) ...[
                const SizedBox(height: 14),
                const Text('OTP Code', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _otpController,
                  decoration: InputDecoration(
                    hintText: '6-digit code',
                    prefixIcon: const Icon(Icons.security_outlined),
                    helperText: _otpCountdown > 0 ? 'Expires in ${(_otpCountdown ~/ 60).toString().padLeft(2, '0')}:${(_otpCountdown % 60).toString().padLeft(2, '0')}' : 'OTP expired',
                  ),
                  validator: (v) => (_showOtp && (v == null || v.trim().isEmpty)) ? 'Please enter OTP' : null,
                ),
              ],
              const SizedBox(height: 8),
              Row(children: [
                SizedBox(
                  height: 24, width: 24,
                  child: Checkbox(value: _rememberMe, onChanged: (v) => setState(() => _rememberMe = v ?? false)),
                ),
                const SizedBox(width: 8),
                const Text('Remember me', style: TextStyle(color: Color(0xFF475569))),
                const Spacer(),
                if (_showOtp)
                  TextButton(onPressed: _otpUserId == null ? null : () => _sendOtp(_otpUserId!), child: const Text('Resend OTP')),
              ]),
              const SizedBox(height: 20),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _login,
                  child: _isLoading
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                      : const Text('Sign in'),
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE6EAF2))),
                child: const Row(children: [
                  Icon(Icons.info_outline, size: 18, color: Color(0xFF64748B)),
                  SizedBox(width: 10),
                  Expanded(child: Text('Demo: admin / admin123', style: TextStyle(color: Color(0xFF64748B), fontSize: 13))),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _FeatureChip({required this.icon, required this.label});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE6EAF2))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: const Color(0xFF0F766E)),
        const SizedBox(width: 8),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w500, color: Color(0xFF334155))),
      ]),
    );
  }
}
