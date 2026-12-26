import 'dart:io';

import '../../../core/files/file_protection.dart';
import 'documents_table.dart';

/// Estensioni accettate, in minuscolo.
const documentExtensions = {'pdf', 'png', 'jpg', 'jpeg', 'heic', 'webp'};

/// Dimensione massima di un documento: 50 MB.
const maxDocumentBytes = 52428800;

/// Errore: il file non è un PDF né un'immagine accettata.
class UnsupportedDocumentException implements Exception {
  UnsupportedDocumentException(this.path);

  final String path;

  @override
  String toString() => 'Formato non accettato: $path';
}

/// Errore: il file supera [maxDocumentBytes].
class DocumentTooLargeException implements Exception {
  DocumentTooLargeException(this.bytes);

  /// Dimensione del file scelto.
  final int bytes;

  @override
  String toString() => 'File troppo grande: $bytes byte';
}

/// Estensione del file in minuscolo, senza punto ('' se non c'è).
String _extensionOf(String path) {
  final name = path.split(Platform.pathSeparator).last.split('/').last;
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
}

/// Tipo del documento ricavato dall'estensione, o null se non è accettata.
DocumentKind? documentKindForPath(String path) {
  final ext = _extensionOf(path);
  if (!documentExtensions.contains(ext)) return null;
  return ext == 'pdf' ? DocumentKind.pdf : DocumentKind.image;
}

/// I file dei documenti sul disco, nella cartella `documents/` dell'app
/// (o in un'altra sottocartella [folder]: gli scontrini usano `receipts/`).
///
/// [baseDir] restituisce la cartella che contiene `documents/`: nell'app è
/// la cartella Documenti (`getApplicationDocumentsDirectory`), nei test una
/// cartella temporanea. Nel database va solo il nome restituito da
/// [import], mai il percorso assoluto.
class DocumentFileStore {
  DocumentFileStore(
    this._baseDir, {
    this.folder = 'documents',
    this._protect = protectFile,
  });

  final Future<Directory> Function() _baseDir;

  /// Protegge la cartella e i file (passaporti, biglietti, scontrini):
  /// leggibili solo a telefono sbloccato. Nei test si passa un finto.
  final Future<void> Function(String path) _protect;

  /// Nome della sottocartella dei file, dentro [_baseDir].
  final String folder;

  Future<Directory> _documentsDir() async =>
      Directory('${(await _baseDir()).path}/$folder');

  /// Copia [sourcePath] in `<folder>/<id>.<ext>` (estensione in minuscolo)
  /// e restituisce il nome del file.
  ///
  /// Lancia [UnsupportedDocumentException] o [DocumentTooLargeException]
  /// prima di scrivere; se la sorgente non esiste lancia l'errore del
  /// sistema ([FileSystemException]). La copia passa da un file temporaneo
  /// rinominato alla fine: se qualcosa va storto il file parziale si
  /// cancella e un file già presente con lo stesso nome resta intatto.
  Future<String> import(String sourcePath, String id) async {
    if (documentKindForPath(sourcePath) == null) {
      throw UnsupportedDocumentException(sourcePath);
    }
    final source = File(sourcePath);
    final bytes = await source.length();
    if (bytes > maxDocumentBytes) throw DocumentTooLargeException(bytes);

    final dir = await _documentsDir();
    await dir.create(recursive: true);
    // Prima della copia: il file nuovo eredita la protezione della cartella.
    await _protect(dir.path);
    final fileName = '$id.${_extensionOf(sourcePath)}';
    final partial = File('${dir.path}/.$fileName.part');
    try {
      await source.copy(partial.path);
      final file = await partial.rename('${dir.path}/$fileName');
      await _protect(file.path);
    } catch (_) {
      if (await partial.exists()) await partial.delete();
      rethrow;
    }
    return fileName;
  }

  /// Protegge la cartella e i file già salvati (per quelli di prima di
  /// questa protezione). Se la cartella non c'è ancora non fa nulla.
  Future<void> protectStored() async {
    final dir = await _documentsDir();
    if (await dir.exists()) await _protect(dir.path);
  }

  /// Il file di un documento (può non esistere più sul disco).
  Future<File> fileFor(String fileName) async =>
      File('${(await _documentsDir()).path}/$fileName');

  /// Cancella il file; se manca già non fa nulla.
  Future<void> delete(String fileName) async {
    final file = await fileFor(fileName);
    if (await file.exists()) await file.delete();
  }
}
