import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/documents/data/document_file_store.dart';
import 'package:tplanner/features/documents/data/screen_brightness_controller.dart';
import 'package:tplanner/features/documents/ui/document_viewer_screen.dart';
import 'package:tplanner/features/expenses/data/expense_providers.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/expenses/data/receipt_files.dart';
import 'package:tplanner/features/expenses/ui/receipt_viewer_screen.dart';
import 'package:tplanner/features/trips/data/trip_providers.dart';

import '../../helpers/localized_app.dart';
import '../../helpers/settle.dart';
import '../documents/documents_test_helpers.dart';

final _redPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
);

class _FakeBrightness implements ScreenBrightnessController {
  final calls = <String>[];

  @override
  Future<void> setMax() async => calls.add('setMax');

  @override
  Future<void> reset() async => calls.add('reset');
}

void main() {
  late AppDatabase db;
  late Directory tmp;
  late Directory base;
  late DocumentFileStore store;
  late _FakeBrightness brightness;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('tplanner_receipt_viewer_');
    base = Directory('${tmp.path}/app')..createSync();
    store = DocumentFileStore(() async => base, folder: 'receipts');
    brightness = _FakeBrightness();
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  Future<String> addExpense(WidgetTester tester, {String? receipt}) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    String? fileName;
    if (receipt != null) {
      final path = writeSource(tmp, receipt, _redPng);
      fileName = await tester.runAsync(() => ReceiptFiles(store).import(path));
    }
    return (await tester.runAsync(
      () => ExpenseRepository(db).createExpense(
        tripId: 'viaggio',
        amountMinor: 1200,
        currency: 'JPY',
        baseAmountMinor: 732,
        fxRateToBase: 0.0061,
        fxRateDate: DateTime.utc(2027, 4, 1),
        fxSource: FxSource.ecb,
        category: ExpenseCategory.food,
        date: DateTime(2027, 4, 1),
        receiptFileName: fileName,
      ),
    ))!;
  }

  Future<void> open(WidgetTester tester, String expenseId) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          receiptFileStoreProvider.overrideWithValue(store),
          screenBrightnessControllerProvider.overrideWithValue(brightness),
          documentPdfViewProvider.overrideWithValue(
            (file, onError) => Text('PDF ${file.path.split('/').last}'),
          ),
        ],
        child: localizedApp(
          ReceiptViewerScreen(tripId: 'viaggio', expenseId: expenseId),
        ),
      ),
    );
    await settleIo(tester);
  }

  testWidgets('spesa con scontrino: immagine e luminosità al massimo', (
    tester,
  ) async {
    final id = await addExpense(tester, receipt: 'scontrino.png');
    await open(tester, id);

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Scontrino non disponibile'), findsNothing);
    expect(find.byTooltip('Chiudi'), findsOneWidget);
    expect(brightness.calls, ['setMax']);

    await tester.pumpWidget(const SizedBox());
    expect(brightness.calls, ['setMax', 'reset']);
    await closeDatabase(tester, db.close);
  });

  testWidgets('spesa senza scontrino: messaggio', (tester) async {
    final id = await addExpense(tester);
    await open(tester, id);

    expect(find.text('Scontrino non disponibile'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    await closeDatabase(tester, db.close);
  });

  testWidgets('file dello scontrino sparito: messaggio', (tester) async {
    final id = await addExpense(tester, receipt: 'scontrino.png');
    Directory('${base.path}/receipts').deleteSync(recursive: true);
    await open(tester, id);

    expect(find.text('Scontrino non disponibile'), findsOneWidget);
    await closeDatabase(tester, db.close);
  });
}
