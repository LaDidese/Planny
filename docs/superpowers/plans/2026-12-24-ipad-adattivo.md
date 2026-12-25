# iPad: layout adattivo — piano di lavoro

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Su finestre larghe almeno 600 px la barra in basso del viaggio diventa una `NavigationRail` M3. Ogni schermata, tranne le tre a tutto schermo, tiene il contenuto largo al massimo 840 px. Su iPhone non cambia niente.

**Architecture:** Un file di layout (`lib/core/widgets/content_width.dart`) contiene le due costanti (600 e 840) e due strumenti:
- `ContentWidth`, che limita e centra un widget che non scorre;
- `ContentInsets`, che dà a un elenco che scorre i margini laterali in più per centrare il contenuto. L'area che scorre resta larga quanto lo spazio disponibile.

`TripShell` sceglie barra in basso o barra laterale con `AppLayout.isWide`. Le schermate usano i due strumenti.

**Tech Stack:** Flutter 3.50, `package:material_ui/material_ui.dart` (`NavigationRail`), go_router, Riverpod, flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-24-ipad-adattivo-design.md`

## Global Constraints

- iPhone: niente cambia. Tutti i test che già esistono passano senza essere modificati.
- Soglia della finestra "media" di M3: **600** px logici di larghezza (`>= 600` = largo).
- Larghezza massima del contenuto: **840** px logici, margini laterali già esistenti compresi.
- Il limite si misura sullo spazio a disposizione della schermata (con la barra laterale è lo schermo meno la barra), non sulla larghezza dello schermo.
- Restano a tutto schermo e non si toccano: `TripMapScreen`, `MapPickerScreen`, `DocumentViewerScreen`.
- Lo scorrimento funziona anche toccando i lati vuoti: i margini vanno nel `padding` dell'elenco, e l'elenco non va avvolto in un widget che lo restringe.
- Il pulsante principale (FAB) resta nello `Scaffold` di ogni schermata, in basso a destra.
- Barra laterale: `NavigationRail` di material_ui, `labelType: NavigationRailLabelType.all`, sfondo `surfaceContainer`, indicatore di default (`secondaryContainer`). Ha le stesse cinque destinazioni, icone ed etichette della barra in basso, e ogni destinazione ha l'etichetta letta da VoiceOver.
- Nessun pacchetto nuovo. Testi solo in `lib/l10n/app_it.arb` (qui non ne servono di nuovi).
- Prima di ogni commit: `dart format .` e `flutter analyze` senza problemi, e `flutter test` tutto verde.
- Commit in italiano, che finiscono con `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Misure di prova nei test: iPad `Size(1024, 1366)` e iPad mini `Size(744, 1133)`, con `devicePixelRatio = 1`. Telefono stretto `Size(375, 667)`.

## Review Focus

1. **Rotazione dell'iPad o finestra affiancata che passa i 600 px:** la scheda attiva e la posizione nell'elenco restano dove sono, e cambia solo la barra. C'è un test in Task 2.
2. **Scorrere toccando il margine vuoto** a sinistra della colonna: l'elenco scorre. C'è un test in Task 3 (I miei viaggi) e in Task 4 (Itinerario).
3. **Testo grande 1,5× su iPad:** nessun errore di layout nella barra laterale. C'è un test in Task 2.
4. **Barra degli strumenti fuori dall'elenco** (Itinerario, frecce del giorno, intestazione di Oggi): deve allinearsi alla stessa colonna da 840 dell'elenco, non restare a tutta larghezza. C'è un test in Task 4.
5. **Tema scuro su iPad:** i lati vuoti hanno lo stesso colore di sfondo della schermata, senza bande di colore diverso. È coperto dal fatto che `ContentWidth` e `ContentInsets` non disegnano sfondi. C'è un test in Task 1.

---

### Task 1: Costanti di layout, `ContentWidth` e `ContentInsets`

**Files:**
- Create: `lib/core/widgets/content_width.dart`
- Test: `test/core/widgets/content_width_test.dart`
- Modify: `docs/design/linee-guida.md` (§1 punto 5: sostituisci "Per ora è rimandato." con la regola nuova, poi aggiungi una riga in §9 "Dove sta nel codice")

**Interfaces:**
- Produces:
  - `abstract final class AppLayout { static const double mediumWidth = 600; static const double maxContentWidth = 840; static bool isWide(BuildContext context); static double sideInset(double availableWidth); }`
    - `isWide` è vero quando `MediaQuery.sizeOf(context).width >= 600`;
    - `sideInset(w)` vale `max(0, (w - 840) / 2)`.
  - `class ContentWidth extends StatelessWidget { const ContentWidth({super.key, required this.child}); }`: in alto e al centro, largo `min(spazio disponibile, 840)`, senza sfondo.
  - `class ContentInsets extends StatelessWidget { const ContentInsets({super.key, required this.builder}); final Widget Function(BuildContext context, double side) builder; }`: misura lo spazio con `LayoutBuilder` e passa `side = AppLayout.sideInset(constraints.maxWidth)`. Chi lo usa aggiunge `side` a sinistra e a destra del `padding` che ha già.

- [ ] **Step 1: Write the failing tests** in `test/core/widgets/content_width_test.dart`
  - `sideInset`: `AppLayout.sideInset(390) == 0`, `sideInset(840) == 0`, `sideInset(1024) == 92`, `sideInset(944) == 52`.
  - `isWide` con `tester.view.physicalSize` e `devicePixelRatio = 1`: `599` → false, `600` → true, `744` → true.
  - `ContentWidth` in una finestra da 1024: il figlio (`SizedBox.expand` con una chiave) è largo 840 e ha `left == 92`. In una finestra da 390 è largo 390.
  - `ContentInsets` in una finestra da 1024 passa `side == 92`, e in una da 390 passa `0`.
  - Nessuno sfondo: dentro `ContentWidth` e `ContentInsets` non ci sono `ColoredBox`, `DecoratedBox` né `Material`. Si controlla con `find.descendant(of: find.byType(ContentWidth), matching: find.byType(ColoredBox))` → `findsNothing`.

- [ ] **Step 2: Run the tests and check they fail**
  Run: `flutter test test/core/widgets/content_width_test.dart`
  Expected: FAIL, perché `content_width.dart` non esiste.

- [ ] **Step 3: Implement `lib/core/widgets/content_width.dart`** with the Interfaces above. `ContentWidth` = `Align(alignment: Alignment.topCenter, child: ConstrainedBox(BoxConstraints(maxWidth: 840), child: SizedBox(width: double.infinity, child: child)))`. Commenti in italiano, come gli altri widget comuni (parallelo con C dove aiuta).

- [ ] **Step 4: Run the tests and check they pass**
  Run: `flutter test test/core/widgets/content_width_test.dart`
  Expected: PASS.

- [ ] **Step 5: Update the guidelines and commit**
  Il punto 5 di §1 diventa:
  > iPhone solo in verticale; su iPad e nelle finestre larghe almeno 600 px, dentro un viaggio c'è la barra laterale (`NavigationRail`), e ogni schermata tiene il contenuto largo al massimo 840 px (`ContentWidth` per ciò che non scorre, `ContentInsets` per gli elenchi). Restano a tutto schermo la mappa del viaggio, "Scegli sulla mappa" e il visualizzatore di documenti.

  Aggiungi in §9 la riga `lib/core/widgets/content_width.dart — AppLayout, ContentWidth, ContentInsets`.
  ```bash
  git add lib/core/widgets/content_width.dart test/core/widgets/content_width_test.dart docs/design/linee-guida.md
  git commit -m "Layout: costanti 600/840, ContentWidth e ContentInsets"
  ```

### Task 2: Barra laterale nella cornice del viaggio

**Files:**
- Modify: `lib/features/trips/ui/trip_shell.dart`
- Test: `test/features/trips/trip_shell_adaptive_test.dart` (nuovo)
- Modify: `docs/design/linee-guida.md` (§6 "Barra in basso": un paragrafo "Su iPad")

**Interfaces:**
- Consumes: `AppLayout.isWide(context)` (Task 1).
- Produces: nessuna interfaccia nuova. Le destinazioni restano una lista sola, usata sia da `AppNavigationBar` sia dalla `NavigationRail`, così non sono scritte due volte.

- [ ] **Step 1: Write the failing tests.** Prepara l'app come `test/app/trip_navigation_test.dart`: `TPlannerApp` in `ProviderScope` con un db in memoria, un viaggio con una tappa, `appRouter.go('/trips/$id/itinerary')`, e lo stesso `_settle`.
  - `iPad 1024×1366: barra laterale e niente barra in basso`:
    - `find.byType(NavigationRail)` → `findsOneWidget` e `find.byType(AppNavigationBar)` → `findsNothing`;
    - la rail ha `selectedIndex == 1`, `labelType == NavigationRailLabelType.all` e 5 destinazioni;
    - `find.text('Checklist')` dentro la rail: toccarla porta alla Checklist (`find.text('Preparazione viaggio')` → `findsOneWidget`).
  - `iPad mini 744×1133: barra laterale` → `findsOneWidget`.
  - `telefono 375×667: barra in basso come prima`: `AppNavigationBar` → `findsOneWidget` e `NavigationRail` → `findsNothing`.
  - `da largo a stretto la scheda resta la stessa`:
    - parti da 1024 su Checklist e porta la finestra a 375, poi `_settle`;
    - `AppNavigationBar` ha `selectedIndex == 2`;
    - `find.text('Preparazione viaggio')` c'è ancora.
  - `testo 1,5× su iPad: nessun errore`: con `textScaleFactorTestValue = 1.5` → `tester.takeException()` è null.

- [ ] **Step 2: Run the tests and check they fail**
  Run: `flutter test test/features/trips/trip_shell_adaptive_test.dart`
  Expected: FAIL, perché nell'albero non c'è `NavigationRail`.

- [ ] **Step 3: Implement in `trip_shell.dart`**
  - Se `AppLayout.isWide(context)`:
    - `body: Row(children: [NavigationRail(...), Expanded(child: navigationShell)])`, con `bottomNavigationBar: null`;
    - `NavigationRail` con `backgroundColor: colors.surfaceContainer`, `labelType: all`, `selectedIndex: navigationShell.currentIndex`;
    - `onDestinationSelected` uguale a quello della barra in basso (`context.go('/trips/$tripId/${tripTabPaths[i]}')`);
    - le destinazioni sono `NavigationRailDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon ?? d.icon), label: Text(d.label))`, ricavate dalla stessa lista di `AppNavigationDestination`;
    - la rail sta dentro `SafeArea(right: false)`, così su iPad in orizzontale non finisce sotto l'angolo arrotondato.
  - Altrimenti resta tutto com'è oggi.

- [ ] **Step 4: Run the tests and check they pass**
  Run: `flutter test test/features/trips/trip_shell_adaptive_test.dart && flutter test`
  Expected: PASS, con tutti i test vecchi ancora verdi.

- [ ] **Step 5: Update the guidelines and commit**
  Aggiungi in §6, sotto "Barra in basso":
  > Su iPad (finestra ≥ 600 px) la barra in basso diventa una `NavigationRail` M3 a sinistra, con sfondo `surfaceContainer`, etichette sempre visibili e l'indicatore `secondaryContainer` di M3. Ha le stesse destinazioni, perché la lista è una sola.
  ```bash
  git add lib/features/trips/ui/trip_shell.dart test/features/trips/trip_shell_adaptive_test.dart docs/design/linee-guida.md
  git commit -m "iPad: barra laterale M3 al posto della barra in basso da 600 px"
  ```

### Task 3: I miei viaggi e moduli a 840 px

**Files:**
- Modify:
  - `lib/features/trips/ui/trips_list_screen.dart`;
  - `lib/features/trips/ui/trip_form_screen.dart`;
  - `lib/features/itinerary/ui/item_form_screen.dart`;
  - `lib/features/itinerary/ui/stop_form_screen.dart`;
  - `lib/features/checklist/ui/checklist_item_form_screen.dart`;
  - `lib/features/documents/ui/document_form_screen.dart`.
- Test: `test/app/wide_layout_test.dart` (nuovo; Task 4 lo allarga)

**Interfaces:**
- Consumes: `ContentInsets`, `ContentWidth`, `AppLayout.maxContentWidth` (Task 1).

- [ ] **Step 1: Write the failing tests** in `test/app/wide_layout_test.dart`, a 1024×1366, con l'app vera come in Task 2 e due viaggi (uno in arrivo, uno passato).
  - `I miei viaggi: card larghe al massimo 840 e centrate`: per la card in evidenza (`find.text(<titolo>)` → `ancestor` di tipo `Card` o del contenitore della card) vale `rect.width <= 840` e `rect.center.dx` ≈ 512 (±1).
  - `I miei viaggi: si scorre anche dal margine vuoto`: con abbastanza viaggi da superare l'altezza, `tester.dragFrom(const Offset(30, 900), const Offset(0, -400))` sposta il primo titolo verso l'alto.
  - `Nuovo viaggio: campi larghi al massimo 840`: `appRouter.go('/trips/new')` → il primo `TextField` ha `rect.width <= 840` e `center.dx` ≈ 512.
  - `telefono 375×667: I miei viaggi come prima`: la card in evidenza ha `left == AppSpacing.block`, cioè 12.

- [ ] **Step 2: Run the tests and check they fail**
  Run: `flutter test test/app/wide_layout_test.dart`
  Expected: FAIL, perché la card è larga 1000.

- [ ] **Step 3: Implement.** In ogni file avvolgi lo scrollable principale in `ContentInsets(builder: (context, side) => ...)` e aggiungi `side` a sinistra e a destra del `padding` che già c'è:
  - in `trips_list_screen.dart` è lo `SliverPadding` e gli altri margini delle sezioni nel `CustomScrollView`, compreso lo stato vuoto;
  - nei moduli è il `ListView(padding: const EdgeInsets.all(16))`.

  Non avvolgere mai lo scrollable in `ContentWidth`, altrimenti lo scorrimento sui lati smette di funzionare.

- [ ] **Step 4: Run the tests and check they pass**
  Run: `flutter test test/app/wide_layout_test.dart && flutter test`
  Expected: PASS, con tutti i test vecchi ancora verdi.

- [ ] **Step 5: Commit**
  ```bash
  git add lib/features test/app/wide_layout_test.dart
  git commit -m "iPad: I miei viaggi e moduli con il contenuto a 840 px"
  ```

### Task 4: Schede del viaggio e sottopagine a 840 px

**Files:**
- Modify:
  - `lib/features/today/ui/today_screen.dart`;
  - `lib/features/itinerary/ui/itinerary_screen.dart` (elenco e `_Toolbar`);
  - `lib/features/itinerary/ui/itinerary_day_screen.dart` (le pagine del `PageView` e la riga delle frecce in basso);
  - `lib/features/itinerary/ui/stops_screen.dart`;
  - `lib/features/checklist/ui/checklist_screen.dart`;
  - `lib/features/trips/ui/trip_more_screen.dart`;
  - `lib/features/documents/ui/documents_screen.dart`;
  - `lib/features/expenses/ui/expenses_screen.dart`.
- Test: `test/app/wide_layout_test.dart` (allargato)

**Interfaces:**
- Consumes: `ContentInsets`, `ContentWidth` (Task 1) e la barra laterale (Task 2). Con la rail, lo spazio della schermata è lo schermo meno la rail: per questo i centri attesi si calcolano dal rettangolo dello `Scaffold` interno, non dallo schermo.

- [ ] **Step 1: Write the failing tests** (1024×1366, viaggio con una tappa e due voci in Itinerario). Prima calcola `area = tester.getRect(find.byType(NavigationRail))`; lo spazio va da `area.right` a 1024, e `centerX = (area.right + 1024) / 2`.
  - `Itinerario: card del giorno e barra degli strumenti nella stessa colonna`:
    - il `DayCard` di "Giorno 1" ha `width <= 840` e `center.dx` ≈ `centerX` (±1);
    - il pulsante "Vai a oggi", oppure la prima icona della barra, ha `left >=` la `left` del `DayCard` − 12.
  - `Itinerario: si scorre dal margine vuoto`: `dragFrom(Offset(area.right + 20, 900), Offset(0, -300))` sposta "Giorno 1" verso l'alto, se l'elenco supera l'altezza. Altrimenti il test crea abbastanza giorni (viaggio di 14 giorni).
  - `Oggi, Checklist, Tappe, Altro, Documenti, Spese e il giorno: contenuto ≤ 840 e centrato`: per ognuna vai alla rotta e controlla il titolo grande (`PageTitle`) o il primo blocco di lista. Deve avere `width <= 840` e stare dentro `[centerX - 420, centerX + 420]`.
  - `Mappa del viaggio resta a tutto schermo`: dall'Itinerario tocca il mappamondo, poi la mappa occupa da `area.right` a 1024. Se la mappa nativa non si può costruire nei test, controlla lo `Scaffold` di `TripMapScreen`, come fanno già i test della mappa.
  - `telefono 375×667: Itinerario come prima`: il `DayCard` ha `left == 12`.

- [ ] **Step 2: Run the tests and check they fail**
  Run: `flutter test test/app/wide_layout_test.dart`
  Expected: FAIL nei test nuovi.

- [ ] **Step 3: Implement.**
  - Gli elenchi che scorrono usano `ContentInsets`, come in Task 3.
  - Ciò che non scorre usa `ContentWidth`:
    - `_Toolbar` dell'Itinerario;
    - la riga delle frecce del giorno;
    - l'intestazione di Oggi che sta fuori dall'elenco;
    - la `Column` di Spese.
  - Nel `PageView` del giorno ogni pagina usa `ContentInsets`. Il `PageView` resta a tutta larghezza, così lo scorrimento tra i giorni funziona anche dai lati.
  - Non toccare `TripMapScreen`, `MapPickerScreen` e `DocumentViewerScreen`.

- [ ] **Step 4: Run the tests and check they pass**
  Run: `dart format . && flutter analyze && flutter test`
  Expected: `No issues found!` e `All tests passed!`.

- [ ] **Step 5: Commit**
  ```bash
  git add lib/features test/app/wide_layout_test.dart
  git commit -m "iPad: schede del viaggio e sottopagine con il contenuto a 840 px"
  ```

### Task 5: Prova sul simulatore iPad

- [ ] **Step 1:** Avvia il simulatore iPad Pro 13" (M5) (`8FCCEDC4-984F-4087-8ADC-5FF997C011BF`). Esegui `flutter build ios --simulator --debug`, poi `flutter run -d <id> --use-application-binary build/ios/iphonesimulator/Runner.app`.
- [ ] **Step 2:** Fai gli screenshot con `xcrun simctl io <id> screenshot` di:
  - I miei viaggi;
  - Itinerario;
  - Checklist;
  - un modulo.

  Ognuno in verticale, e almeno Itinerario anche in orizzontale e in tema scuro (`xcrun simctl ui <id> appearance dark`).
- [ ] **Step 3:** Controlla che la barra laterale e la colonna centrata si vedano davvero. Poi controlla l'iPhone 18 Pro: deve essere identico a prima.
