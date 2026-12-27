# Condivisione: membri, inviti e sincronizzazione — piano di lavoro

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** un viaggio si condivide con un codice; i membri vedono e modificano le stesse righe, anche offline; solo i membri leggono e scrivono il viaggio nel cloud.

**Architecture:** l'interfaccia resta su Drift. Un `SyncEngine` confronta `updatedAt` e `pushedAt` per inviare le righe cambiate a un `RemoteStore` (Firestore nell'app, uno in memoria nei test) e scrive in Drift quelle arrivate, con "vince la riga più recente". Trigger SQLite garantiscono che ogni modifica locale aggiorni `updatedAt`. Le regole di Firestore (`firestore.rules`) si provano dall'emulatore con test Dart che usano l'API REST.

**Tech Stack:** Flutter, Drift (schema 12), Riverpod, go_router, firebase_auth, **cloud_firestore** (nuovo, approvato), `uuid` (v5, già presente). Strumenti sul Mac, approvati: `openjdk@25`, `firebase-cli` (Homebrew).

**Spec:** `docs/superpowers/specs/2026-12-26-condivisione-design.md`

## Global Constraints
- L'interfaccia legge **solo** da Drift; nessuna schermata aspetta la rete.
- Conflitti: vince la riga con `updatedAt` più recente; a parità resta quella sul telefono.
- Un documento con `shared = false` non arriva **mai** al `RemoteStore`.
- Tabelle sincronizzate: `trips` (senza `archivedAt`, `sharedAt`, `accountUid`, `remoteRemovedAt`, `pushedAt`), `members`, `stops`, `itinerary_items`, `checklist_categories`, `checklist_items`, `expenses`, `documents` con `shared = true`. Mai: `fx_rates`, `app_settings`, file.
- Firestore: `trips/{tripId}`, `trips/{tripId}/members/{uid}`, `trips/{tripId}/{stops|itineraryItems|checklistCategories|checklistItems|expenses|documents}/{rowId}`, `invites/{code}` = `{tripId, createdBy, expiresAt}`. Nomi dei campi = nomi Dart delle colonne Drift; date come `Timestamp`; importi interi.
- Codice di invito: 8 caratteri dall'alfabeto `ABCDEFGHJKMNPQRSTUVWXYZ23456789`, validità 7 giorni, uno attivo per viaggio, riusabile fino a scadenza o rigenerazione.
- Batch di scrittura: al massimo 500 operazioni.
- Regole: `updatedAt <= request.time + duration.value(1, 'd')`.
- Categorie fisse: `id = Uuid().v5(kChecklistCategoryNamespace, '$tripId/${kind.name}')` con `kChecklistCategoryNamespace = 'b0c1d6e2-5a4f-4c3e-9b7d-2f8e6a1c4d90'`.
- Membri: `members.id == members.uid` (uid Firebase).
- Testi in italiano nei file ARB; Material Design 3 e regola dei dettagli; colori dai ruoli del `ColorScheme`.
- Commit in italiano chiusi da `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` e `Claude-Session: https://claude.ai/code/session_01GYTzD7a8yUP76pdjPD2d9N`; `dart format .`, `flutter analyze` pulito, `flutter test` verde.
- Mai stampare né mettere in git `GoogleService-Info.plist` o le sue chiavi.

## Review Focus
1. Un documento personale che diventa comune e poi di nuovo personale mentre si è offline, o che esisteva prima della condivisione: non deve mai arrivare al cloud con `shared = true` e il file non va mai. Test in Task 4.
2. Prima condivisione di un viaggio con più di 500 righe, e app chiusa a metà invio: tutte le righe arrivano, nessuna due volte con dati diversi, `pushedAt` solo dopo la conferma. Test in Task 4.
3. Viaggio lasciato, tolto o eliminato da un altro mentre questo telefono ha modifiche non inviate: nessuna riga viene rimandata al cloud, il viaggio sparisce dal telefono. Test in Task 4 e 8.
4. Una scrittura respinta dalle regole (orologio avanti, membro tolto): l'invio non riprova all'infinito, l'errore si vede, le altre righe proseguono. Test in Task 4.
5. Due telefoni che creano da soli le categorie fisse dello stesso viaggio: una sola coppia di categorie dopo la sincronizzazione. Test in Task 1 e 4.

---

### Task 1: Schema 12 (membri, colonne di sincronizzazione, categorie deterministiche)

**Files:**
- Create: `lib/features/members/data/members_table.dart`
- Modify: `lib/core/database/sync_columns.dart` (nuovo mixin `PushedColumn`), `lib/core/database/app_database.dart`, `lib/features/trips/data/trips_table.dart`, `lib/features/documents/data/documents_table.dart`, `lib/features/expenses/data/expenses_table.dart`, le tabelle di tappe, itinerario e checklist, `lib/features/checklist/data/checklist_repository.dart`, `lib/core/utils/ids.dart`
- Generated: `app_database.g.dart`, `drift_schemas/default/drift_schema_v12.json`, `test/drift/default/generated/schema_v12.dart` (`dart run drift_dev make-migrations`)
- Test: `test/drift/default/migration_test.dart`, `test/core/database/updated_at_trigger_test.dart`, `test/features/checklist/fixed_category_ids_test.dart`

**Interfaces (produce):**
- `enum MemberRole { organizer, participant }`; tabella `Members` con `SyncColumns`, `PushedColumn`, `tripId`, `uid`, `displayName`, `role` (`intEnum` o `textEnum` come le altre), chiave `{id}`.
- `mixin PushedColumn on Table { DateTimeColumn get pushedAt => dateTime().nullable()(); }` su `Trips`, `Members`, `Stops`, `ItineraryItems`, `ChecklistCategories`, `ChecklistItems`, `Expenses`, `Documents`.
- `Trips`: `sharedAt`, `accountUid` (text), `remoteRemovedAt`, tutti nullable. `Documents`: `shared` (bool, default false), `addedBy` (text nullable). `Expenses`: `addedBy` (text nullable).
- `String fixedCategoryId(String tripId, ChecklistCategoryKind kind)` in `ids.dart`.
- Trigger SQLite, uno per tabella sincronizzata, creati in `onCreate` e nella migrazione: `AFTER UPDATE ... WHEN NEW.updated_at = OLD.updated_at AND NEW.pushed_at IS OLD.pushed_at` → `updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now')`.

- [ ] **Step 1:** test `fixed_category_ids_test.dart`: `fixedCategoryId('t1', preparation)` è stabile fra due chiamate, diverso per `during` e per un altro viaggio; `ensureFixedCategories` su due database diversi produce gli stessi due id.
- [ ] **Step 2:** test `updated_at_trigger_test.dart`: una `update` che non tocca `updatedAt` lo porta a un'ora ≥ quella prima del comando; una `update` che imposta solo `pushedAt` non cambia `updatedAt`; una che imposta `updatedAt` esplicito lo lascia com'è. Su `stops` e `documents`.
- [ ] **Step 3:** esegui `flutter test test/core/database test/features/checklist/fixed_category_ids_test.dart` → FAIL (simboli mancanti).
- [ ] **Step 4:** implementa tabelle, colonne, `fixedCategoryId`, `ensureFixedCategories` con l'id deterministico, migrazione 11→12: aggiunge colonne e tabella, crea i trigger, rinomina gli id delle categorie esistenti in `fixedCategoryId(tripId, kind)` aggiornando `checklist_items.category_id` nella stessa transazione. `schemaVersion = 12` e riga 12 nella storia delle versioni.
- [ ] **Step 5:** `dart run build_runner build --delete-conflicting-outputs`, poi `dart run drift_dev make-migrations`; aggiungi al `migration_test.dart` un caso con dati da v11: due categorie con id casuali e una voce collegata → dopo la migrazione id deterministici e voce ancora collegata.
- [ ] **Step 6:** `flutter test` → tutto verde.
- [ ] **Step 7:** commit "Schema 12: membri, colonne di sincronizzazione, categorie con id fisso".

### Task 2: Strumenti e regole di Firestore

**Files:**
- Create: `firebase.json` (solo emulatore Firestore, porta 8080, e `firestore.rules`), `firestore.rules`, `test/firestore_rules/rules_client.dart`, `test/firestore_rules/firestore_rules_test.dart`, `tool/test_rules.sh`
- Modify: `.gitignore` (log dell'emulatore), `CLAUDE.md` (come lanciare i test delle regole)

**Interfaces (produce):**
- `class RulesClient` (solo test): REST verso `http://$FIRESTORE_EMULATOR_HOST/v1/projects/demo-planny/databases/(default)/documents`, con `Authorization: Bearer <JWT non firmato {"alg":"none"}>` per `uid`; metodi `Future<int> get(path)`, `Future<int> set(path, Map fields)`, `Future<int> update(path, Map fields)`, `Future<int> delete(path)` che restituiscono lo status HTTP; `Future<void> seed(path, fields)` scrive scavalcando le regole (`Authorization: Bearer owner`); `Future<void> reset()` svuota il database dell'emulatore.
- `tool/test_rules.sh`: `firebase emulators:exec --only firestore --project demo-planny "flutter test test/firestore_rules"`.
- I test di `test/firestore_rules/` si **saltano** (`skip`) se `FIRESTORE_EMULATOR_HOST` non è impostato, così `flutter test` normale resta verde.

- [ ] **Step 1:** `brew install openjdk@25 firebase-cli`; verifica `java -version` (25) e `firebase --version`. Se `java` non si trova, esporta `JAVA_HOME` di openjdk@25 in `tool/test_rules.sh`.
- [ ] **Step 2:** scrivi `firestore_rules_test.dart`, un caso permesso e uno negato per ciascuna regola della spec: non membro legge viaggio/sottoraccolta (403); membro legge e scrive una tappa (200); organizzatore crea viaggio e il proprio `members/{uid}` come `organizer` (200); un altro crea sé come `organizer` (403); partecipante entra con codice valido (200), scaduto (403), di un altro viaggio (403), senza codice (403); partecipante cambia `role` (403); partecipante imposta `deletedAt` sul viaggio (403), organizzatore sì (200); uscire (cancellare sé, 200) e togliere un altro da partecipante (403) / da organizzatore (200); cambiare `tripId`, `createdAt` o `addedBy` di una riga (403); `addedBy` diverso da sé alla creazione (403); `updatedAt` due giorni avanti (403); viaggio eliminato: il documento del viaggio si legge (200), una sua tappa no (403); `invites`: crea solo l'organizzatore, `get` di un codice da chiunque abbia un account (200), elencare (`list`) negato; un documento scritto con `shared` diverso da `true` (403), con `deletedAt` impostato e `shared` qualsiasi (200: è il modo per toglierlo agli altri).
- [ ] **Step 3:** con `firestore.rules` che nega tutto, `tool/test_rules.sh` → i casi "permesso" falliscono.
- [ ] **Step 4:** scrivi `firestore.rules` (funzioni `isSignedIn`, `isMember(tripId)`, `isOrganizer(tripId)`, `tripAlive(tripId)`, `unchanged(keys)` con `diff().affectedKeys()`, `sane(updatedAt)`).
- [ ] **Step 5:** `tool/test_rules.sh` → tutto verde; `flutter test` (senza emulatore) → verde con i test delle regole saltati.
- [ ] **Step 6:** commit "Regole di Firestore con i test sull'emulatore".

### Task 3: RemoteStore e codifica delle righe

**Files:**
- Create: `lib/core/sync/remote_store.dart`, `lib/core/sync/fake_remote_store.dart` (in `lib/` perché la usano più test; nessun import da Firestore), `lib/core/sync/row_codec.dart`
- Test: `test/core/sync/row_codec_test.dart`, `test/core/sync/fake_remote_store_test.dart`

**Interfaces (produce):**
- `enum SyncCollection { trips, members, stops, itineraryItems, checklistCategories, checklistItems, expenses, documents }` con `String get path(String tripId)`.
- `class RemoteRow { final SyncCollection collection; final String tripId; final String id; final Map<String, Object?> data; }` (date come `DateTime` UTC in `data`: la conversione in `Timestamp` è di `FirestoreRemoteStore`).
- `abstract class RemoteStore { Future<void> write(List<RemoteRow> rows); Stream<List<RemoteRow>> watchTrip(String tripId); Stream<List<String>> watchMyTripIds(String uid); Future<void> createInvite({required String code, required String tripId, required String createdBy, required DateTime expiresAt}); Future<void> deleteInvite(String code); Future<InviteInfo?> readInvite(String code); Future<void> deleteMember(String tripId, String uid); }` — `write` è atomico per chiamata (al massimo 500 righe) e lancia `RemoteRejected` (permesso negato) o `RemoteUnavailable` (rete).
- `class RowCodec` con, per ogni tabella sincronizzata, `RemoteRow toRemote(<RigaDrift>)` e `Insertable<…> fromRemote(RemoteRow)`; esclude i campi locali (`pushedAt`, `archivedAt`, `sharedAt`, `accountUid`, `remoteRemovedAt`); `fromRemote` imposta `pushedAt = updatedAt`.
- `class FakeRemoteStore implements RemoteStore` in memoria, con `bool online`, `Set<String> rejectIds` (per simulare un rifiuto) e `List<List<RemoteRow>> writes` (storia delle chiamate).

- [ ] **Step 1:** test di andata e ritorno per ogni tabella: `fromRemote(toRemote(r))` ha gli stessi valori sincronizzati di `r`, i campi locali non ci sono in `data`, `pushedAt == updatedAt`.
- [ ] **Step 2:** test del finto: `write` con `online = false` lancia `RemoteUnavailable` senza scrivere niente; con un id in `rejectIds` lancia `RemoteRejected` senza scrivere niente; `watchTrip` emette le righe scritte.
- [ ] **Step 3:** FAIL → implementa → PASS.
- [ ] **Step 4:** commit "RemoteStore, codifica delle righe e cloud finto".

### Task 4: SyncEngine (invio e ricezione)

**Files:**
- Create: `lib/core/sync/sync_engine.dart`
- Test: `test/core/sync/sync_engine_test.dart` (due `AppDatabase` in memoria + un `FakeRemoteStore`)

**Interfaces:**
- Consumes: Task 1 (colonne), Task 3.
- Produces: `class SyncEngine { SyncEngine(AppDatabase db, RemoteStore remote, {required String accountUid}); Future<PushResult> pushPending(); Future<void> applyRemote(List<RemoteRow> rows); void start(); Future<void> stop(); Stream<SyncStatus> get status; }`; `enum SyncState { idle, pending, offline, paused, error }`; `class SyncStatus { SyncState state; int pendingRows; String? errorMessage; }`; `class PushResult { int sent; int rejected; bool offline; }`.
- Viaggi attivi: `sharedAt != null && accountUid == accountUid && remoteRemovedAt == null`. Del viaggio con `deletedAt` si invia **solo** la riga del viaggio (eliminazione dell'organizzatore), nessuna riga figlia.
- Righe da inviare: `pushedAt IS NULL OR pushedAt < updatedAt`, documenti solo con `shared = true`; un documento con `shared = false` e `pushedAt != null` (era comune) si invia come riga con `deletedAt = updatedAt`.
- Invio a gruppi di 500; `pushedAt = updatedAt` della riga inviata solo dopo che `write` è riuscito; `RemoteRejected` di un gruppo → si riprova riga per riga, le righe respinte si segnano (non si riprovano finché non cambiano di nuovo) e `status` va in `error`.
- `applyRemote`: scrive la riga se manca o se `remote.updatedAt > local.updatedAt`; un `members` con il proprio uid assente / un `trips` con `deletedAt` → `remoteRemovedAt = now` e rimozione locale con `TripRemover`.
- `start()`: ascolta `watchTrip` dei viaggi attivi e le tabelle di Drift (con un ritardo di raggruppamento) e chiama `pushPending`.

- [ ] **Step 1:** test, uno per comportamento: modifica sul telefono A arriva a B; modifiche incrociate su righe diverse arrivano tutte; stessa riga cambiata su A e B → vince la più recente su tutti e due; parità → resta quella locale; cancellazione morbida arriva; 1200 righe → 3 chiamate `write`, tutte arrivate; `online = false` → `PushResult.offline`, `pushedAt` invariato, poi `online = true` → inviate; una riga in `rejectIds` → le altre arrivano, quella no, nessun riprovo al giro dopo, `status.state == error`; documento personale non arriva mai (anche dopo `shared` true→false offline); viaggio con `remoteRemovedAt` → nessuna riga inviata; organizzatore elimina → solo la riga del viaggio; categorie fisse create su A e B → una sola coppia; una riga arrivata non si rimanda indietro (nessuna `write` al giro dopo).
- [ ] **Step 2:** FAIL → implementa → PASS.
- [ ] **Step 3:** commit "SyncEngine: invio e ricezione con vince la riga più recente".

### Task 5: FirestoreRemoteStore e avvio del sincronizzatore

**Files:**
- Modify: `pubspec.yaml` (`cloud_firestore`), `lib/main.dart`, `lib/app/app.dart`
- Create: `lib/core/sync/firestore_remote_store.dart`, `lib/core/sync/sync_providers.dart`
- Test: `test/core/sync/sync_providers_test.dart`

**Interfaces:**
- Produces: `final remoteStoreProvider = Provider<RemoteStore?>` (null senza Firebase); `final syncEngineProvider = Provider<SyncEngine?>` che esiste quando c'è un utente e un `RemoteStore`, si ricrea al cambio di uid e chiama `stop()` in `ref.onDispose`; `final syncStatusProvider = StreamProvider<SyncStatus>` (`paused` senza account se ci sono viaggi condivisi).
- `FirestoreRemoteStore(FirebaseFirestore)`: `DateTime` ↔ `Timestamp`, batch, `FirebaseException` `permission-denied` → `RemoteRejected`, `unavailable` → `RemoteUnavailable`; `watchMyTripIds` con `collectionGroup('members').where('uid', isEqualTo: uid)`.
- In `app.dart` al ritorno in primo piano: `pushPending()`.

- [ ] **Step 1:** `flutter pub add cloud_firestore`; `cd ios && pod install` se serve; build del simulatore riuscita.
- [ ] **Step 2:** test dei provider con `FakeRemoteStore` e `FakeAuthService`: niente utente → nessun engine; utente → engine; cambio di uid → engine nuovo e il vecchio fermato; senza account con viaggi condivisi → `paused`.
- [ ] **Step 3:** FAIL → implementa → PASS. `FirestoreRemoteStore` non ha test unitari: lo provano Task 10 e l'emulatore (`tool/test_rules.sh` resta verde).
- [ ] **Step 4:** commit "Sincronizzatore collegato a Firestore e all'account".

### Task 6: Condividere un viaggio e pagina Membri

**Files:**
- Create: `lib/features/members/data/sharing_service.dart`, `lib/features/members/data/invite_code.dart`, `lib/features/members/data/member_providers.dart`, `lib/features/members/ui/members_screen.dart`
- Modify: `lib/features/trips/ui/trip_more_screen.dart`, `lib/app/router.dart`, `lib/l10n/app_it.arb`
- Test: `test/features/members/invite_code_test.dart`, `test/features/members/sharing_service_test.dart`, `test/features/members/members_screen_test.dart`

**Interfaces (produce):**
- `String newInviteCode([Random? random])` (alfabeto e lunghezza dei Global Constraints).
- `class SharingService { Future<void> share(String tripId, AppUser user); Future<String> newInvite(String tripId, AppUser user); Future<void> removeMember(String tripId, String uid); }` — `share`: `sharedAt`, `accountUid`, riga `members` dell'organizzatore, `pushPending()`, poi invito; `newInvite` cancella l'invito precedente del viaggio. Errori: `NeedsAccount`, `RemoteUnavailable`.
- Rotta `/trips/:tripId/members`; in Altro "Condividi viaggio" (non condiviso) o "Membri" (condiviso).

- [ ] **Step 1:** test: codice di 8 caratteri dell'alfabeto; `share` scrive nel `FakeRemoteStore` viaggio, membro organizzatore e righe, senza documenti personali, e crea un invito con scadenza a 7 giorni; `newInvite` toglie il vecchio; schermata: conferma con il testo della spec, codice grande, **Copia** mette il codice negli appunti, "Vale fino al …", togliere un membro chiede conferma; senza account porta ad Account con "Per condividere serve un account".
- [ ] **Step 2:** FAIL → implementa → PASS.
- [ ] **Step 3:** commit "Condividere un viaggio: pagina Membri e codice di invito".

### Task 7: Entrare con un codice

**Files:**
- Create: `lib/features/members/data/join_service.dart`, `lib/features/members/ui/join_trip_sheet.dart`
- Modify: `lib/features/trips/ui/trips_list_screen.dart`, `lib/features/account/ui/account_screen.dart` (riuso del dialogo del nome), `lib/l10n/app_it.arb`
- Test: `test/features/members/join_service_test.dart`, `test/features/members/join_trip_sheet_test.dart`

**Interfaces (produce):**
- `class JoinService { Future<String> join(String code, AppUser user); }` → restituisce `tripId`; passi: `readInvite` (normalizza maiuscole e spazi), scrive `members/{uid}` con `inviteCode`, scarica il viaggio con `applyRemote` (`sharedAt`, `accountUid`), restituisce l'id. Errori: `InviteInvalid` (inesistente o scaduto), `AlreadyMember`, `RemoteUnavailable`, `NeedsAccount`.
- Se `user.displayName` è vuoto, il foglio chiede "Come ti chiami?" e chiama `AuthService.updateName` prima di entrare.

- [ ] **Step 1:** test: codice valido → righe in Drift e viaggio aperto su Oggi; scaduto o inesistente → "Codice non valido o scaduto"; già membro → "Sei già in questo viaggio"; offline → "Serve la rete per entrare"; nome vuoto → prima la domanda del nome; senza account → Account.
- [ ] **Step 2:** FAIL → implementa → PASS.
- [ ] **Step 3:** commit "Entrare in un viaggio con un codice".

### Task 8: Uscire, essere tolti, eliminazione, cambio di account

**Files:**
- Modify: `lib/features/members/data/sharing_service.dart` (`leave`), `lib/core/sync/sync_engine.dart`, `lib/features/trips/ui/trip_settings_screen.dart` (eliminare: solo organizzatore nei condivisi), `lib/features/trips/ui/trips_list_screen.dart` (messaggio "Non fai più parte di «…»", icona condiviso, "In attesa di rete" / "In pausa"), `lib/features/account/ui/account_screen.dart` (avviso prima di accedere con un altro account), `lib/l10n/app_it.arb`
- Test: `test/features/members/leave_test.dart`, `test/core/sync/account_switch_test.dart`, `test/features/trips/shared_trip_list_test.dart`

**Interfaces (produce):**
- `SharingService.leave(String tripId, AppUser user)`: `deleteMember` remoto, poi `remoteRemovedAt` e rimozione locale; l'organizzatore non ha "Esci".
- `Future<void> removeTripsOfOtherAccounts(String uid)`: viaggi con `accountUid != null && accountUid != uid` → rimozione locale con `TripRemover`.
- Nomi: al cambio del nome dell'account si aggiornano le righe `members` con il proprio uid.

- [ ] **Step 1:** test: uscire toglie il viaggio dal telefono e non invia righe; tolto dall'organizzatore (riga `members` sparita nel finto) → viaggio tolto e messaggio una volta; eliminato dall'organizzatore → tolto per gli altri; partecipante non vede "Elimina viaggio"; senza account il viaggio condiviso resta, si modifica, `status` `paused`; rientro con lo stesso uid → le modifiche partono; accesso con un altro uid → avviso, poi i viaggi condivisi del primo spariscono e quelli non condivisi restano; cambio del nome → riga `members` aggiornata; `status` in `error` per una riga respinta → messaggio "Alcune modifiche non sono state inviate" con "Controlla data e ora del telefono".
- [ ] **Step 2:** FAIL → implementa → PASS.
- [ ] **Step 3:** commit "Uscire, essere tolti, eliminazione e cambio di account".

### Task 9: Documenti personali e comuni

**Files:**
- Modify: `lib/features/documents/ui/document_form_screen.dart`, `lib/features/documents/data/document_repository.dart`, `lib/features/documents/ui/documents_screen.dart`, `lib/features/documents/ui/document_viewer_screen.dart`, `lib/features/expenses/ui/expense_form_screen.dart` (e dove si apre lo scontrino), `lib/l10n/app_it.arb`
- Test: `test/features/documents/shared_documents_test.dart`, `test/features/expenses/receipt_elsewhere_test.dart`

**Interfaces (produce):**
- `DocumentRepository.createDocument(..., bool shared = false, String? addedBy)` e `setShared(String id, bool shared)`.
- Un documento senza file sul telefono e con `addedBy` di un altro membro: riga con "File sul telefono di <nome>", non si apre; lo stesso per lo scontrino di una spesa (`addedBy`).

- [ ] **Step 1:** test: interruttore "Visibile a tutti" solo nei viaggi condivisi, spento di default; acceso → `shared = true`; documento arrivato senza file → "File sul telefono di Marco", tocco che non apre il visore; scontrino di un altro → stessa scritta.
- [ ] **Step 2:** FAIL → implementa → PASS.
- [ ] **Step 3:** commit "Documenti personali e comuni nei viaggi condivisi".

### Task 10: Regole online, prova su due simulatori, documentazione

**Files:**
- Modify: `CLAUDE.md` (Navigazione, Modello dei dati, Piano di lavoro, Firebase: Firestore attivo e regole), `docs/design/linee-guida.md` (pagina Membri, foglio "Entra con un codice")

- [ ] **Step 1:** Davide: Console Firebase → Firestore Database → crea il database (Europa, stessa regione di Auth) in modalità produzione; poi `firebase login` nel terminale (`! firebase login`).
- [ ] **Step 2:** `firebase use --add` (progetto di Davide) e `firebase deploy --only firestore:rules`; l'indice della collection group su `members.uid` se Firestore lo chiede (link nell'errore).
- [ ] **Step 3:** prova a mano con due account su iPhone 18 Pro e iPad: condividere, entrare con il codice, modifica offline e ritorno della rete, stessa voce modificata sui due, uscire, eliminare. Annota l'esito nel registro.
- [ ] **Step 4:** aggiorna CLAUDE.md e le linee guida; commit "Condivisione: regole online e documentazione".
