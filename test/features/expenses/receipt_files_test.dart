import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/features/documents/data/document_file_store.dart';
import 'package:tplanner/features/expenses/data/receipt_files.dart';

void main() {
  late Directory tmp;
  late Directory base;
  late ReceiptFiles receipts;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('tplanner_receipts_');
    base = Directory('${tmp.path}/app')..createSync();
    receipts = ReceiptFiles(
      DocumentFileStore(() async => base, folder: 'receipts'),
    );
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  String source(String name) =>
      (File('${tmp.path}/$name')..writeAsBytesSync(const [1, 2, 3])).path;

  test('due import dello stesso file: due nomi nuovi in receipts/', () async {
    final path = source('Scontrino.JPG');
    final first = await receipts.import(path);
    final second = await receipts.import(path);

    expect(first, isNot(second));
    expect(first, endsWith('.jpg'));
    expect(File('${base.path}/receipts/$first').existsSync(), isTrue);
    expect(File('${base.path}/receipts/$second').existsSync(), isTrue);
    expect(Directory('${base.path}/documents').existsSync(), isFalse);
    expect(
      (await receipts.fileFor(first)).path,
      '${base.path}/receipts/$first',
    );
  });

  test('delete toglie il file; se manca non fa nulla', () async {
    final name = await receipts.import(source('s.png'));
    await receipts.delete(name);
    expect(File('${base.path}/receipts/$name').existsSync(), isFalse);
    await receipts.delete(name);
  });

  test('un file .txt non è accettato', () {
    expect(
      receipts.import(source('nota.txt')),
      throwsA(isA<UnsupportedDocumentException>()),
    );
  });

  test('i documenti restano nella loro cartella', () async {
    final docs = DocumentFileStore(() async => base);
    final name = await docs.import(source('b.pdf'), 'doc');
    expect(File('${base.path}/documents/$name').existsSync(), isTrue);
  });
}
