import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/features/documents/data/document_file_store.dart';
import 'package:tplanner/features/documents/data/documents_table.dart';
import 'package:tplanner/features/expenses/data/expense_repository.dart';
import 'package:tplanner/features/expenses/data/expenses_table.dart';
import 'package:tplanner/features/expenses/data/receipt_files.dart';
import 'package:tplanner/features/trips/data/trip_remover.dart';
import 'package:tplanner/features/trips/data/trip_repository.dart';

/// Cartella dei file che non riesce a cancellare [failing].
class _FailingStore extends DocumentFileStore {
  _FailingStore(super.baseDir, {required this.failing});
  final String failing;

  @override
  Future<void> delete(String fileName) {
    if (fileName == failing) throw const FileSystemException('bloccato');
    return super.delete(fileName);
  }
}

void main() {
  late AppDatabase db;
  late TripRepository repo;
  late Directory tmp;

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    repo = TripRepository(db);
    tmp = await Directory.systemTemp.createTemp('tplanner_remover_');
  });

  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  Future<File> put(String folder, String name) async {
    final file = File('${tmp.path}/$folder/$name');
    await file.create(recursive: true);
    return file;
  }

  Future<String> tripWithFiles() async {
    final id = await repo.createTrip(
      title: 'Giappone',
      destination: 'Tokyo',
      startDate: DateTime(2027, 4, 1),
      endDate: DateTime(2027, 4, 15),
      timeZone: 'Asia/Tokyo',
      baseCurrency: 'JPY',
    );
    for (final name in ['a.pdf', 'b.pdf']) {
      await db
          .into(db.documents)
          .insert(
            DocumentsCompanion.insert(
              tripId: id,
              title: name,
              kind: DocumentKind.pdf,
              fileName: name,
            ),
          );
    }
    await ExpenseRepository(db).createExpense(
      tripId: id,
      amountMinor: 1000,
      currency: 'JPY',
      baseAmountMinor: 1000,
      fxRateToBase: 1,
      fxRateDate: DateTime.utc(2027, 4, 2),
      fxSource: FxSource.identity,
      category: ExpenseCategory.food,
      date: DateTime.utc(2027, 4, 2),
      receiptFileName: 'r.jpg',
    );
    return id;
  }

  test('toglie dal telefono documenti e scontrini del viaggio', () async {
    final id = await tripWithFiles();
    final a = await put('documents', 'a.pdf');
    final b = await put('documents', 'b.pdf');
    final r = await put('receipts', 'r.jpg');
    final keep = await put('documents', 'altro.pdf');

    await TripRemover(
      repo,
      DocumentFileStore(() async => tmp),
      ReceiptFiles(DocumentFileStore(() async => tmp, folder: 'receipts')),
    ).remove(id);

    expect(await repo.watchTrip(id).first, isNull);
    expect(await a.exists(), isFalse);
    expect(await b.exists(), isFalse);
    expect(await r.exists(), isFalse);
    expect(await keep.exists(), isTrue);
  });

  test('un file che non si cancella non ferma gli altri', () async {
    final id = await tripWithFiles();
    final a = await put('documents', 'a.pdf');
    final b = await put('documents', 'b.pdf');
    final r = await put('receipts', 'r.jpg');

    await TripRemover(
      repo,
      _FailingStore(() async => tmp, failing: 'a.pdf'),
      ReceiptFiles(DocumentFileStore(() async => tmp, folder: 'receipts')),
    ).remove(id);

    expect(await repo.watchTrip(id).first, isNull);
    expect(await a.exists(), isTrue, reason: 'non si è potuto cancellare');
    expect(await b.exists(), isFalse);
    expect(await r.exists(), isFalse);
  });
}
