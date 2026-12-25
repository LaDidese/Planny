import 'dart:io';

import '../../../core/utils/ids.dart';
import '../../documents/data/document_file_store.dart';

/// I file degli scontrini, nella cartella `receipts/` dell'app.
///
/// Riusa la copia sicura dei documenti (stessi formati, stesso limite di
/// 50 MB, stesse eccezioni). Gli scontrini non sono documenti: non hanno
/// una riga nella tabella `documents` e non compaiono nella scheda
/// Documenti.
class ReceiptFiles {
  ReceiptFiles(this._store);

  final DocumentFileStore _store;

  /// Copia [sourcePath] con un nome sempre nuovo (`<id>.<ext>`) e lo
  /// restituisce. Il nome nuovo serve a sostituire uno scontrino senza
  /// toccare quello vecchio finché la spesa non si salva.
  Future<String> import(String sourcePath) =>
      _store.import(sourcePath, newId());

  /// Il file di uno scontrino (può non esistere più sul disco).
  Future<File> fileFor(String fileName) => _store.fileFor(fileName);

  /// Cancella il file; se manca già non fa nulla.
  Future<void> delete(String fileName) => _store.delete(fileName);
}
