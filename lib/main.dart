import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart' show databaseFactorySqflitePlugin;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart';
import 'service_locator.dart';
import 'screens/login_screen.dart';
import 'services/auth_service.dart';
import 'db/migrations/migration_registry.dart';
import 'services/sla_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Use the sqflite plugin factory on Android/iOS. The FFI factory is
  // desktop-only: its default databases path is a relative
  // '.dart_tool/sqflite_common_ffi/databases' folder, which is not
  // writable on Android, so openDatabase always failed on device
  // ("Database initialization failed"). Desktop/tests keep FFI.
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    databaseFactory = databaseFactorySqflitePlugin;
  } else {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  bool dbInitSuccess = false;
  String? dbInitError;
  try {
    final db = await _initDatabase();
    setupServiceLocator(db);
    try {
      getIt<SLAService>().start();
    } catch (_) {}
    dbInitSuccess = true;
  } catch (e, s) {
    dbInitError = '$e';
    debugPrint('Database init failed: $e\n$s');
  }

  runApp(ColdStorageWMS(dbInitSuccess: dbInitSuccess, dbInitError: dbInitError));
}

Future<Database> _initDatabase() async {
  final path = join(await getDatabasesPath(), 'wms.db');
  return await openDatabase(
    path,
    version: MigrationRegistry.currentVersion,
    onCreate: (db, version) async {
      await MigrationRegistry.runMigrationsUpTo(db, version);
    },
    onUpgrade: (db, oldVersion, newVersion) async {
      await MigrationRegistry.runMigrationsFromTo(db, oldVersion, newVersion);
    },
  );
}

class ColdStorageWMS extends StatelessWidget {
  final bool dbInitSuccess;
  final String? dbInitError;
  const ColdStorageWMS({super.key, required this.dbInitSuccess, this.dbInitError});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF0F766E);
    final colorScheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light);
    final base = ThemeData(useMaterial3: true, colorScheme: colorScheme, scaffoldBackgroundColor: const Color(0xFFF6F8FB));

    return MaterialApp(
      title: 'Cold Storage WMS',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 1,
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF0F172A),
          surfaceTintColor: Colors.white,
          titleTextStyle: TextStyle(color: Color(0xFF0F172A), fontSize: 20, fontWeight: FontWeight.w700),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          surfaceTintColor: Colors.white,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE6EAF2))),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFD7DFEA))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFD7DFEA))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: seed, width: 1.4)),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: seed,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            textStyle: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            textStyle: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            side: const BorderSide(color: Color(0xFFD7DFEA)),
            foregroundColor: const Color(0xFF0F172A),
          ),
        ),
        navigationRailTheme: NavigationRailThemeData(
          backgroundColor: Colors.white,
          indicatorColor: seed.withValues(alpha: 0.12),
          selectedIconTheme: const IconThemeData(color: seed),
          selectedLabelTextStyle: const TextStyle(color: seed, fontWeight: FontWeight.w600),
          unselectedLabelTextStyle: const TextStyle(color: Color(0xFF64748B)),
          unselectedIconTheme: const IconThemeData(color: Color(0xFF64748B)),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: seed.withValues(alpha: 0.12),
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
                fontSize: 12,
                fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
                color: states.contains(WidgetState.selected) ? seed : const Color(0xFF64748B),
              )),
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(color: states.contains(WidgetState.selected) ? seed : const Color(0xFF64748B))),
        ),
        chipTheme: base.chipTheme.copyWith(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), side: const BorderSide(color: Color(0xFFE6EAF2))),
        dividerTheme: const DividerThemeData(color: Color(0xFFE6EAF2), thickness: 1),
      ),
      home: dbInitSuccess ? const AuthGate() : DatabaseErrorScreen(errorMessage: dbInitError),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Future<void> _ready;
  @override
  void initState() {
    super.initState();
    _ready = _ensureDefaultAdmin();
  }

  Future<void> _ensureDefaultAdmin() async {
    final db = getIt<Database>();
    final rows = await db.query('users', columns: ['id'], limit: 1);
    if (rows.isNotEmpty) return;
    const password = 'admin123';
    const salt = 'c3RvcmFnZV9zYWx0';
    final hash = _pbkdf2Hash(password, salt, 10000, 32);
    await db.insert('users', {'username': 'admin', 'password_hash': '10000:$salt:$hash', 'role': 'ADMIN'});
  }

  static String _pbkdf2Hash(String password, String saltBase64, int iterations, int length) {
    final salt = base64Decode(saltBase64);
    final passwordBytes = utf8.encode(password);
    final hmacSha256 = Hmac(sha256, passwordBytes);
    final result = <int>[];
    final blockCount = (length / 32).ceil();
    for (int blockIndex = 1; blockIndex <= blockCount; blockIndex++) {
      final blockInput = <int>[...salt, ..._intToBytes(blockIndex)];
      List<int> u = hmacSha256.convert(blockInput).bytes;
      var f = List<int>.from(u);
      for (int i = 1; i < iterations; i++) {
        u = hmacSha256.convert(u).bytes;
        f = _xor(f, u);
      }
      result.addAll(f);
    }
    return base64Encode(result.sublist(0, length));
  }

  static List<int> _xor(List<int> a, List<int> b) {
    final out = <int>[];
    for (int i = 0; i < a.length && i < b.length; i++) {
      out.add(a[i] ^ b[i]);
    }
    return out;
  }

  static List<int> _intToBytes(int value) => [(value >> 24) & 0xFF, (value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF];

  @override
  Widget build(BuildContext context) {
    final db = getIt<Database>();
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Scaffold(body: Center(child: Text('Startup error: ${snapshot.error}')));
        }
        return LoginScreen(db: db, authService: getIt.isRegistered<AuthService>() ? getIt<AuthService>() : null);
      },
    );
  }
}

class DatabaseErrorScreen extends StatefulWidget {
  final String? errorMessage;
  const DatabaseErrorScreen({super.key, this.errorMessage});
  @override
  State<DatabaseErrorScreen> createState() => _DatabaseErrorScreenState();
}

class _DatabaseErrorScreenState extends State<DatabaseErrorScreen> {
  bool _starting = false;
  String? _error;

  Future<void> _continueInLimitedMode() async {
    if (_starting) return;
    setState(() { _starting = true; _error = null; });
    try {
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: MigrationRegistry.currentVersion,
        onCreate: (db, version) async { await MigrationRegistry.runMigrationsUpTo(db, version); },
        onUpgrade: (db, oldVersion, newVersion) async { await MigrationRegistry.runMigrationsFromTo(db, oldVersion, newVersion); },
      );
      if (getIt.isRegistered<Database>()) {
        await getIt.reset();
      }
      setupServiceLocator(db);
      if (!mounted) return;
      runApp(const ColdStorageWMS(dbInitSuccess: true));
    } catch (e) {
      if (!mounted) return;
      setState(() { _starting = false; _error = 'Limited mode failed to start: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64, height: 64,
                    decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.error_outline, size: 34, color: Colors.red),
                  ),
                  const SizedBox(height: 18),
                  const Text('Database initialization failed', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  const Text('Could not open the local database. You can continue in limited mode (data will not persist).', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF64748B))),
                  if (widget.errorMessage != null) ...[const SizedBox(height: 10), Text(widget.errorMessage!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12))],
                  if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center)],
                  const SizedBox(height: 18),
                  SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _starting ? null : _continueInLimitedMode, child: Text(_starting ? 'Starting...' : 'Continue in limited mode'))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
