# Cambi di mercato — piano di lavoro

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** il cambio delle valute che la BCE non pubblica arriva da Currency API, con la stessa riserva offline.

**Architecture:** `CurrencyApiSource implements FxRateSource` con due indirizzi; `FxRateRepository` sceglie la fonte per coppia; `FxSource.market`.

**Tech Stack:** Flutter, Riverpod 3, Drift, `http` (già presente).

**Spec:** `docs/superpowers/specs/2026-12-25-cambi-mercato-design.md`

## Global Constraints
- Nessun pacchetto nuovo; nessuna migrazione.
- Richieste: solo codici di valuta e data; `User-Agent` = `appUserAgent`; timeout 5 s.
- Material 3; testi e commenti in italiano; commit chiusi da `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Prima di dire finito: `dart format .`, `flutter analyze` pulito, `flutter test` verde.

## Review Focus
1. Primo indirizzo giù, secondo su: il cambio arriva. Test in Task 1.
2. Valuta sconosciuta al servizio: come offline, nessuna eccezione. Test in Task 1.
3. Coppie BCE: non passano mai dalla fonte di mercato. Test in Task 1.
4. Cambio salvato di una coppia non BCE offline: "ultimo salvato" con fonte `market`. Test in Task 1.
5. Spesa in VND offline: provvisoria, poi aggiornata da sola. Test in Task 2.

---

### Task 1: Fonte di mercato e scelta della fonte

**Files:**
- Modify: `lib/features/expenses/data/expenses_table.dart` (`FxSource.market`), `fx_rate_source.dart` (`CurrencyApiSource`, `marketRateSourceProvider`), `fx_rate_repository.dart` (`FxRateRepository(db, ecb, {FxRateSource? market})`, `isProvisionalRate`), `expense_providers.dart`
- Test: `test/features/expenses/fx_rate_source_test.dart`, `fx_rate_repository_test.dart`, `provisional_rate_updater_test.dart`

- [ ] **Step 1:** test: `CurrencyApiSource` chiede `…@2030-04-01/v1/currencies/vnd.json` per un giorno passato e `@latest` per oggi o dopo, legge `rates[to]` in minuscolo e `date`; con il primo indirizzo in errore usa il secondo; codice mancante o ≤ 0, HTTP diverso da 200 su tutti e due, tempo scaduto → `FxRateUnavailableException`; `User-Agent`. Repository: coppia BCE → fonte BCE; VND/EUR → fonte di mercato con `FxSource.market`; offline con cambio salvato VND → `market`, non fresco; senza fonte di mercato → nessuna richiesta. `isProvisionalRate(market, fresh: false)` → true.
- [ ] **Step 2:** falliscono.
- [ ] **Step 3:** implementare.
- [ ] **Step 4:** verdi, suite, analyze.
- [ ] **Step 5:** commit `Spese: cambi di mercato per le valute fuori dalla BCE`.

### Task 2: Interfaccia e documenti

**Files:**
- Modify: `lib/features/expenses/ui/fx_rate_row.dart`, `expense_form_screen.dart`, `currency_picker_sheet.dart`, `lib/l10n/app_it.arb`, `docs/design/linee-guida.md`, `CLAUDE.md`
- Test: `test/features/expenses/expense_form_screen_test.dart`, `currency_picker_sheet_test.dart`, `expenses_screen_test.dart`

- [ ] **Step 1:** test: spesa in VND con la rete → riga "mercato" e "aggiornato", salvata `market` non provvisoria; offline senza cambi → "Scrivi cambio"; "Aggiorna cambio" c'è anche per VND e scarica; selettore: VND dice "cambio di mercato"; spesa VND provvisoria aggiornata aprendo Spese.
- [ ] **Step 2:** falliscono.
- [ ] **Step 3:** implementare; aggiornare i test che davano per scontato "niente pulsante per VND".
- [ ] **Step 4:** verdi, suite, analyze; prova sul simulatore con una spesa in VND.
- [ ] **Step 5:** commit `Spese: cambio di mercato nel modulo e nel selettore`.
