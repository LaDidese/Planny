import '../../../core/database/app_database.dart';
import '../../../l10n/app_localizations.dart';
import '../../documents/data/document_file_store.dart';

/// Righe il cui file è sul telefono di un altro membro: id della riga →
/// nome di chi l'ha aggiunta (null se non si sa).
typedef FilesElsewhere = Map<String, String?>;

/// Chi scrivere in `addedBy` di una riga nuova: l'account del viaggio se è
/// condiviso (vale anche dopo l'uscita dall'account: solo lui può inviarla),
/// altrimenti nessuno. Su una riga che c'è già `addedBy` non si cambia mai:
/// il cloud rifiuterebbe la modifica.
String? addedByFor(Trip? trip) =>
    trip?.sharedAt == null ? null : trip!.accountUid;

/// La scritta al posto del file che non c'è.
String fileElsewhereLabel(AppLocalizations l10n, String? name) =>
    name == null ? l10n.fileElsewhereUnknown : l10n.fileElsewhere(name);

/// Quali [rows] hanno il file altrove: il viaggio è condiviso, la riga non
/// l'ha aggiunta chi usa questo telefono e il file non c'è in [files].
Future<FilesElsewhere> findFilesElsewhere({
  required Trip? trip,
  required List<Member> members,
  required DocumentFileStore files,
  required Iterable<({String id, String? fileName, String? addedBy})> rows,
}) async {
  if (trip == null || trip.sharedAt == null) return const {};
  final names = {for (final m in members) m.id: m.displayName.trim()};
  final elsewhere = <String, String?>{};
  for (final row in rows) {
    final fileName = row.fileName;
    if (fileName == null) continue;
    if (row.addedBy != null && row.addedBy == trip.accountUid) continue;
    if (await (await files.fileFor(fileName)).exists()) continue;
    final name = names[row.addedBy];
    elsewhere[row.id] = name == null || name.isEmpty ? null : name;
  }
  return elsewhere;
}
