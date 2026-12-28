# Spese di gruppo: chi ha pagato, divisione, saldi — piano di lavoro

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** nei viaggi condivisi ogni spesa dice chi ha pagato e tra chi si divide; la schermata Spese mostra i saldi, chi dà a chi e permette di segnare un rimborso.

**Architecture:**
- Pagatore e divisione stanno **dentro la riga della spesa**: `payerId` c'è già; si aggiungono le colonne `kind` e `split` (JSON in testo). Così viaggiano e vincono insieme nella sincronizzazione esistente.
- Un rimborso è una spesa con `kind = settlement`, pagata da chi dà e divisa tutta su chi riceve.
- I conti sono funzioni pure in `balances.dart`, in interi, deterministiche.

**Tech Stack:** Flutter, Drift (schema 14), Riverpod, go_router, Firestore (regole). Nessun pacchetto nuovo (`dart:convert` per il JSON).

**Spec:** `docs/superpowers/specs/2026-12-28-spese-di-gruppo-design.md`

## Global Constraints
- Importi interi in unità minori, mai `double` per i soldi; il cambio resta un `double` e si converte con `.round()`, come oggi.
- L'interfaccia legge solo Drift.
- Viaggi **non condivisi** (`trip.sharedAt == null`): nessun cambiamento visibile né di dati.
- Le persone sono i membri del viaggio: `Members.id == uid`. Niente persone a mano.
- `kind`: `expense` | `settlement`, default `expense`. `split`: testo JSON o null; nel cloud resta una **stringa**.
- Formato `split`, chiavi in quest'ordine, membri ordinati per `id`:
  `{"payerName":"Davide","mode":"equal","members":[{"id":"uidA","name":"Davide"},…]}`;
  con `"mode":"amounts"` ogni membro ha anche `"amountMinor"`, nella **valuta pagata**, e la somma è uguale ad `amountMinor` della spesa;
  con `"mode":"shares"` (idea da Splitwise, scelta di Davide) ogni membro ha anche `"shares"`, intero da 1 in su.
- La spesa **conta nei saldi** solo se: non è cancellata, `payerId != null` e `split` è leggibile e valido. Le altre con `payerId` impostato ma `split` non valido sono "da sistemare". Quelle con `payerId == null`, nei viaggi condivisi, sono "da sistemare" anche loro.
- Quote nella valuta del viaggio, ricavate ogni volta da `baseAmountMinor`, **divisione esatta** (decisione di Davide):
  - `equal`: ognuno `base ÷ n` per difetto;
  - `amounts`: ognuno `amountMinor_i × base ÷ amount` per difetto;
  - `shares`: ognuno `shares_i × base ÷ (somma delle quote)` per difetto;
  - i centesimi che avanzano si aggiungono alla quota di **chi ha pagato** (`payerId`), anche se non è nella divisione;
  - esempio: 100,00 € tra 3 → 33,33 a testa.
- Saldo = somma di `baseAmountMinor` pagati − somma delle proprie quote. La somma di tutti i saldi è sempre 0.
- Chi dà a chi: chi ha il debito più grande paga a chi ha il credito più grande il minimo dei due; si ripete. A parità di importo vince l'ordine di `id`.
- I rimborsi non entrano in: totale, totale del giorno, percentuali per categoria, cambi provvisori.
- Nome di una persona, in quest'ordine:
  1. membro attivo;
  2. riga cancellata in `members`;
  3. `name` o `payerName` salvato in `split`;
  4. "Ex membro".
- La divisione salvata **non si ricostruisce mai** dai membri attuali.
- Testi in italiano nei file ARB, con la copia esatta della specifica:
  - "Pagato da", "Diviso tra", "Tutti ({count}) · in parti uguali";
  - "Parti uguali", "Quote", "Importi diversi", "Restano {amount}", "Troppo di {amount}";
  - "La tua parte del viaggio: {amount}", "Hai prestato {amount}", "Devi {amount}", "Hai dato {amount}", "Hai ricevuto {amount}";
  - "Nessuno", "Saldi", "Vedi chi dà a chi", "{count} spese da sistemare: non contano";
  - "Chi dà a chi", "Segna come rimborsato", "Siete pari", "rimborso", "Ex membro";
  - "{name} ha ancora un saldo di {amount}".
- Material Design 3 e regola dei dettagli (`docs/design/linee-guida.md`); colori dai ruoli del `ColorScheme`.
- Dopo ogni task: riassunto in italiano a Davide, come provarlo sul simulatore, **attendere il suo OK** (CLAUDE.md).
- Commit in italiano chiusi da `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` e `Claude-Session: https://claude.ai/code/session_01GYTzD7a8yUP76pdjPD2d9N`; `dart format .`, `flutter analyze` pulito, `flutter test` verde.
- Regole di Firestore: provate con `bash tool/test_rules.sh`. Si pubblicano su `planny-8a5cf` **solo con l'OK esplicito di Davide**, sempre con `--project`. Mai `.firebaserc`, mai push senza chiedere.
- Mai stampare né mettere in git `GoogleService-Info.plist` o le sue chiavi.

## Review Focus
1. Con "Importi diversi" scelto, l'utente cambia l'importo totale o la valuta: il salvataggio resta bloccato finché la somma non torna esatta; mai una divisione salvata che non somma. Test in Task 5.
2. Un cambio provvisorio si aggiorna da solo (`applyFreshRate`): le quote seguono il nuovo `baseAmountMinor` e la somma dei saldi resta 0. Test in Task 2 e 3.
3. Viaggio condiviso con un solo membro (l'organizzatore): ogni spesa è sua, saldo 0, "Siete pari", nessun "Chi dà a chi". Test in Task 2 e 6.
4. Un rimborso eliminato (o modificato a importo parziale): il debito torna aperto (o resta la differenza). Test in Task 2 e 6.
5. Spesa pagata da un ex membro, ricevuta da un telefono entrato dopo (nessuna riga `members` per lui): il nome viene da `payerName` e i saldi includono quella persona. Test in Task 2.

---

### Task 1: Schema 14, `ExpenseSplit`, codec e regole di Firestore

**Files:**
- Create: `lib/features/expenses/data/expense_split.dart`
- Modify: `lib/features/expenses/data/expenses_table.dart`, `lib/core/database/app_database.dart`, `lib/core/sync/row_codec.dart`, `lib/core/sync/fake_remote_store.dart`, `firestore.rules`
- Generated: `app_database.g.dart`, `drift_schemas/default/drift_schema_v14.json`, `test/drift/default/generated/schema_v14.dart` (`dart run drift_dev make-migrations`)
- Test: `test/features/expenses/expense_split_test.dart`, `test/drift/default/migration_test.dart`, `test/core/sync/row_codec_test.dart`, `test/core/sync/fake_remote_store_test.dart`, `test/firestore_rules/firestore_rules_test.dart`

**Interfaces:**
- Produces:
  - `enum ExpenseKind { expense, settlement }` in `expenses_table.dart`; colonne `kind => textEnum<ExpenseKind>().withDefault(const Constant('expense'))()`, `split => text().nullable()()`.
  - In `expense_split.dart`:
    - `enum SplitMode { equal, amounts }`;
    - `class SplitMember { const SplitMember({required String id, required String name, int? amountMinor}); }`;
    - `class ExpenseSplit { const ExpenseSplit({required String payerName, required SplitMode mode, required List<SplitMember> members}); String encode(); static ExpenseSplit? tryDecode(String? json); }`, con `==`/`hashCode` per valore.

- [ ] **Step 1: test di `ExpenseSplit`.** `expense_split_test.dart`:
  - "encode ordina i membri per id e scrive le chiavi in ordine": membri `b`, `a` → stringa esatta `{"payerName":"Davide","mode":"equal","members":[{"id":"a","name":"Anna"},{"id":"b","name":"Bea"}]}`;
  - "amounts scrive amountMinor": `…{"id":"a","name":"Anna","amountMinor":700}…`;
  - "tryDecode(encode(x)) == x" per i due modi;
  - "tryDecode restituisce null" per: `null`, `''`, `'{'`, `[]` di membri, modo sconosciuto, `amounts` senza `amountMinor` o con un valore negativo, `id` ripetuto.
- [ ] **Step 2:** esegui `flutter test test/features/expenses/expense_split_test.dart`: deve fallire perché la classe non esiste.
- [ ] **Step 3:** scrivi `expense_split.dart` (`dart:convert`). `encode` ordina sempre per `id`.
- [ ] **Step 4:** aggiungi `kind` e `split` a `Expenses`; `schemaVersion => 14`; in `onUpgrade`:
  ```dart
  if (from >= 8 && from < 14) { await m.addColumn(expenses, expenses.kind); await m.addColumn(expenses, expenses.split); }
  ```
  Aggiorna il commento della cronologia dello schema. Il trigger `expenses_updated_at` scatta già su ogni colonna: non va cambiato.
- [ ] **Step 5:** esegui `dart run build_runner build --delete-conflicting-outputs`, poi `dart run drift_dev make-migrations`. Aggiungi al `migration_test.dart` il caso "da v13 a v14 le spese restano intatte e diventano `kind = expense`, `split = null`".
- [ ] **Step 6: codec.** In `RowCodec`, per `Expense` aggiungi `'kind': row.kind.name` e `'split': row.split`. In `expenseFromRemote`:
  - se manca `kind` → `ExpenseKind.expense`;
  - `split` si copia così com'è se è una stringa, altrimenti null;
  - un `kind` sconosciuto dà `FormatException`, come le altre enum.

  Test in `row_codec_test.dart`:
  - "andata e ritorno con kind settlement e split";
  - "riga senza kind vale expense";
  - "split non stringa diventa null".
- [ ] **Step 7: regole.** Nel `match /{collection}/{rowId}`:
  - in create e update, `kind` (se presente) deve stare in `['expense','settlement']`;
  - in create e update, `split` (se presente e non null) deve essere `string` con `size() <= 10000`;
  - solo in update: se `resource.data` ha la chiave `kind`, anche `incoming()` deve averla; lo stesso per `split`.

  Tutto vale solo per `collection == 'expenses'`. Commento in italiano: "la 0.12 riscrive la spesa senza questi campi".
- [ ] **Step 8: test delle regole** in `firestore_rules_test.dart`, gruppo `'spese di gruppo'`:
  - "kind ammesso: expense e settlement sì, altro no";
  - "split: stringa sì, numero no, oltre 10000 caratteri no";
  - "una spesa con kind e split non si riscrive senza (telefono 0.12)": update senza le chiavi → 403, con le chiavi → 200;
  - "una spesa vecchia senza kind si aggiorna anche senza": 200.

  Rendi `FakeRemoteStore` severo allo stesso modo sull'ultimo punto (rifiuta con `RemoteRejected`), con un test in `fake_remote_store_test.dart`.
- [ ] **Step 9:** esegui `bash tool/test_rules.sh` (tutti verdi), `flutter test`, `flutter analyze`, `dart format .`.
- [ ] **Step 10:** commit "Spese di gruppo: schema 14, divisione nella spesa, regole".

### Task 2: Conti puri (`balances.dart`)

**Files:**
- Create: `lib/features/expenses/data/balances.dart`
- Test: `test/features/expenses/balances_test.dart`

**Interfaces:**
- Consumes: `ExpenseSplit`, `ExpenseKind` (Task 1).
- Produces (funzioni pure):
  - `Map<String, int>? sharesFor(Expense e)`: quote nella valuta del viaggio per id. Null se la spesa non conta.
  - `bool needsFixing(Expense e)`: non cancellata, con `payerId == null`, oppure con `split` non valido o con `amounts` che non somma `amountMinor`.
  - `Map<String, int> balancesOf(List<Expense> expenses)`: solo le persone presenti, anche con saldo 0.
  - `class Transfer { const Transfer({required String fromId, required String toId, required int amountMinor}); }` con `==` per valore.
  - `List<Transfer> settleUp(Map<String, int> balances)`.
  - `String personName(String id, {required List<Member> active, required List<Member> removed, required List<Expense> expenses, required String exMember})`.

- [ ] **Step 1: test con i valori esatti.**
  - **Quote `equal`:**
    - base 10000 tra `a`, `b`, `c`, pagata da `a` → `{a:3334, b:3333, c:3333}`;
    - pagata da `d`, che non è nella divisione → `{a:3333, b:3333, c:3333, d:1}`.
  - **Quote `amounts`:** `amountMinor` 1000 con `a:700`, `b:300`, base 613:
    - pagata da `a` → `{a:430, b:183}`;
    - pagata da `b` → `{a:429, b:184}`.
  - **Spese che non contano:** per `payerId` null, `split` null, `split` illeggibile e `amounts` che somma 999 su 1000, `sharesFor` dà null e `needsFixing` dà true. Una spesa cancellata dà `sharesFor` null e `needsFixing` false.
  - **Saldi:** spesa pagata da `a`, base 300, `equal` su `a`, `b`, `c`, più un rimborso pagato da `b`, base 100, diviso su `[a]` → `{a:100, b:0, c:-100}`. La somma è 0 (asserita in ogni test dei saldi).
  - **Rimborso eliminato** (stessi dati, rimborso con `deletedAt`) → `{a:200, b:-100, c:-100}`. **Parziale** a 40 → `{a:160, b:-60, c:-100}`.
  - **Cambio aggiornato:** la stessa spesa con base 303 → quote `{a:101, b:101, c:101}` e somma dei saldi 0.
  - **Un solo membro:** spesa di `a` divisa su `[a]` → `{a:0}`, e `settleUp` dà `[]`.
  - **`settleUp`:** `{a:50, b:30, c:-40, d:-40}` → `[c→a 40, d→b 30, d→a 10]`. Con tutti a 0 → `[]`.
  - **`personName`:**
    - attivo → il nome attuale;
    - solo in `removed` → il nome di quella riga;
    - né attivo né in `removed`, ma pagatore di una spesa con `payerName: "Marco"` → "Marco";
    - presente solo come membro di uno `split` → il `name` di quel membro;
    - nessuna traccia → `exMember`.
- [ ] **Step 2:** esegui i test: devono fallire.
- [ ] **Step 3:** scrivi `balances.dart`. Per i nomi da `split` vince la spesa più recente per `updatedAt`.
- [ ] **Step 4:** esegui i test: devono passare. Poi `flutter analyze` e `dart format .`.
- [ ] **Step 5:** commit "Spese di gruppo: saldi e chi dà a chi".

### Task 3: Repository e riepilogo senza rimborsi

**Files:**
- Modify: `lib/features/expenses/data/expense_repository.dart`, `lib/features/expenses/data/expense_summary.dart`, `lib/features/members/data/member_providers.dart`
- Test: `test/features/expenses/expense_repository_test.dart`, `test/features/expenses/expense_summary_test.dart`, `test/features/expenses/provisional_rate_updater_test.dart`

**Interfaces:**
- Produces:
  - `createExpense(..., String? payerId, ExpenseSplit? split)`: nuovi parametri opzionali; `kind` è sempre `expense`.
  - `updateExpense(id, ..., required String? payerId, required ExpenseSplit? split)`: scrive anche null, nella **stessa** `write`.
  - `Future<String> createSettlement({required String tripId, required String fromId, required String fromName, required String toId, required String toName, required int amountMinor, required String currency, required DateTime date, String? addedBy})`:
    - rimborso in valuta del viaggio, `fxSource = identity`, `fxRateToBase = 1`, `fxRateDate = date`, `category = other`;
    - `payerId = fromId`;
    - `split = ExpenseSplit(payerName: fromName, mode: equal, members: [SplitMember(id: toId, name: toName)])`.
  - `Future<void> updateSettlement(String id, {required String fromId, required String fromName, required String toId, required String toName, required int amountMinor, required DateTime date})`.
  - `removedMembersProvider`: `StreamProvider.family<List<Member>, String>` con le righe di `members` del viaggio che hanno `deletedAt != null`.
  - `totalBaseMinor`, `percentByCategory` e `DayGroup.totalBaseMinor` ignorano `kind == settlement`. `groupByDay` tiene i rimborsi nelle liste.

- [ ] **Step 1: test.**
  - "createExpense salva payerId e split codificato";
  - "updateExpense cambia insieme importo, payerId e split in una scrittura" (un solo cambio di `updatedAt`);
  - "updateExpense con payerId null e split null li svuota";
  - "createSettlement crea un rimborso identity, other, pagato da chi dà, diviso su chi riceve";
  - "il totale e le percentuali ignorano i rimborsi; il totale del giorno anche, ma il rimborso resta nella lista";
  - "applyFreshRate su una spesa divisa: split e payerId restano, cambia solo base" (Review Focus 2);
  - "removedMembersProvider elenca solo i membri cancellati".
- [ ] **Step 2:** esegui i test: devono fallire.
- [ ] **Step 3:** implementa le funzioni.
- [ ] **Step 4:** esegui i test: devono passare. Poi tutti i test, `flutter analyze` e `dart format .`.
- [ ] **Step 5:** commit "Spese di gruppo: repository e rimborsi fuori dai totali".

### Task 4: Divisione per quote e parte personale (idee da Splitwise)

**Files:**
- Modify: `lib/features/expenses/data/expense_split.dart`, `lib/features/expenses/data/balances.dart`
- Test: `test/features/expenses/expense_split_test.dart`, `test/features/expenses/balances_test.dart`

**Interfaces:**
- Consumes: Task 1 (`ExpenseSplit`), Task 2 (`sharesFor`, `needsFixing`).
- Produces:
  - `enum SplitMode { equal, amounts, shares }`;
  - `SplitMember({required String id, required String name, int? amountMinor, int? shares})`;
  - `enum InvolvementKind { lent, owes, gave, received, none }`;
  - `class Involvement { const Involvement(this.kind, this.amountMinor); }` con `==` per valore;
  - `Involvement involvementFor(Expense e, String uid)`;
  - `int ownShareTotal(List<Expense> expenses, String uid)`.

**Regole:**
- `shares`: `encode` scrive `"shares"` dopo `"name"`, solo in modo `shares`; `tryDecode` rifiuta il modo `shares` con `shares` assente, non intero o minore di 1. `==` considera `shares` solo in modo `shares` (e `amountMinor` solo in `amounts`, come oggi). `encode` asserisce `shares >= 1` in modo `shares`.
- `sharesFor` in modo `shares`: `shares_i × base ÷ somma` per difetto, avanzo a chi ha pagato.
- `involvementFor`:
  - spesa che non conta (`sharesFor == null`) → `none`, 0;
  - `kind == expense`:
    - se `uid` ha pagato → `lent`, `base − (quota di uid o 0)`; se è 0 → `none`;
    - altrimenti, se `uid` ha una quota → `owes`, quella quota;
    - altrimenti → `none`;
  - `kind == settlement`: `uid` ha pagato → `gave`, base; `uid` riceve → `received`, base; altrimenti `none`.
- `ownShareTotal`: somma delle quote di `uid` nelle spese che contano con `kind == expense` (rimborsi esclusi).

- [ ] **Step 1: test.**
  - `expense_split_test.dart`:
    - "shares: encode e tryDecode" → `…{"id":"a","name":"Anna","shares":2}…`;
    - "tryDecode null per shares assente, 0, negativo o 1.5";
    - "in modo shares conta shares, non amountMinor".
  - `balances_test.dart`:
    - "quote shares": base 10000, `a:2`, `b:1`; pagata da `a` → `{a:6667, b:3333}`; pagata da `b` → `{a:6666, b:3334}`;
    - spesa base 10000, `equal` su `a`, `b`, `c`, pagata da `a`:
      - `involvementFor(…, 'a')` → `lent 6666`;
      - `'b'` → `owes 3333`;
      - `'d'` → `none`;
    - rimborso pagato da `b`, base 500, diviso su `[a]` → `'b'` `gave 500`, `'a'` `received 500`, `'c'` `none`;
    - spesa da sistemare → `none` per tutti;
    - spesa di `a` divisa solo su `[a]` → `'a'` `none` (non ha prestato niente);
    - `ownShareTotal` con la spesa e il rimborso qui sopra: `'b'` → 3333, `'a'` → 3334 (il rimborso non conta).
- [ ] **Step 2:** esegui i test: devono fallire.
- [ ] **Step 3:** implementa.
- [ ] **Step 4:** esegui i test: devono passare. Poi `flutter test`, `flutter analyze` e `dart format .`.
- [ ] **Step 5:** commit "Spese di gruppo: divisione per quote e parte personale".

### Task 5: Modulo della spesa (Pagato da, Diviso tra)

**Files:**
- Create: `lib/features/expenses/ui/split_sheet.dart`, `lib/features/expenses/ui/payer_sheet.dart`
- Modify: `lib/features/expenses/ui/expense_form_screen.dart`, `lib/l10n/app_it.arb`
- Test: `test/features/expenses/expense_form_screen_test.dart`, `test/features/expenses/split_sheet_test.dart`

**Interfaces:**
- Consumes:
  - da Task 1: `ExpenseSplit`;
  - da Task 3: `createExpense`/`updateExpense` con `payerId`/`split`, `removedMembersProvider`;
  - da Task 2: `personName`; da Task 4: `SplitMode.shares`, `SplitMember.shares`;
  - esistenti: `membersProvider(tripId)`, l'uid da `authServiceProvider`.

**Comportamento (vedi la specifica, sezione "Modulo della spesa"):**
- **Quando si vede:** le due righe compaiono solo se `trip.sharedAt != null`; altrimenti il modulo è identico a oggi.
- **Spesa nuova:** pagatore = il proprio membro; divisione `equal` su tutti i membri attivi. Salvare con solo l'importo scrive `payerId` e `split`.
- **Spesa esistente con `payerId == null`:** mostra "Pagato da: Nessuno". Se non si sceglie un pagatore si salva com'era (null, null). Se lo si sceglie e `split` non è valido, la divisione proposta è `equal` su tutti i membri attivi.
- **Foglio "Diviso tra":**
  - caselle dei membri attivi, più gli ex membri presenti nella divisione salvata (spuntati, in grigio; tolti, spariscono dal foglio);
  - almeno uno spuntato;
  - selettore Parti uguali / Quote / Importi diversi;
  - con "Quote", un contatore − 1 + per persona (minimo 1, di default 1) e accanto l'importo che le tocca;
  - con "Importi diversi", un campo per persona nella valuta pagata, e in fondo "Restano X" o "Troppo di X".
- **Somma con "Importi diversi":** Salva è disabilitato finché la somma non è esatta, anche se l'importo o la valuta cambiano dopo (Review Focus 1).
- **Pagatore:** il foglio elenca solo i membri attivi. Un pagatore ex membro resta mostrato finché non si cambia.
- **Nomi salvati:** `payerName` e `name` si prendono da `personName` al salvataggio.

- [ ] **Step 1: test di widget.**
  - "viaggio non condiviso: niente Pagato da né Diviso tra";
  - "nuova spesa condivisa: salvo solo l'importo → payerId mio, split equal su tutti";
  - "Importi diversi: con 700+200 su 1000 Salva è disabilitato e si legge Restano 1,00 €; con 700+300 salva";
  - "Importi diversi, poi l'importo passa a 1200: Salva torna disabilitato";
  - "Quote: Davide 2, Marco 1 su 100,00 € → accanto 66,66 € e 33,33 €; salva mode shares";
  - "Importi diversi con importo 0: Salva disabilitato";
  - "spesa con un ex membro: è spuntato e in grigio; tolto non torna; cambiando solo l'importo split resta con le stesse persone";
  - "spesa vecchia senza pagatore: Nessuno; salvare senza sceglierlo lascia null".
- [ ] **Step 2:** esegui i test: devono fallire.
- [ ] **Step 3:** implementa i fogli e il modulo, con componenti M3 (foglio dal basso, `SegmentedButton` per il modo, `CheckboxListTile`).
- [ ] **Step 4:** esegui i test: devono passare. Poi `flutter analyze`, `dart format .` e la build per il simulatore (`flutter build ios --simulator --debug`).
- [ ] **Step 5:** commit "Spese di gruppo: chi ha pagato e divisione nel modulo".

### Task 6: Schermata Spese, pagina Saldi, rimborsi

**Files:**
- Create: `lib/features/expenses/ui/balances_card.dart`, `lib/features/expenses/ui/balances_screen.dart`, `lib/features/expenses/ui/settlement_form_screen.dart`
- Modify: `lib/features/expenses/ui/expenses_screen.dart`, `lib/features/expenses/ui/expense_tile.dart`, `lib/app/router.dart`, `lib/l10n/app_it.arb`
- Test: `test/features/expenses/expenses_screen_test.dart`, `test/features/expenses/balances_screen_test.dart`

**Interfaces:**
- Consumes:
  - da Task 2: `balancesOf`, `settleUp`, `needsFixing`, `personName`; da Task 4: `involvementFor`, `ownShareTotal`;
  - da Task 3: `createSettlement`, `updateSettlement`, `removedMembersProvider`.
- Produces: la rotta `/trips/:tripId/expenses/balances` (in `_expensesRoutes`, prima di `:expenseId`). La rotta esistente `/trips/:tripId/expenses/:expenseId` apre `SettlementFormScreen` quando `kind == settlement`.

**Comportamento:**
- **Scheda Saldi** (solo nei viaggi condivisi, sotto il riepilogo):
  - persone ordinate per saldo decrescente, a parità per nome;
  - importi con segno nella valuta del viaggio;
  - "La tua parte del viaggio: X" con `ownShareTotal`;
  - "Vedi chi dà a chi" porta alla pagina Saldi.
  - Con spese da sistemare c'è la riga "{count} spese da sistemare: non contano". Toccandola si filtra l'elenco; un `InputChip` "Da sistemare" lo toglie.
- **Elenco:**
  - nei viaggi condivisi ogni spesa mostra "Pagato da {name}" e, con `involvementFor` e il proprio uid, "Hai prestato X", "Devi X", "Hai dato X" o "Hai ricevuto X" (niente con `none`);
  - un rimborso ha un'icona diversa e il testo "{da} → {a} · rimborso".
- **Pagina Saldi:**
  - i saldi, poi "Chi dà a chi" con `settleUp`;
  - ogni riga ha "Segna come rimborsato": apre un dialogo con l'importo modificabile, compreso tra 0 escluso e l'importo della riga; poi `createSettlement` con la data di oggi nel fuso del viaggio;
  - con tutti a 0 si legge "Siete pari".
- **Modulo del rimborso:** chi dà, chi riceve (solo membri attivi, diversi tra loro), importo, data; Elimina come per le spese.

- [ ] **Step 1: test di widget.**
  - "viaggio non condiviso: nessuna scheda Saldi";
  - "scheda Saldi con +42,10 / −30,00 / −12,10 nell'ordine";
  - "La tua parte del viaggio: 33,33 € dopo una spesa di 100,00 € tra 3 pagata da un altro";
  - "elenco: Hai prestato 66,66 € sulla propria spesa, Devi 33,33 € su quella di un altro";
  - "riga da sistemare: 2 spese, il tocco filtra l'elenco, il chip lo toglie";
  - "il rimborso nell'elenco: Marco → Davide · rimborso, fuori dal totale del giorno";
  - "pagina Saldi: Segna come rimborsato con 30,00 → la riga sparisce";
  - "parziale 10,00 → resta Marco → Davide 20,00";
  - "un solo membro: Siete pari" (Review Focus 3);
  - "eliminare il rimborso dal suo modulo riapre il debito" (Review Focus 4).
- [ ] **Step 2:** esegui i test: devono fallire.
- [ ] **Step 3:** implementa. Le animazioni di apertura seguono `docs/design/linee-guida.md` §7b, come le altre pagine delle spese.
- [ ] **Step 4:** esegui i test: devono passare. Poi `flutter analyze`, `dart format .` e la build per il simulatore.
- [ ] **Step 5:** commit "Spese di gruppo: saldi, chi dà a chi e rimborsi".

### Task 7: Avviso del saldo aperto, documentazione, prova finale

**Files:**
- Modify: `lib/features/members/ui/sharing_actions.dart` (`confirmAndLeaveTrip`), `lib/features/members/ui/members_screen.dart` (conferma di Togli), `lib/l10n/app_it.arb`, `CLAUDE.md`, `docs/design/linee-guida.md`, `TASKS.md`
- Test: `test/features/members/leave_test.dart`, `test/features/members/members_screen_test.dart`

- [ ] **Step 1: test.**
  - "Esci dal viaggio con saldo −30,00: la conferma dice Hai ancora un saldo di −30,00 € e si può uscire";
  - "Togli Marco con saldo: la conferma dice Marco ha ancora un saldo di …";
  - "saldo 0: nessuna riga in più".

  Aggiungi all'ARB "Hai ancora un saldo di {amount}" (per sé) accanto a "{name} ha ancora un saldo di {amount}".
- [ ] **Step 2:** esegui i test: devono fallire.
- [ ] **Step 3:** implementa con `balancesOf` sulle spese del viaggio.
- [ ] **Step 4:** esegui i test: devono passare.
- [ ] **Step 5: documentazione.**
  - **`CLAUDE.md`:**
    - `Expense` riceve `kind` (`expense` | `settlement`) e `split` (JSON: pagatore, modo, membri);
    - `ExpenseShare` non diventa una tabella (la divisione sta nella spesa);
    - schema Drift 14;
    - piano di lavoro, punto 4 "Spese in più valute e saldi": fatto.
  - **`linee-guida.md`:** una sezione per la scheda Saldi, la pagina Saldi e i fogli del modulo.
  - **`TASKS.md`:** segna "Spese di gruppo".
- [ ] **Step 6:** esegui `bash tool/test_rules.sh`, `flutter test`, `flutter analyze` e `dart format .`; poi la build per il simulatore, da installare su iPhone 18 Pro e iPad Pro 11.
- [ ] **Step 7:** commit "Spese di gruppo: avviso del saldo e documentazione".
- [ ] **Step 8 (Davide):**
  - OK esplicito per `firebase deploy --only firestore --project planny-8a5cf`;
  - prova con i due account: spesa divisa, importi diversi, rimborso, uscita con saldo;
  - nota: tutti i telefoni del gruppo vanno aggiornati prima di usare le spese di gruppo.
