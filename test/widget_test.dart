// Smoke test: the app boots with a real (in-memory) database, runs all
// migrations, registers the service locator, and shows the main navigation.

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:cold_storage_wms/main.dart';
import 'package:cold_storage_wms/service_locator.dart';
import 'helpers/test_db.dart';

void main() {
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
    // Pump a few frames instead of pumpAndSettle: screens may schedule
    // periodic work, which would keep pumpAndSettle waiting forever.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    // Main navigation destinations are visible.
    expect(find.text('Inventory'), findsOneWidget);
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('Logistics'), findsOneWidget);
    expect(find.text('AI Camera'), findsOneWidget);
    expect(find.text('Gatepass'), findsOneWidget);
    expect(find.text('Barcode'), findsOneWidget);

    await tester.runAsync(() => db.close());
  }, timeout: const Timeout(Duration(minutes: 5)));
}
