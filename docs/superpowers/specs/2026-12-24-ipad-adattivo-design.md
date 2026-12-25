# iPad: layout adattivo (strada A)

Data: 24/12/2026. Approvata da Davide ("Sì, procedi con la strada A").

## Perché
Oggi su iPad l'app mostra il layout del telefono allargato: le card vanno da
bordo a bordo (circa 1000 px su un iPad da 13") e la barra resta in basso.
La revisione Material 3 del 24/12 ha dato 4/10 al layout per questo motivo.
L'iPad serve soprattutto a preparare il viaggio a casa, su uno schermo
grande. Durante il viaggio si usa il telefono. La lettura è di Claude e
Davide non l'ha corretta.

## Obiettivi
- **iPhone:** niente cambia. Resta bloccato in verticale (v0.6.1).
- **Finestre larghe 600 px o più** (iPad in verticale e in orizzontale,
  iPad mini, iPad con un'altra app affiancata): dentro un viaggio, la barra
  in basso diventa una **barra laterale M3** (`NavigationRail`) a sinistra.
  Ha le stesse cinque schede, con icona ed etichetta sotto e la scheda
  attiva nella pillola `secondaryContainer` di M3.
- **Ogni schermata ha il contenuto largo al massimo 840 px**, centrato, con
  lo stesso sfondo ai lati. Vale per tutte le schermate: I miei viaggi, le
  schede del viaggio e le loro sottopagine, i moduli.
- **Restano a tutto schermo:** la mappa del viaggio, "Scegli sulla mappa" e
  il visualizzatore di documenti.
- **Sotto i 600 px** (per esempio un iPad con l'app in una finestra stretta)
  l'aspetto è quello del telefono, con la barra in basso.

## Fuori dal progetto
- Nessuna vista a due pannelli: è la strada B, rimandata. Si riconsidera se,
  usando l'iPad, servirà vedere l'elenco dei giorni e il giorno insieme.
- Nessun cambio su Android (la rotazione dei telefoni resta un punto aperto).
- Nessun pacchetto nuovo.

## Cosa non deve succedere
- Lo scorrimento non deve funzionare solo nella colonna centrale: si deve
  poter scorrere anche toccando i lati vuoti. Per questo il limite si fa con
  i margini del contenuto che scorre, non restringendo l'area che scorre.
- Su iPhone non deve cambiare nemmeno un pixel: lo controllano i test che
  già ci sono.

## Approcci considerati
- **A. Barra laterale e contenuto a 840 px** (scelta da Davide). È poco
  lavoro, M3 la considera corretta per le finestre medie e larghe, ed è la
  base che serve comunque per B.
- **B. Due pannelli** (elenco e dettaglio) in Itinerario e Documenti. È più
  utile per pianificare, ma va ripensata la navigazione di quelle schermate.
  Rimandata.

## Scelte di Claude (da controllare)
- **Soglia a 600 px** di larghezza della finestra: è la finestra "media" di
  M3. L'iPad mini in verticale (744) prende già la barra laterale.
- **Il pulsante principale resta dov'è**, cioè in basso a destra
  ("Nuova voce", "Nuovo viaggio"…), dentro la colonna da 840. Non va in cima
  alla barra laterale come era stato detto nella proposta. M3 lo permette
  in tutti e due i posti, e spostarlo vorrebbe dire far passare il FAB di
  ogni scheda alla cornice del viaggio: un cambio di struttura per un
  vantaggio piccolo.
- La barra in alto con il nome del viaggio resta com'è oggi: larga quanto lo
  schermo, con il titolo a sinistra.
- Un solo punto nel codice decide "stretto o largo" e un solo valore tiene
  la larghezza massima (840), come le costanti di `AppShapes` e
  `AppSpacing`.

## Lasciato a chi costruisce
- Come applicare il limite a ogni schermata: margini calcolati o un widget
  comune, purché lo scorrimento resti a tutta larghezza.
- Come provarlo nei test: dimensione della finestra di prova 1024×1366 per
  un iPad e 375×667 per un iPhone SE.
