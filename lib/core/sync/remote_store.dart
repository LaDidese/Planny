/// Il cloud visto dal sincronizzatore, senza dipendere da Firestore.
///
/// È come un'interfaccia HAL in C: sopra si usa [RemoteStore], sotto c'è
/// Firestore nell'app e una versione in memoria nei test.
library;

/// Quante righe al massimo in una sola [RemoteStore.write] (limite dei batch
/// di Firestore).
const kMaxRowsPerWrite = 500;

/// Le raccolte sincronizzate. Il nome è quello della raccolta su Firestore.
enum SyncCollection {
  trips,
  members,
  stops,
  itineraryItems,
  checklistCategories,
  checklistItems,
  expenses,
  documents;

  /// Percorso della raccolta per il viaggio [tripId]. Il documento di una
  /// riga è `'${path(tripId)}/$id'`; per il viaggio stesso `trips/{tripId}`.
  String path(String tripId) => this == trips ? name : 'trips/$tripId/$name';
}

/// Una riga del cloud.
class RemoteRow {
  const RemoteRow({
    required this.collection,
    required this.tripId,
    required this.id,
    required this.data,
  });

  final SyncCollection collection;

  /// Viaggio della riga (per un viaggio è uguale a [id]).
  final String tripId;
  final String id;

  /// I campi, con i nomi delle colonne Drift. Le date sono [DateTime] UTC:
  /// la conversione in `Timestamp` spetta allo store di Firestore.
  final Map<String, Object?> data;
}

/// Un codice di invito (`invites/{code}`).
class InviteInfo {
  const InviteInfo({
    required this.tripId,
    required this.createdBy,
    required this.expiresAt,
  });

  final String tripId;
  final String createdBy;
  final DateTime expiresAt;
}

/// Il codice di invito attivo di un viaggio
/// (`trips/{tripId}/private/invite`, solo per l'organizzatore).
class ActiveInvite {
  const ActiveInvite({required this.code, required this.expiresAt});

  final String code;
  final DateTime expiresAt;
}

/// Il cloud ha negato il permesso: riprovare identico non serve.
class RemoteRejected implements Exception {
  const RemoteRejected([this.message = '']);

  final String message;

  @override
  String toString() => 'RemoteRejected: $message';
}

/// La rete non c'è: si riprova più tardi.
class RemoteUnavailable implements Exception {
  const RemoteUnavailable([this.message = '']);

  final String message;

  @override
  String toString() => 'RemoteUnavailable: $message';
}

/// Le operazioni sul cloud. Tutte lanciano [RemoteRejected] o
/// [RemoteUnavailable] se falliscono.
abstract class RemoteStore {
  /// Scrive le righe tutte insieme o nessuna, al massimo [kMaxRowsPerWrite]
  /// (di più: [ArgumentError]). Ritorna solo quando il cloud ha confermato;
  /// senza rete lancia [RemoteUnavailable] e non lascia la scrittura in coda
  /// come se fosse riuscita.
  ///
  /// - Ogni documento delle raccolte diverse da [SyncCollection.members]
  ///   viene sostituito per intero (nessun merge): i campi che non sono in
  ///   [RemoteRow.data] spariscono. Serve alla "lapide" di un documento
  ///   tornato personale.
  /// - I membri invece si uniscono ai campi che ci sono (merge): così resta
  ///   `inviteCode`, scritto quando si entra con un codice e che le regole
  ///   non lasciano cambiare né togliere.
  Future<void> write(List<RemoteRow> rows);

  /// Le righe del viaggio, di tutte le raccolte, a ogni cambiamento.
  ///
  /// Ogni elenco è completo (mai a metà mentre alcune raccolte devono
  /// ancora arrivare) e confermato dal server. Viaggio eliminato: arriva la
  /// sua riga con `deletedAt` (anche se le altre righe sono negate), poi lo
  /// stream finisce. Errori ([RemoteRejected], [RemoteUnavailable]) sempre
  /// asincroni, mai dentro `listen`; dopo un errore lo stream finisce.
  Stream<List<RemoteRow>> watchTrip(String tripId);

  /// Gli ID dei viaggi in cui l'utente [uid] è membro, confermati dal
  /// server (mai un elenco solo della copia locale). Errori come
  /// [watchTrip].
  Stream<List<String>> watchMyTripIds(String uid);

  /// Crea `invites/{code}` e, nella stessa scrittura, il codice attivo del
  /// viaggio (`trips/{tripId}/private/invite`, vedi [readActiveInvite]).
  /// Solo l'organizzatore.
  Future<void> createInvite({
    required String code,
    required String tripId,
    required String createdBy,
    required DateTime expiresAt,
  });

  Future<void> deleteInvite(String code);

  /// L'invito [code], anche se scaduto; null se non esiste.
  Future<InviteInfo?> readInvite(String code);

  /// Cancella insieme gli inviti [codes] (devono esistere: le regole
  /// negano la cancellazione di un invito che non c'è) e il codice attivo
  /// del viaggio. Solo l'organizzatore. Così, se poi il nuovo codice non si
  /// crea, nessun telefono legge come attivo un codice cancellato.
  Future<void> retireInvites({
    required String tripId,
    required List<String> codes,
  });

  /// Il codice attivo del viaggio, come l'ha scritto [createInvite] (anche
  /// da un altro telefono dello stesso account); null se non c'è. Solo
  /// l'organizzatore lo legge: agli altri [RemoteRejected].
  Future<ActiveInvite?> readActiveInvite(String tripId);

  /// Toglie un membro dal viaggio (uscire o essere tolti).
  Future<void> deleteMember(String tripId, String uid);
}
