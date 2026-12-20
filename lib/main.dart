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
import 'theme/app_theme.dart';
import 'widgets/app_widgets.dart';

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
    return MaterialApp(
      title: 'Cold Storage WMS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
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
    await db.insert('users', {
      'username': 'admin',
      'password_hash': '10000:$salt:$hash',
      'role': 'ADMIN',
      // Seeded with the well-known default password: force a change at
      // first login (the login screen shows the change-password dialog).
      'must_change_password': 1,
    });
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
          return const _StartupSplash();
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: AppBackground(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SurfaceCard(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AppIconTile(Icons.error_outline_rounded, AppColors.danger, size: 54, filled: true),
                        const SizedBox(height: 16),
                        Text('Startup error', style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        Text('${snapshot.error}', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        return LoginScreen(db: db, authService: getIt.isRegistered<AuthService>() ? getIt<AuthService>() : null);
      },
    );
  }
}

class _StartupSplash extends StatelessWidget {
  const _StartupSplash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppGradients.hero),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandMark(size: 72),
              const SizedBox(height: 22),
              const Text('Cold Storage WMS', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.2)),
              const SizedBox(height: 8),
              Text('Preparing your workspace…', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.72))),
              const SizedBox(height: 26),
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white.withValues(alpha: 0.9)),
              ),
            ],
          ),
        ),
      ),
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
      body: AppBackground(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SurfaceCard(
                padding: const EdgeInsets.all(28),
                radius: 26,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AppIconTile(Icons.storage_rounded, AppColors.danger, size: 60, filled: true),
                    const SizedBox(height: 20),
                    Text('Database initialization failed', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 10),
                    Text(
                      'Could not open the local database. You can continue in limited mode (data will not persist).',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
                    ),
                    if (widget.errorMessage != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line)),
                        child: Text(widget.errorMessage!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 11.5, height: 1.4)),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      InfoBanner(_error!, isError: true),
                    ],
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: PrimaryButton(
                        label: _starting ? 'Starting…' : 'Continue in limited mode',
                        loading: _starting,
                        onPressed: _starting ? null : _continueInLimitedMode,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
