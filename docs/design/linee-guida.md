# TPlanner — Linee guida di design

Ricavate dal mock Material 3 Expressive, variante **B**
(https://claude.ai/artifact/S5V912ihuqE98Vvg31Lvx8, righe "B · …"; specifica in
`docs/superpowers/specs/2026-12-13-restyling-m3-expressive-design.md`). Valgono
per ogni nuova schermata. Quando il codice e queste linee guida non coincidono, si sistema il
codice o si aggiorna questo file, mai "a occhio" in una sola schermata.

## 1. Principi

1. **Prima e durante.** Ogni schermata deve servire sia a chi prepara il viaggio
   sia a chi lo sta vivendo con il telefono in una mano. Durante il viaggio conta
   quello che succede *adesso*: va in alto, è grande e si raggiunge con un tocco.
2. **Calma e leggibile.** Sfondi chiari, un solo colore d'accento (blu petrolio),
   niente sfumature né decorazioni. Il colore indica una gerarchia, non decora.
3. **Generica.** Niente riferimenti a un viaggio o a un paese specifico in testi,
   icone o colori.
4. **Un'azione principale per schermata.** È il FAB esteso ("Nuovo viaggio",
   "Nuova voce", "Nuova tappa", "Nuova spesa"). Le altre azioni sono pulsanti di
   testo o icone.
5. **iPhone solo in verticale; iPad adattivo.** Su iPhone l'app non gira
   (`ios/Runner/Info.plist`). Su iPad e nelle finestre larghe almeno 600 px
   (`AppLayout.mediumWidth`) dentro un viaggio c'è la barra laterale
   (`NavigationRail`), e ogni schermata tiene il contenuto largo al massimo
   840 px (`AppLayout.maxContentWidth`): `ContentWidth` per ciò che non
   scorre, `ContentInsets` per gli elenchi (i margini vanno nel `padding`
   dell'elenco, così si scorre anche dai lati). Restano a tutto schermo la
   mappa del viaggio, "Scegli sulla mappa" e il visualizzatore di documenti.
6. **Regola dei dettagli** (decisa da Davide il 26/12/2026, vale per ciò che
   c'è e per ciò che si farà): *ciò che si muove si muove intero, e ciò che
   compare sotto o intorno ha la stessa forma*. Stessi angoli, nessun residuo
   di un altro colore, niente spigoli dove l'elemento è arrotondato. In
   pratica:
   - una riga che scorre (`Swipeable`) muove tutto il suo riquadro, sfondo
     compreso; sotto, il colore dell'azione ha gli angoli della riga;
   - una copia che si trascina ha gli angoli della riga da cui nasce;
   - ciò che ha angoli tondi ritaglia il contenuto (`clipBehavior:
     Clip.antiAlias`, `ClipRRect`): l'onda del tocco, le immagini e le mappe
     non escono dagli angoli;
   - una pagina che nasce da un riquadro parte dai suoi angoli e dal suo
     colore (§7b).

## 2. Colore

Tutti i colori si prendono dal `ColorScheme` di Material 3, generato dal seme
`#2E6B8A` (blu petrolio) in `lib/app/theme.dart`. **Mai colori esadecimali nei
widget**: si usa il ruolo, così il tema scuro funziona da solo. Il colore pieno
(`primary`) è per ciò che conta *adesso*.

| Uso | Ruolo M3 |
|---|---|
| Sfondo pagina | `surface` |
| Elementi dei blocchi di lista, card del giorno | `surfaceContainerLowest` (in scuro `surfaceContainer`, vedi sotto) |
| Card del radar, barra in basso, pulsante indietro | `surfaceContainer` |
| Campi dei moduli, segmenti non scelti | `surfaceContainerHigh` |
| **Adesso**, viaggio in evidenza, FAB, scheda attiva, segmento scelto | `primary` / `onPrimary` |
| Giorno di oggi (Itinerario), chip "ADESSO" e "Fra N giorni", pulsanti sulla card Adesso | `primaryContainer` / `onPrimaryContainer` |
| Riquadro data e orario, pulsante del biglietto, contatore "3/8", tappa, gruppo di azioni | `secondaryContainer` / `onSecondaryContainer` |
| Icona di viaggio e di documento | `tertiaryContainer` / `onTertiaryContainer` |
| Testo secondario (luogo, date), icone delle schede non attive | `onSurfaceVariant` |
| In ritardo, Elimina | `error` (sempre con un'icona o un testo, mai solo il colore) |

**Tema scuro.** Stessi ruoli, con un'eccezione: in scuro
`surfaceContainerLowest` è più scuro dello sfondo e i blocchi non si
staccherebbero, quindi blocchi di lista e card del giorno usano
`surfaceContainer`. La scelta sta in `ListBlock.colorOf(context)`: le
schermate usano quello, mai il ruolo direttamente.

## 3. Tipografia

Font **Roboto Flex**, incluso nell'app (`assets/fonts/RobotoFlex.ttf`, licenza
OFL in `assets/fonts/OFL.txt`; nessun pacchetto, funziona offline). È un font
variabile: un solo file con tutti i pesi; `FontWeight.w600`/`w700` bastano, il
motore li traduce nell'asse del peso. Si usa la scala di M3
(`Theme.of(context).textTheme`) con pesi più decisi, senza dimensioni scritte a
mano nelle schermate.

| Elemento | Stile |
|---|---|
| Titolo grande della pagina ("Kyoto", "Checklist", "I miei viaggi") | `displaySmall`: 36/44, peso 700 → widget `PageTitle` |
| Intestazione di sezione ("Dopo", "Da fare oggi", "Preparazione viaggio") | `titleMedium` (16/24), peso 700, `onSurface` → widget `SectionHeader` |
| Titolo nella barra in alto | `titleLarge` (peso 700) |
| Nome del viaggio nella barra in alto (dentro un viaggio) | `titleMedium` (16, peso 600), `onSurfaceVariant` |
| Titolo di una riga | `titleMedium` (16, peso 600); è già il titolo dei `ListTile` |
| Testo secondario (luogo, date) | `bodyMedium` (14), `onSurfaceVariant` |
| Etichette di pulsanti e chip | `labelLarge` (14, peso 600), anche nei gruppi di pulsanti; nelle etichette a pillola (`PillLabel`) `labelMedium` (12/16) peso 700, perché la card Adesso deve stare su un iPhone SE |
| Orari e importi | come gli altri, con **cifre tabulari** (`FontFeature.tabularFigures()`), così si allineano in colonna |

Pesi del tema: display e headline 700, `titleLarge` 700, `titleMedium` e
`titleSmall` 600, label 600, body 400.

## 4. Forme e spazi

- **Griglia da 4 px.** Margini laterali della pagina: 16; dei blocchi di lista
  12 (`AppSpacing.block`). Spazio tra card: 12. Spazio tra campi di un modulo:
  24 (16 tra campo e testo d'aiuto).
- **Raggi degli angoli** (`AppShapes` in `theme.dart`):
  - 28 (`extraLarge`): card grandi (radar, Adesso, viaggio in evidenza,
    tappa), finestre di dialogo, fogli dal basso e barra con Annulla (questi
    ultimi dal tema);
  - 20 (`dayCard`, large-increased di M3): card del giorno (Itinerario);
  - 20/4 (`listOuter`/`listInner`) e 2 px di stacco (`listGap`): blocchi di
    lista, 20 sul lato esterno del primo e dell'ultimo elemento, 4 dentro;
  - 24/8 (`groupOuter`/`groupInner`): gruppo di pulsanti uniti;
  - 20 (`fab`): FAB esteso, alto 64 (dal tema);
  - 20 (`inset`): contenuto dentro una card grande (mappa del radar);
  - 16 (`squareButton`): pulsante quadrato-arrotondato da 56 (▶/⏸ del radar);
  - 16 (`field`): campi dei moduli (dal tema);
  - 12 (`medium`): riquadro data, orario in un riquadro, icone in
    un quadrato;
  - **pillola** (tutto tondo, `StadiumBorder`): pulsanti, chip, campi di
    ricerca, scheda attiva della barra in basso.
- **Righe degli elenchi:** almeno 56 px di altezza; 64–72 se hanno due righe di
  testo.
- **Area di tocco** di ogni elemento cliccabile: almeno 48×48 px (minimo iOS 44).
- Il contenuto che scorre lascia **96 px liberi in fondo**, così il FAB non copre
  l'ultima riga.
- A 320 px di larghezza con il testo grande (1,5×) niente deve uscire dallo
  schermo: i testi vanno a capo o si accorciano con "…".

## 5. Icone

- Icone Material **contornate** (`*_outlined`) di norma. La versione piena solo
  per la scheda attiva della barra in basso.
- Dimensioni: 24 nelle barre (22 nella pillola della scheda attiva), 20 nelle
  righe degli elenchi e nei gruppi di pulsanti, 18 dentro i pulsanti piccoli.
- Ogni tipo di voce ha la sua icona (`itemKindIcon`): attività → `local_activity`,
  trasporto → `directions_transit`, pernottamento → `hotel`.
- Il biglietto è sempre `confirmation_number_outlined`; i documenti allegati a
  una voce della checklist sono `attach_file` (graffetta).
- I pulsanti a icona usano lo stile **M3 Expressive** di `material_ui`
  (`StyleVariant.material3Expressive` nel tema): tondi, con la forma che cambia
  alla pressione.
- Niente emoji nell'interfaccia.

## 6. Componenti

### Componenti comuni (`lib/core/widgets/`)
Le schermate non ripetono colori, raggi o stili: usano questi widget, costruiti
sopra i componenti Material.

| Widget | Cosa fa |
|---|---|
| `ListBlock(children: [...])` | Blocco di lista: raggi 20/4 (`AppShapes.listOuter` / `listInner`), 2 px di stacco, colore `ListBlock.colorOf`. Per liste "pigre" o riordinabili `ListBlockItem(index:, count:, child:)` |
| `ActionButtonGroup(actions: [ButtonGroupAction(...)])` | Pulsanti uniti con azioni ("Biglietto \| Indicazioni"), tonali o con i colori passati |
| `ChoiceButtonGroup<T>(choices:, selected:, onChanged:)` | Pulsanti uniti a scelta singola, al posto del `SegmentedButton`; per VoiceOver quello scelto è "selezionato" |
| `PageTitle('Checklist')` | Titolo grande della pagina, sotto la barra, scorre con il contenuto |
| `SectionHeader('Dopo', trailing: ...)` | Intestazione di sezione `titleMedium` (16/24), peso 700; il testo parte a 20 dal bordo come `PageTitle` (`SectionHeader.inset`). **Dentro un genitore con `AppSpacing.block` ai lati** si usa `SectionHeader.inBlock(...)` (un `padding` a mano parte da `SectionHeader.blockStart`, 8) |
| `PillLabel('Fra 17 giorni', background:, foreground:)` | Etichetta a pillola alta 20: `labelMedium` peso 700, cifre tabulari, 10 ai lati e 2 sopra e sotto, una riga. Stato del viaggio in evidenza, "ADESSO · 10:00", contatore "3/8" |
| `IconSquare(icon, background:, foreground:)` | Icona in un quadrato da 48, raggio 12 (`AppShapes.medium`): viaggi nell'elenco, documenti (`DocumentIconSquare`) |
| `AppTheme.datePickerBuilder` | Da passare come `builder:` a ogni `showDatePicker` / `showDateRangePicker`: i campi da tastiera hanno il bordo (con i campi pieni del tema sparirebbero nella finestra) |
| `AppNavigationBar` | Barra in basso (sotto) |
| `RoundBackButton()` / `RoundBackButton.close()` | Indietro tondo 48 px su `surfaceContainer`; la X dei moduli |
| `Swipeable(key:, start:, end:, ...)` | Riga che si fa scorrere (`SwipeAction`: colore, icona). Dentro un `ListBlockItem` scorre un riquadro con il colore e gli angoli del blocco; fuori (card) usa `borderRadius` |

Spunte: la **`Checkbox` quadrata di Material**, non cerchi disegnati a mano.

### Barra in alto (dentro un viaggio)
Pulsante indietro tondo (`RoundBackButton`, riporta a I miei viaggi; c'è
negli stessi casi della freccia automatica di `AppBar`) e **nome del
viaggio** piccolo (`titleMedium`, `onSurfaceVariant`) con sotto la
destinazione (`bodySmall`, `onSurfaceVariant`); è in `trip_shell.dart`
(`_TripTitle`). Unica eccezione: su Oggi, quando il titolo grande è già il
nome del viaggio (nessuna tappa da mostrare oggi: viaggio senza tappe o
giorno senza tappa), la barra non lo ripete. Le pagine aperte sopra il viaggio (dettaglio del giorno,
tappe) hanno lo stesso indietro tondo; mappa, "Scegli sulla mappa" e moduli
la X tonda (`RoundBackButton.close`). Il **titolo grande** (`PageTitle`) sta solo sulle pagine
principali (I miei viaggi, Oggi, Checklist, Altro, Documenti); Itinerario,
dettaglio del giorno, tappe, mappa, visualizzatore e moduli tengono la barra
normale. Nessuna ombra: quando il contenuto scorre sotto, la barra prende il
colore `surfaceContainer` (comportamento predefinito di M3).

### Barra in basso
`AppNavigationBar` (in `trip_shell.dart`) con cinque schede: Oggi · Itinerario ·
Checklist · Spese · Altro. Sfondo `surfaceContainer`, alta 72. La scheda attiva
è una **pillola `primary`** alta 48, più larga, con icona piena ed etichetta
affiancate (`labelLarge`, 14, peso 700); le altre hanno l'icona contornata e sotto
un'etichetta piccola (`labelMedium`, 12, peso 600, `onSurfaceVariant`). Cambiando scheda la
**pillola scivola** dalla vecchia alla nuova (`Durations.medium4`,
`Curves.easeInOutCubicEmphasized`), le larghezze delle schede cambiano insieme e icona ed
etichetta passano da sotto ad accanto con una dissolvenza (la vecchia nella prima metà, la
nuova nella seconda); con "Riduci movimento" cambia subito. Con il testo grande le
etichette si rimpiccioliscono invece di uscire. Per VoiceOver ogni scheda è un
pulsante, quella attiva è "selezionata". È un widget nostro perché
`NavigationBar` non permette l'etichetta accanto all'icona.

**Su iPad** (finestra ≥ 600 px, `AppLayout.isWide`) la barra in basso diventa
una **`NavigationRail` M3** a sinistra (`TripRail` in `trip_shell.dart`):
sfondo `surfaceContainer`, etichette sempre visibili sotto l'icona e
l'indicatore `secondaryContainer` di M3 per la scheda attiva. Le schede sono le
stesse, perché la lista è una sola. Girando l'iPad o affiancando un'altra app
resta aperta la stessa scheda, nello stesso punto.

### FAB
Sempre **esteso** (icona + testo), `primary`, raggio 20, alto 64, in basso a
destra, 16 px sopra la barra in basso. Tutto dal tema: basta
`FloatingActionButton.extended`.

**Ogni `Scaffold` con un FAB** imposta anche
`floatingActionButtonLocation: AppLayout.fabLocation`: su iPad il pulsante
sta in basso a destra **dentro la colonna da 840**, non nell'angolo dello
schermo (su telefono è identico a `endFloat`).

### Messaggio in basso (SnackBar)
Galleggiante, raggio 28, dal tema. Su iPad è largo al massimo **672 px**
(`AppLayout.maxSnackBarWidth`, impostato una volta sola in `app.dart`), così
non copre la barra laterale.

### Fondo delle pagine
Una scheda del viaggio che scorre e mette il proprio `padding` in fondo aggiunge
`MediaQuery.paddingOf(context).bottom`: su iPad non c'è la barra in basso a
tenere lo spazio della linea di Home (su iPhone quel valore vale 0).

### Moduli
- Si aprono a tutto schermo, con la **X** a sinistra (`RoundBackButton.close`,
  chiudi senza salvare), il titolo e **"Salva"** a destra nella barra.
- Campi **pieni senza bordo** (`surfaceContainerHigh`, raggio 16, dal tema),
  con l'etichetta sempre presente; con il fuoco compare un bordo `primary`.
- Le scelte (es. tipo di voce: Attività | Trasporto | Pernottamento) sono un
  `ChoiceButtonGroup`, senza icone (a 320 px con il testo grande le
  etichette hanno più spazio); sopra, l'etichetta "Tipo" in `labelLarge`
  `onSurfaceVariant`.
- I campi che aprono un selettore (data, orario, date della tappa) sono un
  `InputDecorator` dentro un `InkWell` con lo stesso raggio del campo
  (`AppShapes.field`).
- Il campo opzionale ha una **X** per svuotarlo (es. orario).
- In fondo c'è un `FilledButton` "Salva" a tutta larghezza alto 48 e, se si sta
  modificando, un `TextButton` "Elimina" in `error`. Prima di eliminare si chiede
  conferma con un `AlertDialog`.
- Nel modulo di una voce già salvata, prima di "Salva", la sezione **Documenti**:
  etichetta `labelLarge`, una riga per documento collegato (icona del tipo nel quadrato,
  titolo; tocco → visualizzatore; a destra `IconButton` "Scollega" con
  `link_off`), le righe in un `ListBlock` con l'icona del tipo nel quadrato
  `tertiaryContainer` come in Altro → Documenti, l'etichetta in `onSurfaceVariant` e il `TextButton` "Allega documento" con la graffetta, che apre il
  foglio "Da File" / "Da Foto" / "Già nel viaggio". Collegare e scollegare valgono
  subito, senza "Salva". Nel modulo di una voce nuova la sezione non c'è.

### Le schermate
Le sezioni qui sotto descrivono il comportamento di ogni schermata. L'aspetto
(barra in alto compresa) passa alla variante B schermata per schermata (passi
del restyling): dove una
sezione nomina card con bordo, cerchi da spuntare, `SegmentedButton` o raggi
diversi da §4, vale la variante B (§2–§6 sopra e la specifica del restyling).

### Pagina iniziale
- Titolo grande "I miei viaggi" (`PageTitle`) sotto la barra di stato; scorre con
  il contenuto, nessuna barra in alto.
- A destra del titolo **Entra con un codice** (`IconButton`,
  `group_add_outlined`; a elenco vuoto anche `TextButton.icon` sotto la frase).
- I viaggi condivisi hanno il segno di condivisione (`SharedTripStatus`,
  § Membri) sulla card in evidenza e sulle righe. Per chi non è
  l'organizzatore lo scorrimento a sinistra è **Esci dal viaggio** (`logout`,
  sfondo `error`, con conferma) invece di elimina; finché il ruolo non si
  conosce non si scorre a sinistra.
- Se si è stati tolti da un viaggio (o è stato eliminato da un altro), lo
  SnackBar "Non fai più parte di «…»".
- A destra del titolo il pulsante **Account** (`IconButton`, tooltip
  "Account"): senza accesso `account_circle_outlined` da 32; con l'accesso
  l'iniziale del nome in un cerchio `primaryContainer`/`onPrimaryContainer`
  (`AccountInitial`, raggio 16).
- Sezioni **"In arrivo"** (anche i viaggi in corso) e **"Passati"**, con
  `SectionHeader.inBlock` (la lista ha 12 ai lati: il testo resta a 20 come
  il titolo grande).
- Il **primo viaggio in arrivo o in corso** è la **card in evidenza**: `primary`,
  raggio 28, un chip a pillola `primaryContainer` (`PillLabel`) con lo stato
  ("In corso", "Fra 17 giorni", "Domani"), 12 sotto il chip il nome in
  `headlineSmall` (peso 700), poi destinazione, date e durata in `onPrimary`
  (6 tra le righe). Tra la card e il blocco degli altri viaggi 12 (spazio tra
  card).
- Gli altri viaggi stanno in un **`ListBlock`**: riga alta almeno 72, icona in un
  quadrato da 48 px (`IconSquare`, raggio 12, `tertiaryContainer`), nome, "destinazione ·
  date", freccia a destra.
- I viaggi passati usano un quadrato grigio (`surfaceContainerHighest`) e testo
  secondario, in un blocco a parte.
- In fondo, 12 sotto i Passati, il blocco **"Archiviati (N)"**: una riga con
  `archive_outlined` e `expand_more`/`expand_less` in `onSurfaceVariant`,
  chiusa all'inizio; aperta mostra i viaggi archiviati come righe dei Passati
  (dal più recente). Un viaggio archiviato non è mai la card in evidenza né
  fra In arrivo o Passati. C'è solo se c'è almeno un archiviato.
- **Scorrimento come le chat di WhatsApp** su ogni viaggio (righe e card in
  evidenza; con `Swipeable` scorre il riquadro intero e lo sfondo ha gli
  stessi angoli, 20/4 nel blocco e 28 per la card): verso destra
  **archivia** (sfondo `secondary`, icona `archive_outlined` in `onSecondary`;
  negli Archiviati **ripristina**, `unarchive_outlined`), verso sinistra
  **elimina** (sfondo `error`, `delete_outline` in `onError`) dopo il dialogo
  "Eliminare il viaggio?"; con Annulla la riga torna al suo posto. Messaggi
  come in Impostazioni del viaggio ("Viaggio archiviato" con Annulla per 4 s,
  "Viaggio ripristinato", "Viaggio eliminato"). Per VoiceOver le stesse
  azioni sulla riga ("Archivia viaggio" / "Ripristina viaggio", "Elimina
  viaggio").
- Pagina "Altro": `PageTitle` e le voci in un `ListBlock`.

### Schermata iniziale
- Solo alla prima apertura (finché non si sceglie "ospite" o si fa
  l'accesso; uscire dopo non la fa tornare). Senza Firebase non c'è.
- Senza barra in alto; colonna larga al massimo 480, centrata, margine 24.
- Quadrato 72 `primaryContainer` (raggio 28) con `luggage_outlined` 36 in
  `onPrimaryContainer`; nome dell'app in `displaySmall`; due righe
  `bodyLarge` (la seconda in `onSurfaceVariant`).
- Pulsanti larghi alti 48, a 12 l'uno dall'altro: **Accedi** `FilledButton`,
  **Crea account** `FilledButton.tonal`, **Continua come ospite**
  `TextButton`; sotto, in `bodySmall` `onSurfaceVariant`, dove accedere dopo.
- Accedi / Crea account aprono il modulo della pagina Account
  (`RoundBackButton`, `PageTitle` "Account").

### Account
- Pagina dal pulsante in I miei viaggi: `RoundBackButton`, `PageTitle`
  "Account", colonna da 840 su iPad.
- **Senza accesso:** una riga `bodyMedium` `onSurfaceVariant` (a cosa serve
  l'account), poi i campi del modulo (testo a 20 dal bordo come il titolo),
  `FilledButton` largo alto 48 ("Accedi" / "Crea account"), sotto i
  `TextButton` "Password dimenticata?" e "Non hai un account? Registrati" /
  "Hai già un account? Accedi". Errore di Firebase sopra il pulsante in
  `error` (`liveRegion` per VoiceOver); i campi restano compilati. Mentre
  si aspetta, i pulsanti sono spenti.
- **Registrati:** nome (aiuto "Come ti vedranno gli altri"), email, password
  (aiuto "Almeno 8 caratteri").
- **Con l'accesso:** un `ListBlock` con `AccountInitial`, nome ed email; un
  secondo con "Modifica nome" (`edit_outlined`), "Esci" (`logout`) ed
  "Elimina account" (`delete_outline`, testo e icona in `error`). Esci ed
  Elimina chiedono conferma e dicono "I viaggi restano su questo telefono.";
  Elimina vuole la password, con `FilledButton` `error`/`onError`.
- Accedendo con un altro account quando sul telefono ci sono viaggi condivisi,
  prima un `AlertDialog` avvisa che spariranno.
- Senza configurazione di Firebase: solo il messaggio "Account non
  disponibile su questa versione dell'app".

### Impostazioni del viaggio
- Da Altro → "Impostazioni del viaggio" (`settings_outlined`, freccia a
  destra). Pagina con il solo indietro tondo in alto, `PageTitle` e un
  `ListBlock` con tre voci:
  - "Modifica viaggio" (`edit_outlined`, freccia): apre il modulo del viaggio
    già compilato, titolo "Modifica viaggio". Con spese già scritte il menu
    della valuta è disattivato e sotto c'è "Ci sono già delle spese: la valuta
    del viaggio non si può cambiare". Se le nuove date lasciano fuori tappe,
    voci o spese, prima di salvare l'`AlertDialog` "Fuori dalle date"
    ("2 voci, 1 spesa restano salvate ma fuori dalle date del viaggio.") con
    "Annulla" e "Salva" (tutti e due `TextButton`).
  - "Archivia viaggio" (`archive_outlined`): torna a I miei viaggi con lo
    SnackBar "Viaggio archiviato" e l'azione "Annulla". Per un viaggio
    archiviato la voce è "Ripristina viaggio" (`unarchive_outlined`): si resta
    nella pagina, SnackBar "Viaggio ripristinato".
  - "Elimina viaggio" (`delete_outline`, icona e testo in `error`):
    `AlertDialog` "Eliminare il viaggio?" con cosa sparisce ("Si cancellano
    anche 2 voci, 3 spese e 1 documento, con gli scontrini.") e "Non si può
    annullare. Se vuoi solo toglierlo dall'elenco, archivialo."; pulsanti
    "Annulla" (`TextButton`) ed "Elimina" (`FilledButton` `error`/`onError`).
    Confermato: si torna a I miei viaggi, poi SnackBar "Viaggio eliminato".
    In un viaggio condiviso il dialogo aggiunge "Il viaggio sparisce anche per
    gli altri membri.".
- Nei viaggi condivisi chi non è l'organizzatore ha, al posto di "Elimina
  viaggio", **"Esci dal viaggio"** (`logout`, icona e testo in `error`):
  `AlertDialog` "Uscire da «…»?" con "Annulla" (`TextButton`) ed "Esci"
  (`FilledButton` `error`/`onError`). Serve la rete. Finché il ruolo non si
  conosce, "Elimina viaggio" è disattivato.
- **Saldo aperto:** se chi esce ha un saldo diverso da zero nelle spese, sotto
  il testo della conferma (16 di stacco, stesso stile) c'è il saldo a parole,
  come nella card Saldi e con l'importo senza segno: "Devi ancora 30,00 € al
  gruppo" o "Il gruppo ti deve ancora 30,00 €"; con "Togli", "Marco deve ancora
  30,00 € al gruppo" o "Il gruppo deve ancora 30,00 € a Marco". Avvisa
  soltanto: i pulsanti restano attivi. Vale per ogni conferma di uscita (anche
  lo scorrimento in I miei viaggi).

### Condividere e Membri
- In Altro, sopra le impostazioni: **"Condividi viaggio"** (`group_add_outlined`);
  dopo la condivisione **"Membri"** (`group_outlined`, freccia), con
  `SharedTripStatus` come sottotitolo.
- Condividere: senza account SnackBar e pagina Account; senza nome
  l'`AlertDialog` "Come ti chiami?" (`TextField`); poi l'`AlertDialog` di
  conferma con due `TextButton` ("Annulla", "Condividi").
- **Segno di condivisione** (`SharedTripStatus`): icona `group_outlined` da 18
  e una riga `bodyMedium`: "Condiviso", "In attesa di rete", "In pausa: accedi
  per sincronizzare" o "Alcune modifiche non sono state inviate" (in `error`;
  in Altro sotto "Controlla data e ora del telefono"). La riga c'è sempre e
  cambia solo il testo, così niente salta; sulla card `primary` è `onPrimary`.
- **Pagina Membri** (`/trips/:tripId/members`): `RoundBackButton`, `PageTitle`
  "Membri", `ContentInsets`. Sotto il titolo un posto alto 4 sempre riservato
  al `LinearProgressIndicator` delle operazioni in corso.
- **Card del codice**, solo per l'organizzatore: `Card` piatta
  `secondaryContainer`, raggio 28; "Codice di invito" (`labelLarge`), il codice
  in `displaySmall` spaziato, con cifre tabulari (su una riga, si
  rimpicciolisce; VoiceOver lo legge lettera per lettera), "Vale fino al …";
  poi `FilledButton.icon` "Copia" (conferma con SnackBar) e `TextButton`
  "Nuovo codice". Senza codice o scaduto, la frase al posto del codice e senza
  "Copia". Aprendo la pagina il codice si rilegge dal cloud (così è giusto
  anche su un altro telefono dello stesso organizzatore); finché non arriva
  resta quello ricordato sul telefono.
- **Elenco**: `ListBlock` di `ListTile` alte almeno 64, `AccountInitial`, nome,
  sottotitolo "Organizzatore" (che è il primo; gli altri per nome).
  L'organizzatore ha su ogni altro membro l'`IconButton`
  `person_remove_outlined`, con `AlertDialog` e `FilledButton`
  `error`/`onError` (con il saldo aperto, la riga in più di Impostazioni del
  viaggio). Tolto il membro, SnackBar "Hai tolto … Con un nuovo
  codice non potrà rientrare" con l'azione "Nuovo codice" e la crocetta
  (resta finché non si sceglie; uscendo dalla pagina Membri si chiude).
- **Esci dal viaggio** (chi non è l'organizzatore): in fondo alla pagina, un
  `ListBlock` con la stessa riga rossa di Impostazioni del viaggio
  (`LeaveTripTile`, stessa conferma), spenta finché non si sa il ruolo. Sta
  in fondo perché per l'organizzatore sparisce senza spostare niente.

### Entra con un codice
- Da I miei viaggi; senza account SnackBar e pagina Account.
- Foglio dal basso (`showModalBottomSheet`, con la maniglia, a scorrimento,
  sopra la tastiera; margini `AppShapes.inset`): titolo `titleLarge`, frase
  `bodyMedium` `onSurfaceVariant`.
- `TextField` del codice (`headlineSmall` spaziato, cifre tabulari, maiuscole,
  senza correzione automatica); aiuto "8 caratteri" ed errore occupano lo
  stesso posto ("Codice non valido o scaduto", "Sei già in questo viaggio",
  "Serve la rete per entrare"…), così il resto non si muove.
- `FilledButton` "Entra" a tutta larghezza alto 48, attivo solo con un codice
  ben formato; durante l'ingresso un `CircularProgressIndicator` da 18 al posto
  della scritta, senza cambiare misura. Senza nome prima "Come ti chiami?".
  A ingresso fatto il viaggio si apre su Oggi.

### Itinerario: elenco dei giorni
- Barra normale (niente titolo grande): quella del viaggio.
- Un elenco di **card, una per giorno**, distanziate di 8 px, con 12 px ai lati
  (`AppSpacing.block`), raggruppate per tappa. Si sceglie un giorno toccando la
  sua card.
- **Intestazione del gruppo:** pallino da 12 col colore della tappa
  (`stopColor`: `primary`, `secondary`, `tertiary` a rotazione, uguale alla
  barra della copertura; il testo sopra quel colore, come il numero sulla
  mappa, è la sua coppia `onStopColor`: `onPrimary`, `onSecondary`,
  `onTertiary`), nome in `titleSmall`, sotto "date · N notti" in
  `bodySmall`, a destra la matita in un cerchio `surfaceContainer` (solo un
  segno: si tocca l'intera riga, alta almeno 48, e si modifica la tappa).
  "Senza tappa" ha il pallino grigio e niente matita.
- **Card del giorno** (`DayCard`): piena, senza bordo, raggio 20
  (`AppShapes.dayCard`), colore `ListBlock.colorOf` (`surfaceContainerLowest`
  in chiaro, `surfaceContainer` in scuro). A sinistra il **riquadro data**
  (`DateTile`) largo 52 e alto almeno 60, raggio 12 (`AppShapes.medium`),
  `secondaryContainer` (giorno della settimana, numero, mese; con il testo
  grande le scritte si rimpiccioliscono invece di uscire). A destra "Giorno N"
  in `titleMedium`, il conteggio "3 voci" in `labelMedium` `onSurfaceVariant`
  (va sotto se non ci sta), l'**anteprima delle prime 2 voci** (orario in
  `onSurfaceVariant` + titolo `bodyMedium` su una riga) e "+N altre" in
  `primary`. Senza voci: "Nessun programma".
- **Oggi:** card `primaryContainer` (testi `onPrimaryContainer`), riquadro data
  pieno `primary`, etichetta "Oggi" `primary`/`onPrimary` (raggio 8, peso 700).
  All'apertura la pagina scorre fino a oggi.
- **Barra dei comandi** sopra l'elenco: "Vai a oggi" è un **pulsante tonale a
  pillola** (`FilledButton.tonalIcon`, `secondaryContainer`) e compare solo
  durante il viaggio; si accorcia con "…" se manca spazio. Poi il
  **mappamondo** (tooltip "Mappa del viaggio", apre la mappa a schermo intero
  con tutte le tappe) e l'icona calendario **Vai al giorno** (c'è sempre: apre
  un calendario limitato alle date del viaggio e scorre fino al giorno scelto)
  e **Tappe** (`place_outlined`, tooltip "Tappe", apre l'elenco delle tappe):
  pulsanti a icona tondi su `surfaceContainer`, con area di tocco 48×48
  (niente densità compatta). A 320 px con il testo grande è "Vai a oggi" ad
  accorciarsi.
- Le voci fuori dalle date del viaggio stanno in fondo, in un `ListBlock`.
- **Orari:** cifre a larghezza fissa; la colonna è larga quanto "00:00" misurato
  con il carattere e la dimensione del testo del telefono, mai un numero fisso.

### Itinerario: dettaglio del giorno
- Barra in alto: indietro tondo, "Lun 27 dic" piccolo (`titleMedium`,
  `onSurfaceVariant`) e, sotto, "Giorno 3 di 14 · Tokyo" (`bodySmall`); a
  destra l'etichetta "Oggi" (`primaryContainer`, raggio 8) se serve.
- Sotto la barra, la riga per cambiare giorno: "‹ dom 26" (data breve: giorno
  della settimana e numero), i **puntini** (pillole 6×6, distanziate di 3,
  `outlineVariant`; quella attuale lunga 18 e `primary`; se ne vedono al
  massimo 7, una finestra intorno al giorno attuale; oltre 15 giorni diventa
  "3/40"), "mar 28 ›". I due lati sono larghi uguali e i puntini stanno
  sempre al centro (anche il primo e l'ultimo giorno); a 320 px le date si
  leggono intere, con il testo molto grande si accorciano con "…". Si cambia giorno anche
  **trascinando di lato**.
- In cima alla pagina la **card della tappa**: raggio 28, `secondaryContainer`
  (testi `onSecondaryContainer`), tocco → modulo della tappa. Poi le voci con
  orario in un **`ListBlock`**, l'intestazione "Da fare in giornata"
  (`SectionHeader`) con le voci senza orario in un altro blocco e, se il giorno
  è vuoto, lo stato vuoto. Margini ai lati 12 (`AppSpacing.block`).
- "Nuova voce" preseleziona il giorno. Moduli e tappe si aprono **sopra** il
  dettaglio e, chiusi, tornano lì.

### Riga di una voce
`ItineraryItemTile`, un `ListTile` senza sfondo proprio: sta in un `ListBlock`
(dettaglio del giorno, voci fuori dalle date). Colonna orario larga quanto
"00:00" (cifre tabulari, `labelLarge`, `onSurfaceVariant`) oppure cerchietto
vuoto `onSurfaceVariant` per "da fare in giornata", icona del tipo (20) in
`primary`, titolo (`titleMedium`, al massimo 2 righe) e luogo (`bodyMedium`
`onSurfaceVariant`, una riga con "…"). A destra, solo se c'è un biglietto:
**pulsante tonale rotondo** da 40 px (`IconButton.filledTonal`,
`secondaryContainer`) con l'icona del biglietto e il tooltip "Apri il
biglietto". C'è quando la voce ha
almeno un documento collegato: con uno lo apre subito, con più apre un foglio in
basso con i documenti (icona del tipo, titolo, "PDF"/"Immagine") per scegliere.

### Altro → Documenti
- Barra con il solo indietro tondo (`RoundBackButton`) e **titolo grande**
  "Documenti" (`PageTitle`) in cima alla pagina, che scorre con l'elenco.
- Documenti in un **`ListBlock`** (margine laterale `AppSpacing.block`): righe
  (`ListTile`) con l'icona del tipo in un quadrato 48 px `tertiaryContainer`
  (`DocumentIconSquare`, raggio `AppShapes.medium`, icona `onTertiaryContainer`),
  titolo e, se il
  documento è collegato a una voce, sottotitolo "Giorno 2 · Treno" (stesso
  formato nel foglio "Già nel viaggio"). Se non è collegato all'itinerario ma a
  una voce della checklist ancora viva, il sottotitolo è "Checklist · titolo"
  (il collegamento all'itinerario vince).
- FAB **esteso** "Aggiungi documento" in basso a destra (c'è solo se l'elenco
  non è vuoto, con 96 px di spazio in fondo alla lista).
- Stato vuoto: sotto il titolo grande, icona grande, frase in
  `onSurfaceVariant` e `FilledButton` con lo stesso comando.
- Fogli dal basso ("Da File" / "Da Foto" / "Già nel viaggio", scelta del
  biglietto): raggio 28 dal tema; le righe dei documenti hanno lo stesso
  quadrato `tertiaryContainer` dell'elenco.

### Spese
- Titolo grande "Spese" (`PageTitle`), poi la **card del riepilogo** in
  `surfaceContainer` (raggio `AppShapes.medium`): "Totale" in `labelLarge`
  `onSurfaceVariant`, l'importo nella valuta del viaggio in `headlineMedium`;
  sotto una **barra a segmenti** alta 12 (raggio pieno), un segmento per
  categoria in ordine di importo, e la riga "Trasporti 63% · Cibo 37%" in
  `onSurfaceVariant`. Per i lettori di schermo la barra è una sola etichetta.
- Le percentuali sommano sempre a 100 (resti più grandi; a pari resto vince
  l'ordine delle categorie).
- **Categorie**: icona e coppia di colori fisse, sempre contenitore + `on…`:

  | Categoria | Icona | Colori |
  |---|---|---|
  | Cibo | `restaurant` | `tertiaryContainer` / `onTertiaryContainer` |
  | Trasporti | `train` | `primaryContainer` / `onPrimaryContainer` |
  | Alloggio | `hotel` | `secondaryContainer` / `onSecondaryContainer` |
  | Attività | `local_activity` | `tertiary` / `onTertiary` |
  | Acquisti | `shopping_bag` | `primary` / `onPrimary` |
  | Altro | `more_horiz` | `surfaceContainerHighest` / `onSurfaceVariant` |

- **Elenco per giorno**: `SectionHeader.inBlock` con "Oggi" o la data
  ("Sabato 25 dic") e a destra il totale del giorno; sotto un `ListBlock`.
- **Riga della spesa** (`ListTile`): a sinistra `IconSquare` della categoria;
  titolo la nota o, se manca, il nome della categoria; a destra, se c'è,
  il pulsante a icona dello scontrino (`receipt_long`, tooltip "Scontrino"),
  l'importo nella valuta del viaggio in `titleMedium` e, se la valuta è
  diversa, l'importo pagato sotto in `bodySmall` `onSurfaceVariant`.
- **Cambio provvisorio** (salvato senza rete con l'ultimo cambio, o per un
  giorno futuro): sottotitolo "Cambio provvisorio" in `bodySmall`
  `onSurfaceVariant`. Sparisce da solo quando l'app riesce a scaricare il
  cambio BCE di quel giorno (all'avvio, tornando in primo piano, aprendo la
  scheda Spese). I cambi scritti a mano non sono mai provvisori.
- **Spese di gruppo** (solo nei viaggi condivisi):
  - sotto il riepilogo la **card Saldi** (`BalancesCard`, `surfaceContainer`):
    "Saldi" in `labelLarge` `onSurfaceVariant`; poi la **propria posizione** a
    parole in `headlineSmall` ("Devi X" in `error`, "Ti devono X" in `primary`,
    "Sei pari" in `onSurface`, anche se non si è in nessuna spesa), sotto "La
    tua parte del viaggio: X" se si ha almeno una quota, un divisore, e una
    riga per ognuno **degli altri** (prima chi riceve, poi chi dà,
    dall'importo più grande) con l'importo con il segno (`+` in `primary`, `−`
    in `error`; gli ex membri in `onSurfaceVariant`); infine la riga "N spese
    da sistemare: non contano" in `error` (tocco → filtro; l'`InputChip` "Da
    sistemare" si toglie toccando il chip o la X) e "Vedi chi dà a chi ›" in
    `primary`; le righe che si toccano sono alte almeno 48. Per VoiceOver ogni
    saldo è una frase: "Marco riceve X", "Marco dà X", "Marco è pari";
  - nella riga della spesa, sotto il titolo, "Pagato da Marco · Devi X" in
    `bodySmall` (la parte propria in grassetto: `primary` per "Hai prestato",
    `error` per "Devi"); un rimborso ha `swap_horiz` su
    `surfaceContainerHighest`, il titolo "Marco → Davide · rimborso" e l'importo
    a destra in `onSurfaceVariant` (non entra nel totale del giorno). Una spesa
    da sistemare ha in più, sotto il sottotitolo, `error_outline` (16) e
    "Divisione da sistemare" in `error`, con o senza filtro;
  - **pagina Saldi**: `RoundBackButton`, titolo "Saldi" nella barra, i saldi di
    tutti in un `ListBlock` (la propria riga dice "Davide (tu)"), poi "Chi dà a chi": in ogni riga le
    `AccountInitial` di chi dà e di chi riceve con la freccia in mezzo, i nomi
    sotto ("Davide (tu)" per sé; per un ex membro nome in grigio e iniziale su
    `surfaceContainerHighest` con la lettera `onSurfaceVariant`) e l'importo a
    destra in cifre tabulari, largo quanto serve (oltre metà riga si
    rimpicciolisce; nella lista dei saldi oltre il 60%); sotto "Segna come rimborsato",
    `FilledButton.tonal` se si è chi dà o chi riceve, `TextButton` altrimenti.
    Apre un `AlertDialog` (titolo "Marco → Davide", campo importo con "Al
    massimo X"; conferma spenta fuori da (0, X]). Per VoiceOver la riga è
    "Marco dà a Davide X", con il pulsante a parte. Tutti a zero:
    `check_circle_outline` (64, `primary`) e "Siete pari" in `bodyLarge`;
  - **modulo del rimborso**: come i moduli, con "Chi dà", "Chi riceve" (righe
    che aprono il foglio dei membri attivi), importo nella valuta del
    viaggio, data, "Salva" ed "Elimina rimborso".
- FAB **esteso** "Nuova spesa" sempre visibile, anche a elenco vuoto
  (`AppLayout.fabLocation`); stato vuoto (§ Stati vuoti) con "Nessuna spesa" in
  `bodyLarge` e sotto la frase di aiuto in `bodyMedium` `onSurfaceVariant`.
- Gli importi delle righe e il totale del giorno hanno le cifre tabulari.

### Modulo della spesa
- Come ogni modulo (§ Moduli). In cima il campo **Importo** (tastiera numerica,
  solo cifre e una virgola; il punto diventa virgola, o sparisce nelle valute
  senza decimali come lo yen: `1.200` → `1200`; la tastiera si chiude toccando
  fuori o scorrendo) con accanto il
  `FilledButton.tonalIcon` della valuta ("JPY ▾", alto 56).
- **Selettore delle valute**: foglio a tutta altezza con ricerca; "Suggerite"
  (valuta del viaggio, poi quelle usate) e "Tutte le valute"; a sinistra il
  codice, sotto il nome "cambio di mercato" per le valute fuori dalla BCE.
- **Riga del cambio** (solo con una valuta diversa da quella del viaggio), in
  `surfaceContainer`: "≈ importo convertito" in `titleMedium`, sotto
  "1 EUR = 162,4 JPY · BCE 1 apr (o "mercato 1 apr") · aggiornato / ultimo
  salvato / manuale" in
  `bodySmall` `onSurfaceVariant` e il `TextButton` "Correggi". Mentre cerca:
  "Cerco il cambio…". Offline senza cambi: frase e "Scrivi cambio"; salvando
  senza cambio, "Serve un cambio" in `error`. Il cambio si scrive sempre nel
  verso in cui il numero è almeno 1 ("1 EUR = 27.000 VND").
- **Dialogo del cambio a mano**: campo "1 EUR in VND" con il pulsante a icona
  "Inverti" (`swap_horiz`) per scriverlo nell'altro verso, sotto l'anteprima in
  diretta "50.000 ₫ ≈ 1,85 €"; parte dall'ultimo cambio scritto a mano per
  quella valuta nel viaggio. Solo cifre e una virgola. Sotto il campo il
  `TextButton.icon` "Aggiorna cambio" (`refresh`; mentre aspetta, rotella
  da 18): con la rete chiude il dialogo con il cambio del giorno
  ("aggiornato"), senza rete "Nessuna connessione: riprova più tardi" in
  `error` e il dialogo resta. Vale per tutte le valute (BCE o mercato).
- **Pagato da / Diviso tra** (solo nei viaggi condivisi, sotto importo e
  cambio): due righe come il campo della data (`InputDecorator` in un
  `InkWell` con `AppShapes.field`, `chevron_right` a destra). "Pagato da"
  mostra "Anna (tu)", un nome o "Nessuno" (in `onSurfaceVariant` se non è un
  membro attivo); "Diviso tra" il riassunto ("Tutti (4) · in parti uguali",
  "2 persone · per quote") e, con importi che non tornano, "Restano X" /
  "Troppo di X" come errore del campo: intanto "Salva" è spento. Senza
  pagatore "Diviso tra" è spento.
  - I due fogli hanno un solo margine laterale, `AppShapes.inset` (20):
    titolo, gruppo di pulsanti, righe, "Restano X" e "Fatto".
  - Foglio "Pagato da": i membri attivi, `ListTile` alte 56 con il segno su
    quello scelto.
  - Foglio "Diviso tra": titolo `titleLarge`, `ChoiceButtonGroup` Parti
    uguali | Quote | Importi diversi, una `CheckboxListTile` per persona (gli
    ex membri in `onSurfaceVariant`; l'ultima spuntata è spenta). Con Quote
    a destra − n + e sotto il nome quanto gli tocca (nella valuta del
    viaggio, come nei saldi); con Importi diversi un campo largo 128 nella
    valuta pagata. In fondo "Restano X" / "Troppo di X" in `error` (con
    Importi diversi la riga è sempre riservata, vuota se i conti tornano) e
    "Fatto" (`FilledButton` a tutta larghezza alto 48).
- Categorie come `ChoiceChip` con icona, nessuna scelta all'inizio; poi data,
  nota (200 caratteri) e "Allega scontrino" (`OutlinedButton`); con lo
  scontrino, anteprima con "Apri", "Sostituisci", "Togli".
- **Visualizzatore dello scontrino**: X tonda, titolo "Scontrino", luminosità
  al massimo finché è aperto.

### Modulo del documento
- Come ogni modulo (§ Moduli): X tonda (`RoundBackButton.close`) a sinistra,
  titolo e "Salva" a destra nella barra; in fondo `FilledButton` "Salva" a tutta
  larghezza alto 48, in modifica `OutlinedButton` "Sostituisci file" (alto 48) e
  `TextButton` "Elimina" in `error`.
- Titolo, menu "Voce collegata" (voce dell'itinerario) e sotto il menu
  "Voce della checklist", costruito allo stesso modo (`isExpanded`, testi su una
  riga con i puntini): "Nessuna" e poi le voci del viaggio raggruppate per
  categoria, con intestazioni non selezionabili (`titleSmall` in `primary`),
  nell'ordine della pagina Checklist (prima le da fare, poi le fatte). Le voci
  fatte hanno a destra l'icona `done` (18 px, `primary`). Nel campo chiuso
  c'è solo il titolo della voce.
- La scelta vale al Salva, sia per i documenti nuovi sia in modifica. Da
  Altro → Documenti il menu parte da "Nessuna"; da "Allega" nella checklist
  dalla voce di partenza. Una voce collegata e poi cancellata si vede come
  "Nessuna"; se non si tocca il menu, salvando il collegamento nel database
  resta com'è.
- Solo nei viaggi condivisi, sotto i menu: `SwitchListTile` **"Visibile a
  tutti"** (spento di default; sottotitolo "Gli altri membri vedranno titolo e
  dettagli; il file resta sul tuo telefono"), testo allineato a quello dei
  campi (16). C'è solo sui propri documenti.
- Dei documenti degli altri il file non c'è: nell'elenco il sottotitolo dice
  "File sul telefono di Marco" (o "di un altro membro"), il file non si apre e
  non si sostituisce. Lo stesso per lo scontrino di una spesa di un altro.

### Visualizzatore di documenti
- Barra con l'indietro tondo (`RoundBackButton`) a sinistra e il titolo del
  documento; dei pulsanti cambia solo l'aspetto dato dal tema.
- A tutto schermo: immagine con zoom (`InteractiveViewer`) o PDF a pagine. Nella
  barra, a destra, "Mostra QR" (`qr_code_2`; da attivo l'icona selezionata
  `brightness_high`, luminosità al massimo) e "Modifica" (`edit_outlined`).
  La luminosità torna normale con un secondo tocco, uscendo, in background e
  prima di aprire il modulo o i selettori di file.
- File non apribile (mancante, rovinato o protetto da password): icona
  `broken_image_outlined`, "Impossibile aprire il file", `FilledButton`
  "Sostituisci file" e `TextButton` "Elimina" in `error`; il pulsante QR sparisce.

### Elenco delle tappe
- Barra normale con l'indietro tondo e il titolo "Tappe".
- In cima una card grande (`surfaceContainer`, raggio 28, 12 px ai lati) con
  la **barra della copertura**: un segmento a pillola per tappa, largo quanto
  le sue notti, e i giorni scoperti in grigio; sopra il titolo (`titleMedium`)
  e prima data · durata · ultima data (vanno a capo se il testo è grande).
  Sotto, una frase che dice se tutti i giorni hanno una tappa.
- Poi le tappe in un **`ListBlock`** (12 px ai lati), righe da 72 px:
  **numero** in un cerchio `secondaryContainer`, nome, "date · N notti",
  freccia.

### Mappa del viaggio e "Scegli sulla mappa"
- La mappa resta com'è; cambiano barra, pannelli e pulsanti.
- Barra con la X tonda (`RoundBackButton.close`).
- Mappa del viaggio: i pannelli sopra la mappa (scheda della tappa toccata,
  avviso "N tappe senza posizione", mappa vuota) sono card grandi
  `surfaceContainer`, raggio 28.
- "Scegli sulla mappa": sotto la mappa la frase d'aiuto (`bodyMedium`,
  `onSurfaceVariant`, centrata) e "Usa questo punto", `FilledButton` a tutta
  larghezza alto 48.
- Nel modulo della tappa, l'anteprima della posizione ha raggio 12
  (`AppShapes.medium`); senza posizione, la riga "Posizione da aggiungere" con
  "Scegli sulla mappa" (che va sotto se non ci sta).

### Checklist
- Due categorie **fisse**, sempre in quest'ordine e sempre visibili anche se
  vuote: **"Preparazione viaggio"** e **"Durante il viaggio"** (nome dalle
  traduzioni in base a `kind`, con `checklistCategoryLabel`). Non si creano,
  rinominano, cancellano né riordinano; la Checklist crea quelle che mancano
  all'apertura (una volta per viaggio).
- In cima il **titolo grande** "Checklist" (`PageTitle`, scorre con la
  lista) e a destra il totale "fatte/totali" (`titleMedium`,
  `onSurfaceVariant`, cifre tabulari); se non c'è posto il totale va sotto.
- Una sezione per categoria. **Intestazione**: nome con `SectionHeader`
  (`titleMedium` 16/24, peso 700) e, a destra, il contatore "fatte/totali" in un **chip a
  pillola `secondaryContainer`** (`PillLabel`: `labelMedium` 700, cifre tabulari) e la freccia
  (▾ aperta, ▸ chiusa, `onSurfaceVariant`); sotto il nome, in
  `labelMedium` `onSurfaceVariant`, il modo di ordinare: "per scadenza" o
  "manuale". A destra di tutto il menu ⋮ (**Aggiungi voce qui**; sotto una
  linea, **Ordina per scadenza** / **Ordine manuale** con la spunta sul modo
  attuale). Un tocco sull'intestazione chiude o apre la categoria (per
  VoiceOver è un'intestazione e un pulsante, con il contatore come valore e
  "Chiudi/Apri la categoria" come suggerimento); da chiusa il contatore
  resta. Una categoria vuota mostra "Nessuna voce", allineato al nome della
  categoria (20, `SectionHeader.inset`).
- Le voci da fare stanno in un **blocco di lista** (`ListBlockItem`, a 12
  dai lati) e l'ultima riga del blocco è sempre **"+ Aggiungi voce"**
  (aggiunta veloce, `primary`). Voce: la **`Checkbox`** di Material a
  sinistra (`ChecklistCheckbox`: area di tocco 48, la spunta si vede per 200
  ms con una vibrazione leggera, poi si salva; per VoiceOver il titolo e
  "selezionata"), titolo (`titleMedium`), sotto "entro 10 gen". Scadenza
  passata: data in `error` con `warning_amber`.
- Le voci fatte: sotto il blocco il **chip tonale "Completate (N)"**
  (`FilledButton.tonalIcon` a pillola, `secondaryContainer`, con ▸/▾; per
  VoiceOver "espanso/compresso"), chiuso all'inizio; aperto, le voci fatte
  in un secondo blocco, con la casella spuntata e il titolo grigio
  (`onSurfaceVariant`) e barrato.
- **Swipe** su una voce: verso destra spunta o toglie la spunta (sfondo
  `primary`, icona `onPrimary`), verso sinistra elimina subito (sfondo `error`,
  cestino `onError`). Niente conferma: c'è Annulla.
- **Trascinare:** pressione lunga su una voce da fare (vibrazione leggera); la
  copia segue il dito con ombra (elevazione 6, `surfaceContainerHigh`), al suo
  posto resta la riga sbiadita. Nelle categorie manuali la voce ha a destra la
  maniglia `drag_handle` (`onSurfaceVariant`, solo un segno) e una linea
  `primary` da 2 px indica dove andrà. Lasciata su una categoria (anche
  sull'intestazione, chiusa o vuota) va in fondo: la categoria si colora di
  `primaryContainer` mentre ci si passa sopra. Nelle categorie per scadenza
  non si riordina: si cambia solo categoria. Le voci fatte non si trascinano.
  Vicino al bordo la lista scorre da sola.
- **Graffetta:** una voce con documenti (anche tra le Completate) ha a destra,
  prima dell'eventuale maniglia, lo stesso pulsante tonale rotondo del
  biglietto dell'itinerario con `attach_file` e il tooltip "Documenti
  allegati": un documento → visualizzatore, più → foglio di scelta. Il
  suggerimento non si apre con la pressione lunga, che resta al trascinamento;
  anche lo swipe partito dalla graffetta muove la riga. Le pagine dei documenti
  si aprono sopra la scheda Checklist (indietro si torna lì).
- Nel modulo della voce (vedi Moduli: X tonda, Salva alto 48, Elimina in
  `error`) la categoria si sceglie con un **`ChoiceButtonGroup`** sotto
  l'etichetta "Categoria" (`labelLarge`, `onSurfaceVariant`): a 320 pt con il
  testo grande le etichette vanno su due righe invece di tagliarsi. Le
  scadenze rapide (Oggi, Domani, …) restano `ChoiceChip` a pillola.
  Cambiando categoria la voce va in fondo alla nuova.
- Nel modulo di una voce già salvata c'è la sezione **Documenti** come
  nell'itinerario (Scollega, "Allega documento" → Da File / Da Foto / Già nel
  viaggio).
- Lo stato aperto/chiuso di categorie e "Completate" resta finché l'app è
  aperta (anche uscendo dal viaggio e rientrando), ma non si salva.
- FAB "Nuova voce": apre il modulo su "Preparazione viaggio".

### Barra con Annulla
Dopo un'azione che si può annullare (voce spuntata, voce eliminata) compare in
basso una `SnackBar` "«titolo» completata" / "«titolo» eliminata" con l'azione
**Annulla**, per 4 secondi (`persist: false`: con un'azione altrimenti
resterebbe). Una barra nuova sostituisce la precedente (`hideCurrentSnackBar`).
La barra è **staccata dai bordi** (sopra il FAB) con raggio 28: forma e
posizione vengono dal tema (`snackBarTheme`), non dalla schermata.
Dopo una **spunta** la barra ha due azioni, **Allega** e **Annulla**: sono
`TextButton` nel contenuto della barra (colore `inversePrimary`, come
`SnackBarAction`); Allega chiude la barra e apre Da File / Da Foto, poi il
modulo del documento con la voce già collegata (quella della barra toccata).
Con schermo stretto (< 360) o testo grande (> 1,3×) i pulsanti vanno sotto il
messaggio, allineati a destra, invece di uscire dalla barra.
Togliere la spunta non mostra la barra.

### Oggi
Una sola pagina (`SingleChildScrollView`), dall'alto; titoli a 20 dai lati,
card e blocchi di lista a 12 (`AppSpacing.block`), 8 tra un blocco e l'altro:
- **Intestazione**: riga "mer 18 mar · Giorno 4 di 14" (`labelMedium`, 12 peso
  600, `primary`: più piccola del mock per stare su una riga e lasciare Adesso
  visibile sull'iPhone SE) e sotto il **titolo grande** (`PageTitle`): la tappa del
  giorno; prima del viaggio la prima tappa, dopo l'ultima (la stessa del
  radar: `TodayView.titleStop`). Senza tappa il titolo è il nome del viaggio, e
  allora la barra in alto **non lo ripete** (`todayTitleIsTripProvider`,
  letto da `TripShell` solo con la scheda Oggi attiva). Prima del viaggio
  "Mancano N giorni" / "Manca 1 giorno", dopo "Viaggio concluso", al posto di
  "Giorno N di M".
- **Radar** della pioggia: card `surfaceContainer` raggio 28 con 8 di margine
  interno; mappa con raggio 20 (`AppShapes.inset`), centrata sulla tappa del
  titolo, animata. Sotto: pulsante ▶/⏸ quadrato-arrotondato 56 pieno
  `primary` (`AppShapes.squareButton`), barra di avanzamento spessa 8 con
  "−2 h" e "adesso", e "Apri in Windy" tonale a pillola. La mappa è alta 200
  (su un iPhone SE con testo normale Adesso resta visibile senza scorrere);
  140 con testo grande (scala > 1,3) o con uno schermo più basso di un iPhone
  SE (meno di 667 punti). "Apri in Windy" sta sulla riga di ▶/⏸; con schermo
  stretto (< 360) o testo grande va su una riga sua. Con due dita si muove la
  mappa, con uno si scorre la pagina. Tappa senza posizione: "Aggiungi la
  posizione della tappa" (apre la tappa). Nessuna tappa: niente radar.
- **Card Adesso / Prossimo**: card `primary` raggio 28 (testi `onPrimary`):
  etichetta "ADESSO · 10:00" (o "PROSSIMO · 10:00" prima della prima voce) in
  una pillola `primaryContainer` (`PillLabel`), titolo `headlineSmall`, luogo, e il gruppo di
  pulsanti uniti (`ActionButtonGroup`, `primaryContainer`/`onPrimaryContainer`)
  "Apri il biglietto" (solo se la voce ha documenti; con più documenti si
  sceglie) | "Indicazioni" (solo se c'è un luogo; apre Mappe). Adesso dura al
  massimo **3 ore** dal suo inizio; dopo, se non c'è una voce successiva, la
  card sparisce. Il tocco sulla card apre la voce.
- **Dopo**: intestazione di sezione (`SectionHeader`) e un blocco di lista con
  le voci con orario successive (orario in un riquadro `secondaryContainer`,
  raggio 12), poi "In giornata" (`labelLarge`, `onSurfaceVariant`) con quelle
  senza orario in un secondo blocco; pulsante tonale "Biglietto" se la voce ha
  documenti. Durante il viaggio, se oggi non ci sono voci: "Niente in
  programma oggi" con "Aggiungi una voce".
- **Da fare oggi**: intestazione di sezione e blocco di lista con le voci di
  "Durante il viaggio" non fatte in scadenza oggi o in ritardo (⚠ e `error`),
  ognuna con la **`Checkbox`** di Material (`ChecklistCheckbox`: area di tocco
  48, per VoiceOver il titolo della voce e "selezionata"; la spunta si vede per
  200 ms, poi si salva e compare la barra con Allega e Annulla della
  Checklist), la graffetta se hanno documenti; il tocco sulla riga apre la
  voce. Vale anche prima e dopo il viaggio.
- **Preparazione viaggio** (solo prima della partenza, dal primo giorno
  sparisce): tutte le voci di "Preparazione viaggio" non fatte, anche senza
  data; prima le scadute (⚠, dalla più vecchia), poi quelle con scadenza
  (crescente), poi senza data nell'ordine della Checklist. Stessa intestazione
  e stesse righe di Da fare oggi, subito sotto.
- **Stato vuoto** (nessuna tappa, voce o cosa da fare): intestazione, icona
  `wb_sunny_outlined` e "Niente per oggi"; durante il viaggio anche
  "Aggiungi una voce".

Le pagine aperte da Oggi (voce, tappa, documenti, anche i documenti aperti
dal modulo di una voce) stanno sotto `/trips/:id/today/...`: indietro si
torna a Oggi. La pagina non è una lista "pigra" (`SingleChildScrollView`):
scorrendo il radar non viene smontato. La pagina si aggiorna da
sola a ogni cambio di minuto.

### Stati vuoti
Icona grande (64) in `primary`, una frase in `bodyLarge` che dice cosa fare
("Aggiungi la prima tappa con il pulsante qui sotto"), centrata.

## 7. Testi

- In italiano, con la **maiuscola solo all'inizio** ("Nuova voce", non "Nuova
  Voce").
- Date brevi con il giorno della settimana: "sab 25 dic"; intervalli
  "25 dic – 1 gen" (trattino lungo con spazi). L'anno si mostra solo se diverso
  da quello in corso.
- Durate: "1 notte", "7 notti", "14 giorni".
- I pulsanti dicono l'azione con un verbo ("Salva", "Apri il biglietto",
  "Vai al giorno").
- Tutti i testi stanno in `lib/l10n/app_it.arb`, mai scritti nel codice.

## 7b. Movimento

- Durate e curve vengono solo dai valori di M3, mai scritte a mano come
  `Duration(milliseconds: …)` o `Curves.easeOut`. Le durate sono in
  `Durations.*`, le curve in `Easing.*` e in `Curves.easeInOutCubicEmphasized`.
- **Piccolo cambio che inizia e finisce sullo schermo** (pagina del giorno,
  puntini): `Easing.standard`, da `Durations.short4` (200) a `Durations.medium2`
  (300).
- **Movimento ampio** (l'elenco che scorre fino a un giorno lontano):
  `Curves.easeInOutCubicEmphasized` con `Durations.long2` (500).
- **Qualcosa che entra o esce dallo schermo:** `Easing.emphasizedDecelerate`
  (400) quando entra, `Easing.emphasizedAccelerate` (200) quando esce.
- **Passaggi tra le pagine** (decisi con Davide il 26/12/2026):
  - **aprire un viaggio** dalla card in evidenza o da una riga di I miei
    viaggi: *container transform*: il riquadro toccato si allarga fino alla
    pagina (angoli da quelli del riquadro a 0, colore dal suo a `surface`),
    `Durations.long2` con `Curves.easeInOutCubicEmphasized`; tornando si
    richiude nello stesso riquadro. Niente gesto dal bordo: si torna con ←;
  - **aprire un modulo dal FAB** ("Nuovo…"): container transform dal pulsante
    (raggio `AppShapes.fab`, colore del FAB), stessa durata e curva; chiudendo
    con la X torna pulsante. Lo stesso modulo aperto in un altro modo usa lo
    scorrimento di iOS;
  - **cambiare scheda** (barra in basso o laterale): *fade through*: in
    `Durations.medium2` l'uscente sfuma nel primo 30 % (90 ms), l'entrante
    compare nel resto (210 ms) da scala 0,92 a 1; ogni scheda resta montata
    con il suo stato;
  - **barra in basso** (iPhone): la pillola della scheda attiva scivola
    da una scheda all'altra, insieme al fade through delle pagine
    (`Durations.medium4`, `Curves.easeInOutCubicEmphasized`); su iPad la
    `NavigationRail` tiene l'animazione standard di M3;
  - **ogni altra pagina**: lo scorrimento di iOS, che scorre da destra e si
    chiude trascinando dal bordo, perché su iPhone è quello che ci si aspetta;
  - **"Riduci movimento"** (`MediaQuery.disableAnimationsOf`): niente
    container transform né fade through, solo una dissolvenza di
    `Durations.short2` con `Easing.standard`. Da un link diretto (nessun
    riquadro da cui partire) la pagina entra con la stessa dissolvenza.
- Come si fa: chi apre registra il riquadro (`TransitionOrigins.set`,
  `originOf`, `setFabOrigin` da un `Builder` intorno al FAB); la rotta usa
  `containerTransformPage` o `fabForm`. Le schede usano `FadeThroughBranches`
  nel `navigatorContainerBuilder`, con `HeroMode` spento sulle schede
  nascoste (i loro FAB hanno lo stesso Hero).

## 8. Accessibilità e tema scuro

- Contrasto del testo almeno 4.5:1: lo garantiscono i ruoli M3, purché si usino
  le coppie giuste (`onX` sopra `X`).
- Ogni pulsante fatto solo di un'icona ha un `tooltip`, che è anche l'etichetta
  letta da VoiceOver.
- Nessuna informazione affidata solo al colore: per esempio il saldo negativo ha
  anche il segno "−".
- Il tema scuro deriva dallo stesso seme. Ogni schermata nuova si controlla in
  entrambi i temi.
- **Alto contrasto.** Con "Aumenta contrasto" attivo (iOS: Accessibilità →
  Schermo e dimensioni del testo) l'app usa `AppTheme.highContrastLight` o
  `highContrastDark`: lo stesso seme, ma con livello di contrasto 1 al posto
  di 0. Funziona da solo purché i colori vengano dal `ColorScheme`: un colore
  scritto a mano resterebbe uguale.

## 9. Dove sta nel codice

| Cosa | File |
|---|---|
| Seme, `ColorScheme`, font, pesi, temi dei componenti (FAB, campi, chip, dialog, fogli, barra in basso con Annulla, pulsanti a icona) | `lib/app/theme.dart` |
| Raggi e spazi come costanti (`AppShapes`, `AppSpacing`) | `lib/app/theme.dart` |
| Passaggi tra le pagine: container transform e registro dei riquadri, fade through tra le schede | `lib/app/container_transform.dart`, `lib/app/fade_through_branches.dart` |
| Riga che si fa scorrere (`Swipeable`, `SwipeAction`) | `lib/core/widgets/swipeable.dart` |
| Layout adattivo: soglia 600, larghezza 840 (`AppLayout`), `ContentWidth`, `ContentInsets` | `lib/core/widgets/content_width.dart` |
| Font Roboto Flex e licenza | `assets/fonts/` |
| Blocco di lista, gruppi di pulsanti, titoli, barra in basso, pulsante indietro | `lib/core/widgets/` (`list_block.dart`, `button_group.dart`, `page_title.dart`, `app_navigation_bar.dart`, `round_back_button.dart`) |
| Card del giorno, riquadro data, etichetta Oggi | `lib/features/itinerary/ui/itinerary_screen.dart` |
| Colore di una tappa | `lib/features/itinerary/ui/stop_colors.dart` |
| Icona per tipo di voce, riga di voce | `lib/features/itinerary/ui/itinerary_item_tile.dart` |
| Riga della checklist (casella, swipe), sezione richiudibile con intestazione e blocchi | `lib/features/checklist/ui/checklist_item_row.dart`, `checklist_section_view.dart` |
| Casella da spuntare (`Checkbox` con attesa di 200 ms), usata da Checklist e Oggi | `lib/features/checklist/ui/checklist_checkbox.dart` |
| Barra "completata" con Allega e Annulla | `lib/features/checklist/ui/checklist_done_bar.dart` |
| Spese: soldi (decimali, conversione, formato), elenco valute | `lib/core/money/` (`money.dart`, `currencies.dart`, `amount_input_formatter.dart`) |
| Spese: stile delle categorie, riepilogo, riga, modulo, riga del cambio, selettore valute, scontrino | `lib/features/expenses/ui/` |
| Pagina Account, pulsante Account, iniziale del nome, schermata iniziale | `lib/features/account/ui/` (`account_screen.dart`, `account_button.dart`, `welcome_screen.dart`) |
| I miei viaggi (sezione Archiviati), Altro, Impostazioni del viaggio, modulo del viaggio | `lib/features/trips/ui/` (`trips_list_screen.dart`, `trip_more_screen.dart`, `trip_settings_screen.dart`, `trip_form_screen.dart`) |
| Pagina Oggi, card Adesso, Dopo, Da fare oggi e Preparazione viaggio, radar | `lib/features/today/ui/` |
