import '../../documents/data/document_file_store.dart';
import '../../expenses/data/receipt_files.dart';
import 'trip_repository.dart';

/// Elimina un viaggio: prima nel database, poi toglie i suoi file
/// (documenti e scontrini) dal telefono.
///
/// Un file che non si cancella non ferma il resto: il viaggio è già
/// cancellato e quel file non è più collegato a niente.
class TripRemover {
  TripRemover(this._trips, this._documents, this._receipts);

  final TripRepository _trips;
  final DocumentFileStore _documents;
  final ReceiptFiles _receipts;

  Future<void> remove(String tripId) async {
    final files = await _trips.deleteTrip(tripId);
    for (final name in files.documents) {
      await _quietly(() => _documents.delete(name));
    }
    for (final name in files.receipts) {
      await _quietly(() => _receipts.delete(name));
    }
  }

  static Future<void> _quietly(Future<void> Function() delete) async {
    try {
      await delete();
    } catch (_) {
      // Ignorato: vedi il commento della classe.
    }
  }
}
