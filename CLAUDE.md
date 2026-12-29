# Planny — istruzioni di progetto per Claude

## Cos'è
Planny (prima TPlanner) è un'app per pianificare e vivere un viaggio, da soli o in gruppo.
Deve funzionare **sia online sia offline**. Nasce dal sito "Yuki Mori Gang"
del viaggio in Giappone, ma l'app è **generica**: va bene per qualsiasi viaggio.
Obiettivo: pubblicarla sull'App Store. Prima iOS, poi Android con lo stesso codice.

## Chi sviluppa
- Davide è ingegnere elettronico e ha esperienza di firmware in C su microcontrollori (STM32).
  Non conosce Dart né Flutter.
- **Spiega sempre in italiano** cosa fai e perché, collegando i concetti a C quando aiuta
  (classi ↔ struct con funzioni, `Future` ↔ operazione asincrona, null safety, ecc.).
- Procedi a piccoli passi. Dopo ogni passo:
  1. riassumi cosa è cambiato;
  2. scrivi come provarlo sul simulatore;
  3. aspetta la conferma prima di andare avanti.
- Prima di una modifica non banale, riformula la richiesta e aspetta la conferma.
- Ambiente: macOS, VS Code con le estensioni Flutter e Dart, Xcode con il simulatore iPhone.

## Scelte tecniche (decise)
| Area | Scelta | Motivo |
|---|---|---|
| Framework | Flutter stabile, Dart 3 | un solo codice per iOS e Android |
| Stato | `flutter_riverpod` (senza generazione di codice all'inizio) | standard, testabile, chiaro |
| Navigazione | `go_router`, con `StatefulShellRoute` per la barra in basso | rotte dichiarative, deep link per gli inviti |
| Database locale | `drift` (SQLite) | offline first, relazioni tra tabelle, migrazioni |
| Cloud | Firebase: Auth con email e password (fatto; con Apple prima dell'App Store) e Firestore per i viaggi condivisi (fatto, pacchetto `cloud_firestore`), poi Cloud Messaging e Storage | account, sincronizzazione e funzioni di gruppo |
| Lingue | `flutter_localizations` + file ARB, prima italiano poi inglese | serve per l'App Store |
| Aspetto | Material 3 Expressive (variante B), font Roboto Flex incluso nell'app (OFL, nessun pacchetto); regole in `docs/design/linee-guida.md` | scelto da Davide; funziona offline |
| Mappe | `maplibre_gl` + stile OpenFreeMap Liberty (ricerca luoghi: Photon mentre si scrive, Nominatim con un tocco), iOS minimo 15.5 | tile gratuite, nessuna chiave API |
| Meteo | radar della pioggia RainViewer (dietro l'interfaccia `RadarSource`) più il link "Apri in Windy" | gratis e senza chiave, ma **solo per uso personale**: da sostituire (es. Rainbow.ai) prima dell'App Store |
| Cambi | BCE tramite Frankfurter (`api.frankfurter.dev`) per le 30 valute BCE; per le altre Currency API di fawazahmed0 (jsDelivr, riserva su `currency-api.pages.dev`); tutte e due dietro `FxRateSource`, salvate in `fx_rates` per l'uso offline; cambio a mano sempre possibile | gratis, senza chiave; BCE fonte ufficiale, Currency API con licenza CC0 (non ufficiale: solo dove la BCE non c'è) |
| Link esterni | `url_launcher` (Mappe di Apple per le indicazioni, Windy) | apre l'app giusta o Safari |

## Regole sui dati (servono per la sincronizzazione futura)
- Ogni ID è una **stringa UUID v4** generata sul telefono. Mai ID numerici autoincrementali.
  Due eccezioni volute: l'`id` di un membro è il suo uid di Firebase, e le categorie fisse
  della checklist hanno un UUID v5 di viaggio e `kind` (così due telefoni creano la stessa riga).
- Ogni tabella ha i campi `createdAt` e `updatedAt` in UTC, e `deletedAt` per la
  cancellazione morbida, cioè un record segnato come cancellato invece di rimosso.
- **Importi** sempre come intero in centesimi (`amountMinor`) più il codice della valuta ISO
  (`EUR`, `JPY`). Mai `double` per i soldi.
- **Date:** salvate in UTC. Ogni viaggio ha il proprio fuso orario (`timeZone`, es. `Asia/Tokyo`).
- L'interfaccia legge i dati **solo dal database locale**. La rete aggiorna il database
  locale e non lo scavalca mai; nessuna schermata la aspetta per mostrare i dati.

## Sincronizzazione (`lib/core/sync/`)
Specifica: `docs/superpowers/specs/2026-12-26-condivisione-design.md`.
- Un viaggio va nel cloud **solo quando lo si condivide**. `SyncEngine` parla con il cloud
  attraverso `RemoteStore` (Firestore nell'app, uno in memoria nei test).
- **Invio:** le righe con `pushedAt` nullo o diverso da `updatedAt`; riparte dopo una modifica
  locale (2 s), all'avvio e tornando in primo piano. Trigger SQLite aggiornano `updatedAt`.
- **Conflitti:** vince la riga (intera) con `updatedAt` più recente; a parità resta quella
  sul telefono.
- I documenti **personali non lasciano mai il telefono**; i **file non si sincronizzano**: degli
  altri arriva la riga con "File sul telefono di <nome>". Mai nel cloud: `fx_rates`,
  `app_settings`, `archivedAt` (archiviare è personale), `coverImage` (è il percorso di un file).
- Spese: le regole non lasciano togliere `kind` e `split` da una spesa che li ha, perché una
  versione vecchia (0.12) riscrive la riga intera: tutti i telefoni di un gruppo vanno aggiornati
  prima di usare le spese di gruppo.
- Uscendo dall'account i viaggi condivisi restano sul telefono, in pausa; con un altro account
  spariscono (l'app avvisa prima).
- Telefono nuovo o app reinstallata: i viaggi dell'account che il telefono non ha affatto si
  scaricano da soli, come entrando con un codice. Torna da solo anche un viaggio segnato tolto
  (`remoteRemovedAt`) con lo stesso account, per esempio dopo un cambio di account A → X → A,
  ma solo se il cloud conferma adesso che si è membri (elencato, letto senza rifiuto, non
  eliminato, proprio membro presente). Mai un viaggio eliminato qui, di un altro account o
  tolto/lasciato nella sessione in corso.
- Un proprio documento reso personale resta personale anche se arriva una versione comune più
  recente: riparte la lapide, con un `updatedAt` più recente.
- Cloud: `trips/{tripId}`, sotto `members/{uid}` e una raccolta per tabella
  (`stops`, `itineraryItems`, `checklistCategories`, `checklistItems`, `expenses`, `documents`),
  più `invites/{code}` e `trips/{tripId}/private/invite` (`{code, expiresAt}`: il codice attivo,
  scritto insieme all'invito, solo per l'organizzatore). Campi con i nomi di Drift, date
  `Timestamp`, importi interi.
- Codice di invito: 8 caratteri senza quelli ambigui, vale 7 giorni, uno attivo per viaggio.
  Sul telefono la copia in `app_settings`; aprendo Membri l'organizzatore lo rilegge dal cloud.

## Modello dei dati (prima versione)
Le tabelle sincronizzate (viaggi, membri, tappe, voci, categorie, voci della checklist, spese,
documenti) hanno anche `pushedAt?`, solo locale: l'ultimo `updatedAt` inviato. Schema Drift 14.
- `Trip`: id, title, destination, startDate, endDate, timeZone, baseCurrency, coverImage?, archivedAt?, sharedAt?, accountUid?, remoteRemovedAt?
  - `sharedAt` (quando è stato condiviso), `accountUid` (con quale account) e `remoteRemovedAt`
    (tolto o eliminato da un altro) restano sul telefono, come `pushedAt`
  - si modifica da Altro → Impostazioni del viaggio; la valuta non cambia se ci sono spese
  - archiviato (`archivedAt`): sezione "Archiviati" dell'elenco, si apre e si usa normalmente
  - eliminato: cancellazione morbida del viaggio e di tutte le sue righe; i file di documenti e scontrini tolti dal telefono
- `Member`: id, tripId, uid, displayName, role (`organizer` | `participant`); chiave {tripId, id},
  con `id` uguale all'uid di Firebase
  - entrare in un viaggio vale già come adesione
- `Stop` (tappa): id, tripId, name, lat?, lng?, arrivalDate, departureDate, notes
- `ItineraryItem`: id, tripId, date, startMinutes? (minuti dalla mezzanotte, ora locale del viaggio),
  title, place, notes, kind (`activity` | `transport` | `stay`)
  - la tappa di un giorno si ricava dalle date (vedi `docs/superpowers/specs/2026-12-08-itinerario-design.md`)
- `ActivityParticipant`: itemId, memberId (chi partecipa a cosa; non ancora nel codice)
- `ChecklistItem`: id, tripId, categoryId, title, dueDate?, assigneeId?, done, completedAt?, position
- `ChecklistCategory`: id, tripId, name, kind (`preparation` | `during`), position, sortMode (`due` | `manual`)
  - due per viaggio, fisse ("Preparazione viaggio" e "Durante il viaggio"); `name` contiene il valore di `kind`
- `Expense`: id, tripId, amountMinor, currency, baseAmountMinor, fxRateToBase, fxRateDate,
  fxSource (`identity` | `ecb` | `market` | `manual`), fxProvisional (cambio di riserva: si aggiorna da solo quando c'è rete), category (`food` | `transport` | `lodging` | `activities` | `shopping` | `other`),
  date, note?, receiptFileName? (relativo alla cartella `receipts/`), kind (`expense` | `settlement`, cioè un rimborso), payerId?, split?, addedBy?
  - `payerId` (uid di chi ha pagato) e `split` si usano solo nei viaggi condivisi
  - `split`: testo JSON con `payerName`, `mode` (`equal` | `amounts` | `shares`) e `members`
    ordinati per `id` (`id`, `name`, più `amountMinor` nella valuta pagata o `shares` da 1 in su)
  - divisione esatta: ogni quota per difetto, i centesimi avanzati a chi ha pagato; il saldo è
    pagato meno quote (somma sempre 0); i conti sono in `lib/features/expenses/data/balances.dart`
  - un rimborso è una spesa pagata da chi dà e divisa tutta su chi riceve, nella valuta del
    viaggio (cambio 1, categoria `other`); non entra in totali, percentuali e cambi provvisori
  - `addedBy` (uid): messo alla creazione nei viaggi condivisi, e alla prima condivisione sulle
    righe mai inviate; dopo non cambia mai
  - importi interi in unità minori; il cambio è un `double` (un rapporto); convertito con `.round()`
  - niente tabella `ExpenseShare`: la divisione sta nella riga della spesa, così pagatore e
    divisione si sincronizzano insieme
- `FxRate`: id, fromCurrency, toCurrency, rateDate, rate (cambi BCE e di mercato salvati, uno per coppia e giorno: riserva offline)
- `Document`: id, tripId, title, kind (`pdf` | `image`),
  fileName (relativo alla cartella `documents/` dell'app, es. `<id>.pdf`), itemId? (voce dell'itinerario collegata), checklistItemId? (voce della checklist collegata), expiresAt? (non usato per ora), shared, addedBy?
  - `shared`: comune (visibile ai membri) o personale, di default personale; `addedBy` come nelle spese
- `Proposal` / `Vote`: proposta di tappa o di attività e voti del gruppo, con la decisione dell'organizzatore

## Struttura delle cartelle
```
lib/
  main.dart
  app/            # MaterialApp, router, tema, localizzazione
  core/           # database Drift, sincronizzazione, utilità (uuid, date, soldi), widget comuni
  features/
    trips/        # elenco viaggi, crea e modifica viaggio
    today/        # schermata "Oggi"
    itinerary/    # tappe e giorni
    checklist/
    expenses/
    documents/
    members/      # condivisione: membri, inviti, ingresso con il codice
    proposals/
  l10n/           # file .arb
test/
```
Ogni funzionalità ha due sottocartelle:
- `data/`: tabelle, repository e provider;
- `ui/`: schermate e widget.

## Configurazione di Firebase (una volta)
- Console Firebase: progetto con server in Europa; **Authentication → Email/Password attivo**
  (senza, l'accesso risponde "Qualcosa è andato storto"); template delle email in italiano.
- App iOS `it.didone.planny`: `GoogleService-Info.plist` va **aggiunto al target Runner nel
  progetto Xcode** (non basta copiarlo in `ios/Runner/`). Senza, l'app parte senza account e
  la console di sviluppo stampa "Firebase non avviato: …".
- Il file **non è in git** (`.gitignore`, il repository è pubblico): su un Mac nuovo va riscaricato
  dalla console Firebase e messo in `ios/Runner/` (il progetto Xcode lo include già).
- **Firestore è attivo:** database `(default)` in `europe-west8` (Milano), modalità produzione,
  piano Spark (gratuito, niente Cloud Functions: i controlli li fanno le regole).
- Pubblicare regole e indici (serve `firebase login`, lo fa Davide):
  `firebase deploy --only firestore --project <id del progetto Firebase di Davide>`.
  Di proposito non c'è `.firebaserc`: passare sempre `--project`; l'emulatore resta su
  `demo-planny`. Ogni modifica a `firestore.rules` va ripubblicata.
- Indici (`firestore.indexes.json`): un'eccezione a campo singolo sul collection group `members`,
  campo `uid` (serve a trovare i propri viaggi).

## Navigazione
- Avvio: **I miei viaggi** (elenco, più il pulsante "Nuovo viaggio"); in alto a destra il pulsante **Account** (accesso facoltativo: l'app funziona anche senza). Alla prima apertura la **schermata iniziale** (Accedi, Crea account, Continua come ospite), ricordata nella tabella `app_settings`.
- Dentro un viaggio, barra in basso con: **Oggi · Itinerario · Checklist · Spese · Altro**.
  In "Altro" ci sono documenti, proposte (più avanti), **Condividi viaggio** (dopo la condivisione:
  **Membri**, `/trips/:tripId/members`) e impostazioni del viaggio (modifica, archivia, elimina;
  chi non è l'organizzatore ha "Esci dal viaggio" al posto di "Elimina", e anche in fondo a Membri).
- In I miei viaggi, in alto, l'icona **Entra con un codice** (foglio dal basso).

## Piano di lavoro
1. **Base:**
   - dipendenze, struttura delle cartelle, tema chiaro e scuro, localizzazione italiana;
   - router con l'elenco viaggi e la barra in basso con schermate segnaposto;
   - database Drift con la tabella `Trip`;
   - creare un viaggio e vederlo nell'elenco anche dopo il riavvio dell'app.
2. Itinerario: tappe e giorni, poi la mappa (fatti). Mappa offline rimandata a più avanti:
   per ora l'app si usa con internet (progetto nella specifica della mappa, passo 3).
3. Checklist, documenti offline, schermata "Oggi".
4. Spese in più valute e saldi (fatti, comprese le spese di gruppo:
   `docs/superpowers/specs/2026-12-28-spese-di-gruppo-design.md`).
5. Firebase: login con email e password (fatto; `AuthService` in `lib/core/auth/`, Firebase dietro, finto nei test; senza `GoogleService-Info.plist` l'app parte senza account), inviti e sincronizzazione (fatti), poi proposte e voti, notifiche. I file di documenti e scontrini (Firebase Storage) non si sincronizzano ancora. Accedi con Apple prima dell'App Store.

## Convenzioni
- **Design: tutto ciò che si crea o si modifica segue Material Design 3** (componenti, colori dai
  ruoli del `ColorScheme`, scala tipografica, forme, spazi, movimento). Regola decisa da Davide il
  13/12/2026. Le regole pratiche sono in `docs/design/linee-guida.md`.
- **Regola dei dettagli** (26/12/2026): ciò che si muove si muove intero, e ciò che compare
  sotto o intorno ha la stessa forma (stessi angoli, nessun residuo di colore). Vale anche per
  le schermate già fatte; animazioni tra le pagine in `docs/design/linee-guida.md` §7b.
- **Revisione di design** (29/12/2026): dopo ogni passo che tocca l'interfaccia (`lib/**/ui/`,
  il tema, `lib/core/widgets/`), dopo la revisione del codice e prima di chiedere a Davide di
  provare, far girare l'agente `revisore-design` (`.claude/agents/revisore-design.md`). Gli errori
  di conformità chiari si correggono subito; le proposte di design si portano a Davide, che sceglie.
- Esegui `flutter analyze` e `dart format .` prima di dire che un passo è finito.
- Aggiungi test per la logica: calcolo dei saldi, conversione di valuta, date.
- **Regole di Firestore** (`firestore.rules`): si provano con `tool/test_rules.sh`, che avvia
  l'emulatore (progetto finto `demo-planny`, nessun accesso al progetto vero) e lancia
  `flutter test test/firestore_rules`. Serve una volta `brew install openjdk@25 firebase-cli`.
  Con un normale `flutter test` quei test si saltano. Ogni regola nuova: un caso permesso e uno negato.
- Non aggiungere pacchetti senza spiegare perché servono e chiedere conferma.
- Simulatore iOS: `flutter run` spesso fallisce con 'requires minimum platform version 15.5'
  (Flutter riscrive il pacchetto dei plugin generato con iOS 15.0 dopo averlo corretto).
  Metodo che funziona sempre: `flutter build ios --simulator --debug`, poi
  `flutter run -d <simulatore> --use-application-binary build/ios/iphonesimulator/Runner.app`.
