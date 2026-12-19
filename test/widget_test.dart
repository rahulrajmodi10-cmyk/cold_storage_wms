// Smoke test: the app boots with a real (in-memory) database, runs all
// migrations, registers the service locator, and shows the login gate.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'package:cold_storage_wms/main.dart';
import 'package:cold_storage_wms/service_locator.dart';
import 'helpers/test_db.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  testWidgets('App builds smoke test', (WidgetTester tester) async {
    // sqflite FFI keeps a background isolate alive, which never lets the
    // fake-async test zone go idle — so all database work runs via runAsync.
    final db = (await tester.runAsync<Database>(() async {
      getIt.reset();
      final db = await createTestDatabase();
      setupServiceLocator(db);
      return db;
    }))!;

    await tester.pumpWidget(const ColdStorageWMS(dbInitSuccess: true));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // Auth gate should render without crashing (login or a startup indicator).
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.runAsync(() => db.close());
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('Android back at login root asks before exiting', (WidgetTester tester) async {
    final db = (await tester.runAsync<Database>(() async {
      getIt.reset();
      final db = await createTestDatabase();
      setupServiceLocator(db);
      return db;
    }))!;

    await tester.pumpWidget(const ColdStorageWMS(dbInitSuccess: true));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Exit Cold Storage WMS?'), findsNothing);

    // Simulate the platform back button at the root route. The app must
    // show its exit confirmation instead of popping/closing immediately.
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Exit Cold Storage WMS?'), findsOneWidget);
    expect(find.text('Stay'), findsOneWidget);
    expect(find.text('Exit'), findsOneWidget);

    await tester.tap(find.text('Stay'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Exit Cold Storage WMS?'), findsNothing);
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.runAsync(() => db.close());
  }, timeout: const Timeout(Duration(minutes: 5)));
}
