import 'package:uuid/uuid.dart';

import '../../features/checklist/data/checklist_tables.dart';

const _uuid = Uuid();

/// Genera un nuovo ID univoco (UUID v4), es. "3f2b8c1e-...".
///
/// Gli ID nascono sul telefono, quindi due dispositivi offline non possono
/// mai creare lo stesso ID: serve per la sincronizzazione futura.
String newId() => _uuid.v4();

/// Spazio dei nomi degli ID delle categorie fisse della checklist.
const kChecklistCategoryNamespace = 'b0c1d6e2-5a4f-4c3e-9b7d-2f8e6a1c4d90';

/// ID della categoria fissa [kind] del viaggio [tripId] (UUID v5).
///
/// È calcolato, non casuale: due telefoni che creano da soli le categorie
/// dello stesso viaggio producono la stessa riga invece di due.
String fixedCategoryId(String tripId, ChecklistCategoryKind kind) =>
    _uuid.v5(kChecklistCategoryNamespace, '$tripId/${kind.name}');
