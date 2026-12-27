import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tplanner/core/database/app_database.dart';
import 'package:tplanner/core/widgets/list_block.dart';
import 'package:tplanner/core/widgets/text_validation.dart';
import 'package:tplanner/features/checklist/data/checklist_providers.dart';
import 'package:tplanner/features/documents/data/document_providers.dart';
import 'package:tplanner/features/documents/ui/add_document_sheet.dart';
import 'package:tplanner/features/documents/ui/document_kind_icon.dart';
import 'package:tplanner/features/documents/ui/documents_screen.dart';
import 'package:tplanner/features/documents/ui/pick_trip_document_sheet.dart';
import 'package:tplanner/features/itinerary/data/itinerary_providers.dart';
import 'package:tplanner/features/members/data/files_elsewhere.dart';
import 'package:tplanner/l10n/app_localizations.dart';

/// Indirizzo dei documenti aperti dall'Itinerario: le pagine si aprono
/// sopra la scheda Itinerario, e indietro si torna lì (non ad Altro).
String itineraryDocumentsPath(String tripId) =>
    '/trips/$tripId/itinerary/documents';

/// Indirizzo dei documenti aperti dalla Checklist: le pagine si aprono
/// sopra la scheda Checklist, e indietro si torna lì.
String checklistDocumentsPath(String tripId) =>
    '/trips/$tripId/checklist/documents';

/// Indirizzo dei documenti aperti dalla scheda Oggi: le pagine si aprono
/// sopra Oggi, e indietro si torna lì.
String todayDocumentsPath(String tripId) => '/trips/$tripId/today/documents';

/// Il tocco del pulsante biglietto di una voce con questi [documents]:
/// null se non ce n'è nessuno (niente pulsante); con uno apre subito il
/// visualizzatore; con più apre un foglio per scegliere.
VoidCallback? itemTicketTap(
  BuildContext context,
  String tripId,
  List<Document>? documents,
) => documentsTap(context, itineraryDocumentsPath(tripId), documents);

/// Un tocco è in attesa di sapere quali file ci sono: un secondo tocco non
/// apre un'altra pagina.
bool _checkingFiles = false;

/// Come [itemTicketTap], con le pagine sotto [base] (l'indirizzo dei
/// documenti della scheda da cui si aprono, es. [checklistDocumentsPath]).
///
/// Di un documento con il file sul telefono di un altro si apre il modulo,
/// non il visualizzatore, passando dal foglio che dice chi ha il file.
VoidCallback? documentsTap(
  BuildContext context,
  String base,
  List<Document>? documents,
) {
  if (documents == null || documents.isEmpty) return null;
  return () async {
    if (_checkingFiles) return;
    _checkingFiles = true;
    final FilesElsewhere elsewhere;
    try {
      elsewhere = await readDocumentsElsewhere(
        ProviderScope.containerOf(context, listen: false),
        documents,
      );
    } finally {
      _checkingFiles = false;
    }
    if (!context.mounted) return;
    var chosen = documents.length == 1 && elsewhere.isEmpty
        ? documents.single
        : null;
    if (chosen == null) {
      final l10n = AppLocalizations.of(context);
      chosen = await showDocumentChoiceSheet(
        context,
        title: documents.length == 1
            ? l10n.itemDocuments
            : l10n.itemDocumentsChoose,
        documents: documents,
        elsewhere: {
          for (final MapEntry(:key, :value) in elsewhere.entries)
            key: fileElsewhereLabel(l10n, value),
        },
      );
    }
    if (chosen != null && context.mounted) {
      final page = elsewhere.containsKey(chosen.id) ? '/edit' : '';
      await context.push('$base/${chosen.id}$page');
    }
  };
}

/// A che tipo di voce si collegano i documenti di [ItemDocumentsSection].
enum DocumentLinkTarget {
  /// Voce dell'itinerario (`Document.itemId`).
  itinerary,

  /// Voce della checklist (`Document.checklistItemId`).
  checklist,
}

/// Sezione "Documenti" nel modulo di una voce già salvata: i documenti
/// collegati (tocco → visualizzatore, "Scollega") e "Allega documento".
///
/// La stessa sezione serve all'itinerario e alla checklist ([target]):
/// cambiano il campo del collegamento e la scheda in cui si aprono le
/// pagine dei documenti.
///
/// Collegare e scollegare valgono subito, senza "Salva": il documento è
/// un oggetto a sé, come in Altro → Documenti.
class ItemDocumentsSection extends ConsumerWidget {
  const ItemDocumentsSection({
    super.key,
    required this.tripId,
    required this.itemId,
    this.target = DocumentLinkTarget.itinerary,
    this.documentsPath,
  });

  final String tripId;

  /// La voce (dell'itinerario o della checklist, secondo [target]).
  final String itemId;
  final DocumentLinkTarget target;

  /// Indirizzo dei documenti della scheda da cui si è aperto il modulo
  /// (es. [todayDocumentsPath]); null = quello di [target].
  final String? documentsPath;

  bool get _isChecklist => target == DocumentLinkTarget.checklist;

  String get _base =>
      documentsPath ??
      (_isChecklist
          ? checklistDocumentsPath(tripId)
          : itineraryDocumentsPath(tripId));

  /// La voce a cui è collegato [doc] (dello stesso tipo di [target]).
  String? _linkedTo(Document doc) =>
      _isChecklist ? doc.checklistItemId : doc.itemId;

  Future<void> _link(
    BuildContext context,
    WidgetRef ref,
    String? to,
    Document doc,
  ) async {
    final repo = ref.read(documentRepositoryProvider);
    try {
      if (_isChecklist) {
        await repo.linkToChecklistItem(doc.id, to);
      } else {
        await repo.linkToItem(doc.id, to);
      }
    } catch (e) {
      if (context.mounted) showSaveError(context, e);
    }
  }

  Future<void> _attach(BuildContext context, WidgetRef ref) async {
    final picked = await showAddDocumentSheet(
      context,
      onFromTrip: () => _pickFromTrip(context, ref),
    );
    if (picked == null || !context.mounted) return;
    // Il percorso passa come `extra`, mai nell'indirizzo; la voce sì,
    // così il modulo la propone già scelta.
    final query = _isChecklist ? 'checklistItem' : 'item';
    await context.push('$_base/new?$query=$itemId', extra: picked);
  }

  /// "Già nel viaggio": i documenti del viaggio non ancora collegati a
  /// questa voce (anche quelli collegati a un'altra: si spostano qui).
  Future<void> _pickFromTrip(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final all = ref.read(documentsProvider(tripId)).value ?? [];
    final view = ref.read(itineraryViewProvider(tripId)).value;
    // Le voci cancellate non ci sono: il documento vale come non collegato.
    final items = ref.read(checklistItemsProvider(tripId)).value ?? [];
    final titles = {for (final i in items) i.id: i.title};
    // Dove sono già collegati: lo spostamento qui si vede nel foglio. Come
    // in Altro, la voce dell'itinerario vince su quella della checklist.
    final places = <String, String>{};
    if (view != null) {
      for (final entry in sortDocuments(all, view)) {
        final label = documentPlaceLabel(
          context,
          entry,
          checklistTitle: titles[entry.document.checklistItemId],
        );
        if (label != null) places[entry.document.id] = label;
      }
    }
    if (_isChecklist) {
      // Qui conta soprattutto l'altra voce della checklist (il documento
      // si sposta da lì): la sua etichetta prende il posto di quella
      // dell'itinerario.
      for (final d in all) {
        final title = titles[d.checklistItemId];
        if (title != null) places[d.id] = l10n.documentChecklistPlace(title);
      }
    }
    final chosen = await showDocumentChoiceSheet(
      context,
      title: l10n.itemDocumentsPickFromTrip,
      documents: [
        for (final d in all)
          if (_linkedTo(d) != itemId) d,
      ],
      emptyText: l10n.itemDocumentsNoneInTrip,
      places: places,
    );
    if (chosen != null && context.mounted) {
      await _link(context, ref, itemId, chosen);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    // Tenuto in ascolto anche se qui non si mostra: così "Già nel
    // viaggio" trova l'elenco già caricato.
    ref.watch(documentsProvider(tripId));
    ref.watch(itineraryViewProvider(tripId));
    ref.watch(checklistItemsProvider(tripId));
    final linked =
        ref
            .watch(
              _isChecklist
                  ? checklistItemDocumentsProvider(itemId)
                  : itemDocumentsProvider(itemId),
            )
            .value ??
        [];
    final elsewhere = ref.watch(documentsElsewhereProvider(tripId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.itemDocuments,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        // Le righe compaiono quando si sa quali file mancano.
        if (linked.isNotEmpty && (elsewhere.hasValue || elsewhere.hasError))
          ListBlock(
            children: [
              for (final doc in linked)
                ListTile(
                  contentPadding: const EdgeInsetsDirectional.only(
                    start: 16,
                    end: 4,
                  ),
                  leading: DocumentIconSquare(kind: doc.kind),
                  title: Text(doc.title),
                  subtitle: elsewhere.value?.containsKey(doc.id) ?? false
                      ? Text(fileElsewhereLabel(l10n, elsewhere.value![doc.id]))
                      : null,
                  onTap: () => context.push(
                    elsewhere.value?.containsKey(doc.id) ?? false
                        ? '$_base/${doc.id}/edit'
                        : '$_base/${doc.id}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.link_off),
                    tooltip: l10n.itemDocumentsUnlink,
                    onPressed: () => _link(context, ref, null, doc),
                  ),
                ),
            ],
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => _attach(context, ref),
            icon: const Icon(Icons.attach_file),
            label: Text(l10n.itemDocumentsAttach),
          ),
        ),
      ],
    );
  }
}
