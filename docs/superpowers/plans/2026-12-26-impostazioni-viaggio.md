# Impostazioni del viaggio — piano di lavoro

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** un viaggio si modifica, si archivia (e ripristina) e si elimina con tutti i suoi dati e file, da "Impostazioni del viaggio" in Altro.

**Architecture:** colonna `archivedAt` su `Trips` (schema 10); `TripRepository` con modifica, archivio, conteggi e cancellazione a cascata che restituisce i file da togliere; `TripRemover` toglie anche i file; pagina `TripSettingsScreen` sotto Altro; `TripFormScreen` riusato in modifica; sezione "Archiviati" in "I miei viaggi".

**Tech Stack:** Flutter, Riverpod 3, Drift, go_router.

**Spec:** `docs/superpowers/specs/2026-12-26-impostazioni-viaggio-design.md`

## Global Constraints
- Material 3, regole in `docs/design/linee-guida.md`; testi negli ARB (`lib/l10n/app_it.arb`, poi `flutter gen-l10n`).
- Nessun pacchetto nuovo.
- Cancellazione morbida (`deletedAt` + `updatedAt` = `nowUtc()`) del viaggio e di tutte le righe figlie, in una transazione.
- Date confrontate come giorni del calendario (`calendarDateUtc`).
- Migrazioni: `dart run drift_dev make-migrations`, poi `dart run build_runner build -d`; cancellare `lib/core/database/app_database.steps.dart` generato.
- Commit in italiano chiusi da `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Prima di dire finito: `dart format .`, `flutter analyze` pulito, `flutter test` verde.

## Review Focus
1. Viaggio con spese: in modifica la valuta non si cambia (anche se lo stato del modulo provasse a cambiarla, `updateTrip` rifiuta). Test in Task 1 e Task 2.
2. Date accorciate con voci/spese/tappe fuori: avviso con i numeri giusti; "Annulla" non salva. Test in Task 2.
3. Un file che non si cancella non blocca l'eliminazione del viaggio. Test in Task 1.
4. Viaggio archiviato: non è più la card in evidenza né in "In arrivo"/"Passati", ma si apre dagli "Archiviati". Test in Task 3.
5. Dopo l'eliminazione, lo schermo del viaggio aperto non resta su "Viaggio non trovato": si torna all'elenco. Test in Task 3.

---

### Task 1: Dati — archivio, modifica, cancellazione a cascata

**Files:**
- Modify: `lib/features/trips/data/trips_table.dart`, `lib/core/database/app_database.dart` (schemaVersion 10, migrazione `from >= 9 && from < 10` → `addColumn(trips, trips.archivedAt)`), `lib/features/trips/data/trip_repository.dart`, `lib/features/trips/data/trip_providers.dart`
- Create: `lib/features/trips/data/trip_remover.dart`
- Generated: `drift_schemas/default/drift_schema_v10.json`, `test/drift/default/generated/schema_v10.dart`
- Test: `test/drift/default/migration_test.dart`, `test/features/trips/trip_repository_test.dart`, `test/features/trips/trip_remover_test.dart`

**Interfaces (produce):**
- `DateTimeColumn get archivedAt => dateTime().nullable()();` su `Trips`.
- `TripRepository.updateTrip(String id, {required String title, required String destination, required DateTime startDate, required DateTime endDate, required String timeZone, required String baseCurrency}) → Future<void>`: `ArgumentError` se fine < inizio; `StateError` se `baseCurrency` cambia e il viaggio ha spese non cancellate.
- `TripRepository.hasExpenses(String tripId) → Future<bool>`
- `TripRepository.setArchived(String id, {required bool archived}) → Future<void>` (`archivedAt` = `nowUtc()` o null; aggiorna `updatedAt`).
- `class OutsideDates { final int stops, items, expenses; int get total; }` e `TripRepository.countOutsideDates(String tripId, DateTime start, DateTime end) → Future<OutsideDates>`: voci e spese con `date` fuori da [start, end]; tappe con arrivo o partenza fuori. Solo righe non cancellate.
- `class TripContents { final int items, expenses, documents, receipts; }` e `TripRepository.contents(String tripId) → Future<TripContents>` (non cancellate; `receipts` = spese con `receiptFileName`).
- `class TripFiles { final List<String> documents, receipts; }` e `TripRepository.deleteTrip(String id) → Future<TripFiles>`: in una transazione marca cancellati viaggio, tappe, voci, categorie e voci della checklist, documenti, spese; restituisce i nomi dei file dei documenti e degli scontrini appena cancellati.
- `TripRemover(TripRepository, DocumentFileStore documents, ReceiptFiles receipts).remove(String tripId) → Future<void>`: `deleteTrip`, poi cancella ogni file ignorando gli errori di ciascuno. `tripRemoverProvider` in `trip_providers.dart` (usa `documentFileStoreProvider` e `receiptFilesProvider`).

- [ ] **Step 1:** test:
  - migrazione "da v9 a v10 i viaggi restano, non archiviati" (`archivedAt` null).
  - repository: `updateTrip` cambia i campi e `updatedAt`; date invertite → `ArgumentError`; valuta diversa con una spesa → `StateError`, senza spese → cambia; `setArchived` true/false; `countOutsideDates` con una voce, una spesa e una tappa fuori e una per tipo dentro → `(1,1,1)`, righe cancellate escluse; `contents` conta; `deleteTrip` marca viaggio e figli (`watchTrip` → null, `deletedAt` non null su ogni figlio), restituisce `documents: ['a.pdf']`, `receipts: ['r.jpg']`, e lascia intatto un secondo viaggio.
  - `TripRemover`: i due file spariscono dalle cartelle (`DocumentFileStore` con cartella temporanea); con una store finta che lancia su `delete` per il primo file, il secondo viene cancellato lo stesso e `remove` non lancia.
- [ ] **Step 2:** `flutter test test/features/trips test/drift` → falliscono (metodi assenti).
- [ ] **Step 3:** implementare (migrazione con i comandi dei Global Constraints).
- [ ] **Step 4:** verdi; suite intera; analyze.
- [ ] **Step 5:** commit `Viaggio: modifica, archivio e cancellazione nei dati (schema 10)`.

### Task 2: Pagina Impostazioni e modifica del viaggio

**Files:**
- Create: `lib/features/trips/ui/trip_settings_screen.dart`
- Modify: `lib/features/trips/ui/trip_form_screen.dart` (`TripFormScreen({super.key, this.tripId})`), `lib/features/trips/ui/trip_more_screen.dart` (voce "Impostazioni del viaggio" attiva, `chevron_right`, apre `/trips/$tripId/more/settings`), `lib/app/router.dart` (`_moreRoutes`: `settings` e sotto `edit`, `parentNavigatorKey: rootNavigatorKey` come `documents`), `lib/l10n/app_it.arb`
- Test: `test/features/trips/trip_form_screen_test.dart`, `test/features/trips/trip_more_screen_test.dart`, `test/features/trips/trip_settings_screen_test.dart`

**Interfaces:**
- Consumes: Task 1 (`updateTrip`, `hasExpenses`, `countOutsideDates`).
- Produces: `TripSettingsScreen({required String tripId})` con le voci (ListBlock, come Altro): "Modifica viaggio" (`edit_outlined`), "Archivia viaggio" / "Ripristina viaggio" (`archive_outlined` / `unarchive_outlined`), "Elimina viaggio" (`delete_outline`, testo e icona in `colorScheme.error`). In questo task le ultime due sono presenti ma il comportamento arriva nel Task 3 (`onTap` vuoto ammesso solo qui).

- [ ] **Step 1:** test:
  - Altro: "Impostazioni del viaggio" è attiva e apre la pagina con le tre voci.
  - modifica: il modulo si apre compilato (titolo, destinazione, date, fuso, valuta); titolo della pagina "Modifica viaggio"; salvare cambia il viaggio e torna indietro.
  - viaggio con una spesa: il campo valuta è disattivato e sotto c'è "Ci sono già delle spese: la valuta del viaggio non si può cambiare".
  - date accorciate con 2 voci e 1 spesa fuori: dialogo "Fuori dalle date" con "2 voci, 1 spesa restano salvate ma fuori dalle date del viaggio." e i pulsanti "Annulla" (non salva) e "Salva" (salva).
  - creazione invariata (i test esistenti restano verdi).
- [ ] **Step 2:** falliscono.
- [ ] **Step 3:** implementare; i numeri del dialogo con ICU plurali nell'ARB (tappe, voci, spese: solo quelli > 0, separati da virgola).
- [ ] **Step 4:** verdi; suite; analyze.
- [ ] **Step 5:** commit `Viaggio: pagina Impostazioni e modifica del viaggio`.

### Task 3: Archivia, elimina, "Archiviati" nell'elenco, documenti

**Files:**
- Modify: `lib/features/trips/ui/trip_settings_screen.dart`, `lib/features/trips/ui/trips_list_screen.dart`, `lib/l10n/app_it.arb`, `docs/design/linee-guida.md`, `CLAUDE.md` (`Trip`: `archivedAt?`)
- Test: `test/features/trips/trip_settings_screen_test.dart`, `test/features/trips/trips_list_screen_test.dart`

**Interfaces:**
- Consumes: Task 1 (`setArchived`, `contents`, `tripRemoverProvider`), Task 2 (`TripSettingsScreen`).

Comportamento:
- "Archivia viaggio": `setArchived(true)`, `context.go('/trips')`, snackbar "Viaggio archiviato" con azione "Annulla" (`setArchived(false)`). "Ripristina viaggio" (se archiviato): `setArchived(false)`, snackbar "Viaggio ripristinato", si resta nella pagina.
- "Elimina viaggio": `AlertDialog` titolo "Eliminare il viaggio?", testo con i contenuti (`contents`: es. "Si cancellano anche 12 voci, 30 spese e 4 documenti, con gli scontrini. Non si può annullare. Se vuoi solo toglierlo dall'elenco, archivialo."; con niente dentro: "Non si può annullare."), pulsanti "Annulla" e "Elimina" (`FilledButton` con `error`/`onError`). Confermato: `context.go('/trips')` **prima** di `TripRemover.remove`, poi snackbar "Viaggio eliminato".
- Elenco: i viaggi con `archivedAt` sono esclusi da card in evidenza, "In arrivo", "Passati"; in fondo un blocco "Archiviati (N)" chiuso (`ExpansionTile` nel ListBlock) che si apre e mostra le righe come "Passati"; toccando si apre il viaggio. Se tutti i viaggi sono archiviati non compare il messaggio "Nessun viaggio".

- [ ] **Step 1:** test:
  - archivia: si torna all'elenco, il viaggio sta solo sotto "Archiviati (1)" (chiuso: il titolo non si vede finché non si tocca); "Annulla" nello snackbar lo rimette fra "In arrivo".
  - un viaggio archiviato in corso non è la card in evidenza; aperto dagli Archiviati, Impostazioni mostra "Ripristina viaggio" e ripristinarlo lo riporta nell'elenco normale.
  - elimina: con 2 voci, 3 spese (una con scontrino) e 1 documento il dialogo dice "2 voci, 3 spese e 1 documento"; "Annulla" non cancella; "Elimina" torna a "I miei viaggi" (non "Viaggio non trovato"), il viaggio non c'è più, snackbar "Viaggio eliminato", e il file del documento non esiste più.
- [ ] **Step 2:** falliscono.
- [ ] **Step 3:** implementare; aggiornare linee guida (sezione Impostazioni del viaggio ed elenco "Archiviati") e CLAUDE.md.
- [ ] **Step 4:** verdi; suite; analyze; prova sul simulatore (Davide).
- [ ] **Step 5:** commit `Viaggio: archivia, elimina e sezione Archiviati`.
