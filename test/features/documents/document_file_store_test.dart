import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:tplanner/features/documents/data/document_file_store.dart';
import 'package:tplanner/features/documents/data/documents_table.dart';

void main() {
  late Directory tmp;
  late Directory base;
  late DocumentFileStore store;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('tplanner_store_');
    base = Directory('${tmp.path}/app');
    await base.create();
    store = DocumentFileStore(() async => base);
  });

  tearDown(() => tmp.delete(recursive: true));

  /// Crea un file sorgente fuori dalla cartella dell'app.
  Future<File> source(String name, List<int> bytes) async {
    final file = File('${tmp.path}/$name');
    await file.writeAsBytes(bytes);
    return file;
  }

  /// I file presenti nella cartella documenti (vuota se non esiste).
  List<String> storedNames() {
    final dir = Directory('${base.path}/documents');
    if (!dir.existsSync()) return [];
    return dir.listSync().map((e) => e.uri.pathSegments.last).toList();
  }

  test('documentKindForPath', () {
    expect(documentKindForPath('/a/b/Biglietto.PDF'), DocumentKind.pdf);
    expect(documentKindForPath('qr.jpeg'), DocumentKind.image);
    expect(documentKindForPath('foto.HEIC'), DocumentKind.image);
    expect(documentKindForPath('foto.webp'), DocumentKind.image);
    expect(documentKindForPath('lettera.docx'), isNull);
    expect(documentKindForPath('senza_estensione'), isNull);
  });

  test('import di un pdf: <id>.pdf con gli stessi byte', () async {
    final src = await source('Biglietto.pdf', [1, 2, 3, 4, 5]);
    final name = await store.import(src.path, 'abc');
    expect(name, 'abc.pdf');
    final copied = await store.fileFor(name);
    expect(copied.path, '${base.path}/documents/abc.pdf');
    expect(await copied.readAsBytes(), [1, 2, 3, 4, 5]);
    // L'originale resta dov'era.
    expect(await src.exists(), isTrue);
  });

  test('estensione maiuscola: salvata in minuscolo', () async {
    final src = await source('QR.PNG', [9, 9]);
    expect(await store.import(src.path, 'abc'), 'abc.png');
    expect(storedNames(), ['abc.png']);
  });

  test('.docx: UnsupportedDocumentException e nessun file', () async {
    final src = await source('lettera.docx', [1]);
    await expectLater(
      store.import(src.path, 'abc'),
      throwsA(isA<UnsupportedDocumentException>()),
    );
    expect(storedNames(), isEmpty);
  });

  test('file oltre 50 MB: DocumentTooLargeException e nessun file', () async {
    // File sparso (truncate allunga il file senza scriverlo): occupa poco
    // sul disco ma ha la dimensione richiesta.
    final file = File('${tmp.path}/grande.pdf');
    final raf = await file.open(mode: FileMode.write);
    await raf.truncate(maxDocumentBytes + 1);
    await raf.close();
    await expectLater(
      store.import(file.path, 'abc'),
      throwsA(isA<DocumentTooLargeException>()),
    );
    expect(storedNames(), isEmpty);
  });

  test('esattamente 50 MB è accettato', () async {
    final file = File('${tmp.path}/limite.pdf');
    final raf = await file.open(mode: FileMode.write);
    await raf.truncate(maxDocumentBytes);
    await raf.close();
    expect(await store.import(file.path, 'abc'), 'abc.pdf');
  });

  test('sorgente inesistente: eccezione e nessun file', () async {
    await expectLater(
      store.import('${tmp.path}/sparito.pdf', 'abc'),
      throwsA(isA<FileSystemException>()),
    );
    expect(storedNames(), isEmpty);
  });

  test('delete toglie il file e non fallisce se manca', () async {
    final src = await source('a.pdf', [1]);
    final name = await store.import(src.path, 'abc');
    await store.delete(name);
    expect(storedNames(), isEmpty);
    await store.delete(name);
    await store.delete('mai-esistito.pdf');
  });

  group('protezione dei file', () {
    late List<String> protected;
    late DocumentFileStore guarded;

    setUp(() {
      protected = [];
      guarded = DocumentFileStore(
        () async => base,
        protect: (path) async {
          // Al momento della chiamata: c'è già il file finale?
          protected.add(path);
        },
      );
    });

    test(
      'import protegge la cartella prima della copia, poi il file',
      () async {
        final src = await source('Passaporto.pdf', [1, 2, 3]);
        final name = await guarded.import(src.path, 'abc');
        final dir = '${base.path}/documents';
        expect(protected, [dir, '$dir/$name']);
        expect(File('$dir/$name').existsSync(), isTrue);
      },
    );

    test('protectStored protegge la cartella con i file di prima', () async {
      await guarded.protectStored();
      expect(protected, isEmpty, reason: 'la cartella non c\'è ancora');

      final src = await source('Biglietto.pdf', [1]);
      await store.import(src.path, 'vecchio');
      await guarded.protectStored();
      expect(protected, ['${base.path}/documents']);
    });

    test('nei test e fuori da iOS la protezione vera non fa nulla', () async {
      final src = await source('Visto.pdf', [1]);
      expect(await store.import(src.path, 'v'), 'v.pdf');
    });
  });

  group('copia temporanea del selettore', () {
    late Directory picked;
    late DocumentFileStore cleaning;

    setUp(() async {
      // Come i selettori di iOS: copiano il file scelto nella cartella
      // temporanea dell'app.
      picked = Directory('${tmp.path}/cache');
      await picked.create();
      cleaning = DocumentFileStore(
        () async => base,
        tempDir: () async => picked,
      );
    });

    Future<File> pickedFile(String name, int bytes) async {
      final file = File('${picked.path}/file_picker/$name');
      await file.create(recursive: true);
      await file.writeAsBytes(List.filled(bytes, 1));
      return file;
    }

    test('dopo la copia si cancella', () async {
      final src = await pickedFile('Passaporto.pdf', 3);
      final name = await cleaning.import(src.path, 'p');
      expect(src.existsSync(), isFalse);
      expect(storedNames(), [name]);
    });

    test('si cancella anche se il file è rifiutato', () async {
      final src = await pickedFile('Note.txt', 3);
      await expectLater(
        cleaning.import(src.path, 'n'),
        throwsA(isA<UnsupportedDocumentException>()),
      );
      expect(src.existsSync(), isFalse);
    });

    test('chiudendo senza salvare si cancella', () async {
      final src = await pickedFile('Biglietto.pdf', 3);
      await cleaning.discardPickerCopy(src.path);
      expect(src.existsSync(), isFalse);
    });

    test('un file fuori dalla cartella temporanea non si tocca', () async {
      final src = await source('Mio.pdf', [1, 2]);
      await cleaning.import(src.path, 'm');
      expect(src.existsSync(), isTrue);
    });

    test('un nome che solo comincia come la cartella non si tocca', () async {
      final near = File('${picked.path}-altro/Mio.pdf');
      await near.create(recursive: true);
      await near.writeAsBytes([1]);
      await cleaning.import(near.path, 'q');
      expect(near.existsSync(), isTrue);
    });
  });
}
