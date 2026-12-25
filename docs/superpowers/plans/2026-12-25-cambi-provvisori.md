# Cambi provvisori — piano di lavoro

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** le spese salvate con un cambio di riserva si aggiornano da sole con il cambio BCE quando torna internet.

**Architecture:** colonna `fxProvisional` in `expenses` (schema 9); una funzione pura decide se un cambio è provvisorio; `ProvisionalRateUpdater` riprova all'avvio, al ritorno in primo piano e all'apertura della scheda Spese.

**Tech Stack:** Flutter, Riverpod 3, Drift (make-migrations), nessun pacchetto nuovo.

**Spec:** `docs/superpowers/specs/2026-12-25-cambi-provvisori-design.md`

## Global Constraints
- Nessun pacchetto nuovo.
- Commenti e testi in italiano; commit chiusi da `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Soldi in `int` unità minori; conversione con `convertMinor`.
- L'interfaccia legge solo dal database; la rete scrive (`fx_rates`, `expenses`).
- Material 3 (`docs/design/linee-guida.md`).
- Prima di dire finito un task: `dart format .`, `flutter analyze` pulito, `flutter test` verde.

## Review Focus
1. **Offline al tentativo:** nessuna modifica, nessuna eccezione che esce dal giro. Test in Task 2.
2. **Cambi a mano:** mai toccati. Test in Task 2.
3. **Spesa futura:** resta provvisoria finché la data non arriva. Test in Task 2.
4. **Spesa cancellata:** non si aggiorna. Test in Task 2.
5. **Modifica di una spesa provvisoria cambiando solo l'importo:** il segno resta. Test in Task 3.

---

### Task 1: Colonna, migrazione e repository

**Files:**
- Modify: `lib/features/expenses/data/expenses_table.dart`, `lib/core/database/app_database.dart`, `lib/features/expenses/data/expense_repository.dart`, `lib/features/expenses/data/fx_rate_repository.dart`
- Generated: `drift_schemas/default/drift_schema_v9.json`, `test/drift/default/generated/schema_v9.dart`
- Test: `test/drift/default/migration_test.dart`, `test/features/expenses/expense_repository_test.dart`, `test/features/expenses/fx_rate_repository_test.dart`

**Interfaces:**
- Produces: colonna `BoolColumn get fxProvisional` (default `false`); `createExpense(..., bool fxProvisional = false)` e `updateExpense(..., bool fxProvisional = false)`; `Future<List<Expense>> provisionalExpenses()` (non cancellate, di tutti i viaggi); `Future<void> applyFreshRate(String id, {required double fxRateToBase, required DateTime fxRateDate, required int baseAmountMinor})` (toglie il segno, aggiorna `updatedAt`); `bool isProvisionalRate({required FxSource source, required bool fresh, required DateTime date, required DateTime today})` in `fx_rate_repository.dart`.

- [ ] **Step 1:** test: migrazione v8→v9 conserva le spese con `fx_provisional = 0`; `createExpense` con `fxProvisional: true` lo salva; `provisionalExpenses` esclude cancellate e non provvisorie; `applyFreshRate` scrive i tre campi e mette `fxProvisional = false`; `isProvisionalRate`: ecb non fresco → true, ecb fresco oggi → false, ecb fresco domani → true, manual/identity → false.
- [ ] **Step 2:** eseguirli: falliscono.
- [ ] **Step 3:** colonna, `schemaVersion 9` con `if (from < 9) await m.addColumn(expenses, expenses.fxProvisional);`, `dart run drift_dev make-migrations`, `build_runner`, metodi.
- [ ] **Step 4:** test verdi, suite verde, analyze pulito.
- [ ] **Step 5:** commit `Spese: segno di cambio provvisorio (schema 9)`.

### Task 2: Aggiornamento automatico

**Files:**
- Create: `lib/features/expenses/data/provisional_rate_updater.dart`
- Modify: `lib/features/expenses/data/expense_providers.dart`, `lib/app/app.dart` (avvio e ritorno in primo piano), `lib/features/expenses/ui/expenses_screen.dart` (apertura)
- Test: `test/features/expenses/provisional_rate_updater_test.dart`

**Interfaces:**
- Consumes: Task 1.
- Produces: `ProvisionalRateUpdater(AppDatabase db, FxRateRepository rates, DateTime Function() clock)` con `Future<int> run()` (quante spese aggiornate; un giro alla volta); `provisionalRateUpdaterProvider`.

- [ ] **Step 1:** test: con rete aggiorna cambio, giorno, importo convertito (valuta del viaggio) e toglie il segno; offline non cambia niente e non lancia; manual non provvisorie non toccate; futura resta (nessuna richiesta) e si aggiorna quando il clock arriva al suo giorno; cancellata non si aggiorna; due spese con stessa coppia e giorno → una richiesta; dopo un errore di rete il giro si ferma; nessuna spesa provvisoria → nessuna richiesta; due `run()` insieme → una sola serie di richieste.
- [ ] **Step 2:** falliscono.
- [ ] **Step 3:** implementare; `TPlannerApp` diventa `ConsumerStatefulWidget` che chiama `run()` dopo il primo frame e su `AppLifecycleListener.onResume`; `ExpensesScreen` lo chiama all'apertura. Errori inattesi presi e ignorati (si riprova la volta dopo).
- [ ] **Step 4:** verdi, suite, analyze.
- [ ] **Step 5:** commit `Spese: i cambi provvisori si aggiornano quando torna internet`.

### Task 3: Modulo, elenco e documenti

**Files:**
- Modify: `lib/features/expenses/ui/expense_form_screen.dart`, `lib/features/expenses/ui/expense_tile.dart`, `lib/l10n/app_it.arb` (`expenseRateProvisional`: "Cambio provvisorio"), `docs/design/linee-guida.md`, `CLAUDE.md` (campo nel modello)
- Test: `test/features/expenses/expense_form_screen_test.dart`, `test/features/expenses/expenses_screen_test.dart`

- [ ] **Step 1:** test: salvata offline con "ultimo salvato" → `fxProvisional` true; con rete → false; a mano → false; modifica di una provvisoria cambiando solo l'importo → resta true; l'elenco mostra "Cambio provvisorio" solo sulle provvisorie.
- [ ] **Step 2:** falliscono.
- [ ] **Step 3:** il modulo tiene `_provisional` (dal salvataggio in modifica, da `isProvisionalRate` a ogni nuovo cambio, false a mano) e lo passa a create/update; `ExpenseTile` mostra il sottotitolo; documenti aggiornati.
- [ ] **Step 4:** verdi, suite, analyze; prova sul simulatore (spesa offline, poi rete e riapertura della scheda Spese).
- [ ] **Step 5:** commit `Spese: cambio provvisorio nel modulo e nell'elenco`.
