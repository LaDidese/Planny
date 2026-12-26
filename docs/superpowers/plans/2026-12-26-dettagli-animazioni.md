# Dettagli di forma e animazioni — piano di lavoro

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** lo scorrimento delle righe muove tutto il riquadro con la stessa forma sotto; animazioni M3 tra le pagine (A per aprire un viaggio, D per i moduli dal FAB, C tra le schede); un controllo di tutte le schermate per la regola dei dettagli.

**Architecture:** un widget comune per lo scorrimento (`Swipeable`) che `ListBlock` / `ListBlockItem` mettono **fuori** dal loro `Material`, così scorre il riquadro intero; le transizioni A e D come `CustomTransitionPage` di go_router che parte da un rettangolo registrato al tocco (`TransitionOrigins`); il fade through nel `navigatorContainerBuilder` dello `StatefulShellRoute`.

**Tech Stack:** Flutter, go_router, Riverpod. Nessun pacchetto nuovo.

**Spec:** `docs/superpowers/specs/2026-12-26-dettagli-animazioni-design.md`

## Global Constraints
- Nessun pacchetto nuovo (`animations` escluso).
- Durate e curve solo dai token: A e D `Durations.long2` + `Curves.easeInOutCubicEmphasized`; C uscita `Durations.short1`, entrata `Durations.short3`, scala 0,92 → 1; "Riduci movimento" (`MediaQuery.disableAnimations`) → dissolvenza `Durations.short2` con `Easing.standard`. Mai `Duration(milliseconds:)` a mano.
- Colori dai ruoli del `ColorScheme`, raggi da `AppShapes` / `ListBlock.borderRadiusFor`.
- Ogni altra pagina resta con lo scorrimento di iOS e il gesto dal bordo.
- Soglia del controllo: piccolo (un file, la pagina non cambia) → si corregge; grande (più file, cambia disposizione o uso) → a Davide prima.
- Commit in italiano chiusi da `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`; `dart format .`, `flutter analyze` pulito, `flutter test` verde.

## Review Focus
1. Aprire un viaggio, tornare con il pulsante indietro e riaprirlo subito (o aprirne un altro durante l'animazione): nessuna eccezione, il rettangolo usato è quello giusto. Test in Task 3.
2. Rettangolo assente (link diretto, `appRouter.go` dai test, pagina ricostruita): dissolvenza, nessun errore. Test in Task 3 e 4.
3. Cambiare scheda due volte in fretta, e tornare a una scheda con una sottopagina aperta: ogni scheda tiene la sua pila e il suo scroll. Test in Task 2.
4. Scorrere una riga in un blocco di 1, al primo, in mezzo e all'ultimo posto: sotto la stessa forma, nessuna striscia fra righe. Test in Task 1.
5. "Riduci movimento" attivo: niente container transform né fade through. Test in Task 2, 3, 4.

---

### Task 1: Scorrimento con il riquadro intero

**Files:**
- Create: `lib/core/widgets/swipeable.dart`
- Modify: `lib/core/widgets/list_block.dart`, `lib/features/trips/ui/trips_list_screen.dart`, `lib/features/checklist/ui/checklist_item_row.dart`, `lib/features/checklist/ui/checklist_section_view.dart`
- Test: `test/core/widgets/swipeable_test.dart`, i test esistenti di checklist e I miei viaggi restano verdi

**Interfaces (produce):**
- `class SwipeAction { const SwipeAction({required Color color, required Color iconColor, required IconData icon}); }`
- `class Swipeable extends StatelessWidget { const Swipeable({required Key key, required Widget child, SwipeAction? start, SwipeAction? end, ConfirmDismissCallback? confirmDismiss, DismissDirectionCallback? onDismissed, BorderRadius borderRadius = BorderRadius.zero}); }` — `ClipRRect(borderRadius)` attorno a un `Dismissible` il cui `background` / `secondaryBackground` è il colore dell'azione con l'icona (padding orizzontale 24) e il cui `child` è il riquadro **intero** (sfondo compreso).
- `ListBlock`: se un figlio è un `Swipeable`, `ListBlockItem` mette lo `Swipeable` **fuori** dal proprio `Material` (con `borderRadius = ListBlock.borderRadiusFor(index, count)`) e il `Material` diventa il suo figlio. `ListBlockItem` ha lo stesso comportamento con un parametro `Swipeable? swipe` (per la checklist, che usa `ListBlockItem` direttamente).

- [ ] **Step 1:** test in `swipeable_test.dart`: in un `ListBlock` di 3 righe, trascinando a metà la seconda (`tester.startGesture` + `moveBy(Offset(120, 0))` + `pump`): il `Material` con `ListBlock.colorOf` si è spostato di 120 (`tester.getTopLeft`), lo sfondo dell'azione ha la `ClipRRect` con `borderRadiusFor(1, 3)`; stessa prova per indice 0, 2 e blocco di 1. Il `Material` non è antenato dello sfondo (`find.ancestor` vuoto).
- [ ] **Step 2:** falliscono.
- [ ] **Step 3:** implementare; I miei viaggi (righe, Archiviati, card in evidenza con raggio `AppShapes.extraLarge`) e la checklist usano `Swipeable`; i vecchi `_SwipeBackground` spariscono.
- [ ] **Step 4:** verdi; suite completa; analyze.
- [ ] **Step 5:** commit `Scorrimento: si muove il riquadro intero, sotto la stessa forma`.

### Task 2: Fade through tra le schede

**Files:**
- Create: `lib/app/fade_through_branches.dart`
- Modify: `lib/app/router.dart` (`StatefulShellRoute` con `navigatorContainerBuilder`)
- Test: `test/app/fade_through_test.dart`

**Interfaces (produce):** `class FadeThroughBranches extends StatefulWidget { const FadeThroughBranches({required int currentIndex, required List<Widget> children}); }` — tutti i rami restano montati (come `IndexedStack`); al cambio di indice l'uscente sfuma in `Durations.short1`, l'entrante entra in `Durations.short3` da scala 0,92 a opacità 1; i rami non visibili sono `Offstage`/`TickerMode` spento e fuori dalla semantica; con `disableAnimations` dissolvenza `Durations.short2`.

- [ ] **Step 1:** test con l'app vera (`TPlannerApp`, database in memoria, come `trip_navigation_test`): toccando "Itinerario" da Oggi, dopo `Durations.short1 / 2` entrambe le pagine sono a schermo con opacità fra 0 e 1; a fine animazione solo Itinerario è visibile e hit-testable. Cambio rapido Oggi → Itinerario → Spese senza eccezioni. Aperta una sottopagina in Itinerario, andata su Spese e ritorno: la sottopagina c'è ancora. Con `disableAnimations: true` niente `Transform.scale`.
- [ ] **Step 2:** falliscono.
- [ ] **Step 3:** implementare.
- [ ] **Step 4:** verdi; suite; analyze.
- [ ] **Step 5:** commit `Schede: dissolvenza M3 (fade through)`.

### Task 3: A — il viaggio nasce dal riquadro

**Files:**
- Create: `lib/app/container_transform.dart`
- Modify: `lib/app/router.dart` (livello `:tripId` / shell con `pageBuilder`), `lib/features/trips/ui/trips_list_screen.dart` (`_openTrip` registra il rettangolo)
- Test: `test/app/container_transform_test.dart`

**Interfaces (produce):**
- `class TransitionOrigin { final Rect rect; final BorderRadius radius; final Color color; }`
- `abstract final class TransitionOrigins { static void set(String key, TransitionOrigin origin); static TransitionOrigin? take(String key); }` — `take` lo consuma (una sola animazione per tocco). Chiave per i viaggi: `'trip:<id>'`.
- `TransitionOrigin originOf(BuildContext context, {required BorderRadius radius, required Color color})` — rettangolo globale del `RenderBox` di `context`.
- `Page<T> containerTransformPage<T>({required LocalKey key, required Widget child, TransitionOrigin? origin})` — `CustomTransitionPage` di `Durations.long2` / `Curves.easeInOutCubicEmphasized`: un riquadro che va da `origin.rect` a tutta la finestra, raggio da `origin.radius` a 0, colore da `origin.color` a `surface`; il contenuto della pagina compare con una dissolvenza nella seconda metà; al ritorno al contrario (verso lo stesso rettangolo, ricordato nella pagina). `origin == null` o `disableAnimations` → dissolvenza `Durations.short2`. Niente gesto dal bordo.

- [ ] **Step 1:** test: con `TransitionOrigins.set('trip:x', …)` e `containerTransformPage`, a metà animazione il riquadro animato ha un rettangolo compreso tra quello d'origine e la finestra e un raggio fra 28 e 0; a fine animazione la pagina occupa la finestra. `take` due volte → la seconda `null`. Senza origine: nessun riquadro, solo `FadeTransition`. `disableAnimations`: solo `FadeTransition`. Dall'app (I miei viaggi, tocco sulla card in evidenza): la pagina del viaggio si apre senza eccezioni; indietro e riapertura immediata; aprire un altro viaggio durante l'animazione.
- [ ] **Step 2:** falliscono.
- [ ] **Step 3:** implementare; card in evidenza (raggio `extraLarge`, `primary`) e righe (raggio `borderRadiusFor`, `ListBlock.colorOf`) registrano l'origine prima di `context.go`.
- [ ] **Step 4:** verdi; suite; analyze.
- [ ] **Step 5:** commit `Aprire un viaggio: la pagina nasce dal riquadro (container transform)`.

### Task 4: D — il modulo nasce dal FAB

**Files:**
- Modify: `lib/app/router.dart` (rotte dei moduli con `pageBuilder`), i sette FAB estesi: `trips_list_screen.dart` (Nuovo viaggio), `expenses_screen.dart`, `itinerary_screen.dart`, `itinerary_day_screen.dart`, `stops_screen.dart`, `checklist_screen.dart`, `documents_screen.dart` (dopo il foglio: parte dal FAB comunque), più il pulsante "Aggiungi" di Oggi solo se è un FAB
- Test: `test/app/fab_transform_test.dart`

**Interfaces:** consuma Task 3. Chiave dell'origine: `'fab:<percorso del modulo>'` (es. `'fab:/trips/new'`), registrata dal FAB con il suo rettangolo, il raggio del tema dei FAB (`Theme.of(context).floatingActionButtonTheme.extendedShape` o `AppShapes.fab`) e `primary`. La rotta del modulo usa `containerTransformPage` con `TransitionOrigins.take('fab:' + uri.path)`: aperto da altro che il FAB non c'è origine → **scorrimento di iOS** (non la dissolvenza: in questo caso la pagina resta come oggi, `CupertinoPage` / `MaterialPage` con `fullscreenDialog` se lo era).

- [ ] **Step 1:** test: toccando "Nuovo viaggio" a metà animazione c'è il riquadro che parte dal rettangolo del FAB; a fine il modulo; chiudendo (X) si torna senza eccezioni. Lo stesso modulo aperto con `appRouter.push('/trips/new')` senza FAB: nessun riquadro animato (pagina normale). Una prova per un modulo dentro un viaggio (Nuova spesa). `disableAnimations`.
- [ ] **Step 2:** falliscono.
- [ ] **Step 3:** implementare per tutti i FAB elencati.
- [ ] **Step 4:** verdi; suite; analyze.
- [ ] **Step 5:** commit `Moduli: si aprono dal pulsante (container transform)`.

### Task 5: Controllo del passato e linee guida

**Files:**
- Create: `docs/superpowers/plans/2026-12-26-dettagli-controllo.md` (l'elenco)
- Modify: `docs/design/linee-guida.md` (nuova sezione "Regola dei dettagli" in §1 Principi o §6; §7b con A, C, D, "Riduci movimento" e la frase sul passaggio di iOS aggiornata; §9 con i file nuovi), `CLAUDE.md` (Aspetto: rimando alla regola), file con difetti piccoli
- Test: un test per ogni difetto piccolo corretto che si può provare (forma, clip, colore)

- [ ] **Step 1:** giro di tutte le schermate (codice e simulatore): I miei viaggi, Account, schermata iniziale, Oggi, Itinerario (giorni, giorno, voce, tappe, mappa), Checklist (righe, sezioni, barra con Annulla), Spese (elenco, modulo, scontrino), Documenti (elenco, modulo, visualizzatore), Altro, Impostazioni, moduli, dialoghi, fogli, messaggi in basso. Per ognuna: cosa si muove, cosa compare sotto, angoli, clip, residui di colore. Ogni difetto nel file dell'elenco con schermata, file:riga e "piccolo" o "grande".
- [ ] **Step 2:** per i piccoli: test che fallisce (dove provabile), correzione, verde.
- [ ] **Step 3:** linee guida e CLAUDE.md.
- [ ] **Step 4:** suite; analyze.
- [ ] **Step 5:** commit `Regola dei dettagli: controllo delle schermate e linee guida`; i difetti grandi vanno a Davide nel messaggio finale.
