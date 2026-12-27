# Condivisione: membri, inviti e sincronizzazione

## Perché
Davide vuole usare Planny in gruppo, per esempio nel viaggio in Giappone: tutti
vedono e modificano lo stesso itinerario, la stessa checklist e le stesse spese,
anche senza rete, e i telefoni si allineano quando la rete c'è. È il secondo dei
tre lavori (login → **condivisione e sincronizzazione** → proposte e voti).

Questo progetto copre: **membri, inviti, sincronizzazione delle righe del
database e regole di sicurezza di Firestore**. Non copre i file (documenti e
scontrini), che arrivano con il lavoro successivo, né proposte, voti e notifiche.

## Decisioni di Davide (26/12/2026)
- **Strada A:** l'app continua a leggere e scrivere **solo sul database del
  telefono** (Drift). Firestore fa da "postino": un sincronizzatore manda le
  righe cambiate e scrive in Drift quelle arrivate dagli altri.
- **Conflitti: vince la riga più recente** (per `updatedAt`), la riga intera.
- **Documenti: ognuno tiene i propri.** I documenti personali non lasciano mai il
  telefono; si condividono solo quelli comuni (per esempio la prenotazione
  dell'hotel).

## Approcci considerati
| Approccio | Pro | Contro |
|---|---|---|
| **A. Drift + Firestore come postino** (scelto) | rispetta la regola "l'interfaccia legge solo dal database locale"; schermate invariate; offline come oggi | il sincronizzatore è nostro e va provato bene |
| B. Firestore come database principale | niente sincronizzatore | riscrivere schermate e repository, perdere Drift, tutti i viaggi nel cloud |
| C. Servizio pronto (PowerSync/Supabase) | sincronizzazione pronta | servizio nuovo, a pagamento oltre una soglia, si lascia Firebase |

Dentro A, "vince il più recente" sulla **riga intera** invece che campo per
campo: più semplice; se due persone senza rete cambiano campi diversi della
stessa voce, una modifica si perde. Si potrà passare al campo per campo dopo.

## Obiettivi
1. L'organizzatore condivide un viaggio e invita con un **codice**.
2. Chi ha il codice (con un account) entra e il viaggio compare in I miei viaggi.
3. Ogni modifica di un membro arriva agli altri, anche se fatta senza rete
   (appena torna la rete).
4. Solo i membri di un viaggio possono leggerlo o scriverlo nel cloud: lo
   garantiscono le regole di Firestore, provate con test automatici.

## Non obiettivi
- File di documenti e scontrini (lavoro successivo, con Firebase Storage).
- Proposte, voti, notifiche push.
- Backup dei viaggi non condivisi o sincronizzazione fra i propri dispositivi:
  un viaggio va nel cloud **solo quando lo si condivide**.
- Interfaccia per "chi ha pagato" e "incaricato" (`payerId`, `assigneeId`) e
  saldi fra membri: arrivano con le spese di gruppo. Le tabelle
  `ActivityParticipant` ed `ExpenseShare` del modello di CLAUDE.md non esistono
  ancora nel codice e restano fuori.
- Togliere la condivisione a un viaggio, o passare il ruolo di organizzatore a
  un altro membro. L'organizzatore non può uscire: può solo eliminare il viaggio.
- Link cliccabili per gli inviti (servono i link universali di iOS e quindi
  l'Apple Developer Program a pagamento).

## Da evitare (anti-obiettivi)
- Un documento personale che finisce nel cloud, anche per errore o per un caso
  limite: è il fallimento peggiore.
- Un viaggio leggibile da chi non ne è membro.
- Righe raddoppiate dopo la sincronizzazione (per esempio due copie delle
  categorie fisse della checklist).
- Schermate che aspettano la rete o si bloccano senza rete.

## Vincoli
- Regole sui dati di CLAUDE.md: UUID generati sul telefono, `createdAt`,
  `updatedAt`, `deletedAt` in UTC, cancellazione morbida, importi interi.
- Material Design 3 e regola dei dettagli per ogni schermata nuova.
- Piano Firebase **Spark** (gratuito): niente Cloud Functions; tutto quello che
  va controllato lato server lo fanno le regole di sicurezza.
- Pacchetti nuovi solo con l'OK di Davide (vedi sotto).

## Pacchetti e strumenti (da approvare)
- **`cloud_firestore`** (pacchetto dell'app): il database di Firebase. Indispensabile.
- **Strumenti sul Mac, solo per i test** (non entrano nell'app):
  - Java (JDK 25, con Homebrew: `brew install openjdk@25`; firebase-tools 16 non accetta Java prima della 25), richiesto
    dall'emulatore di Firestore;
  - Firebase CLI (`brew install firebase-cli`), per l'emulatore e per
    pubblicare le regole. Pubblicare le regole richiede `firebase login`, che fa
    Davide.
- Niente pacchetto per il pannello di condivisione: il codice si mostra grande
  con il pulsante **Copia** (gli appunti sono già in Flutter). Il pannello di
  condivisione di iOS (`share_plus`) si può aggiungere dopo, se serve.

## Come funziona per l'utente

### Condividere
- In **Altro** del viaggio, una nuova voce **Condividi viaggio** (sopra le
  impostazioni). Senza account porta alla pagina Account con il messaggio
  "Per condividere serve un account".
- La prima volta: conferma "Condividi «Giappone 2027»? Il viaggio andrà online
  e chi ha il codice potrà vederlo e modificarlo. I documenti personali restano
  solo su questo telefono." Poi il viaggio va nel cloud e compare la pagina
  **Membri**.
- Pagina **Membri** (da Altro, dopo la condivisione): elenco dei membri (nome,
  "Organizzatore"), il **codice di invito** grande con **Copia** e la scadenza
  ("Vale fino al 2 gen"), **Nuovo codice** (invalida il precedente).
  L'organizzatore può **togliere** un membro (con conferma). Ogni membro che non
  è l'organizzatore ha **Esci dal viaggio** (con conferma).
- Codice: 8 caratteri senza quelli ambigui (niente 0/O, 1/I/L), valido **7
  giorni**, uno attivo per viaggio, usabile da più persone finché non scade o
  non si genera un codice nuovo.
- Chi è uscito o è stato tolto può rientrare con un codice valido.

### Entrare
- In **I miei viaggi**, un'azione **Entra con un codice** (nel menu o accanto a
  "Nuovo viaggio": scelta del costruttore, coerente con M3). Senza account porta
  ad Account.
- Si scrive il codice; se è valido il viaggio si scarica e si apre. Errori
  chiari: "Codice non valido o scaduto", "Sei già in questo viaggio",
  "Serve la rete per entrare".
- Il nome mostrato agli altri è il nome dell'account; se è vuoto si chiede
  prima ("Come ti chiami?") e si salva nell'account. Se poi si cambia il nome
  dell'account, ognuno aggiorna la propria riga in `members` di tutti i suoi
  viaggi condivisi.
- Entrare avviene in due tempi: prima si scrive la propria riga in `members`
  (con il codice nel campo `inviteCode`, che resta lì), poi si scarica il
  viaggio, che le regole permettono di leggere solo da quel momento.

### Usare
- Tutti i membri modificano tutto (itinerario, tappe, checklist, spese,
  documenti comuni, impostazioni del viaggio tranne quelle qui sotto).
- Solo l'organizzatore: invitare, togliere membri, **eliminare** il viaggio
  (per tutti). Gli altri hanno "Esci dal viaggio".
- Archiviare resta **personale**: ognuno archivia il viaggio per sé.
  (`archivedAt` non si sincronizza.)
- Un segno discreto nell'elenco e in Altro dice che il viaggio è condiviso
  (icona "persone"), e se ci sono modifiche non ancora inviate perché manca la
  rete ("In attesa di rete"). Nessuna schermata aspetta la rete.

### Documenti
- Ogni documento ha **Personale / Comune**. Nei viaggi non condivisi non si vede.
  Nei viaggi condivisi il modulo del documento ha un interruttore **Visibile a
  tutti** (spento di default). Quando si condivide un viaggio, tutti i documenti
  già presenti sono personali.
- Dei documenti comuni degli altri arriva la riga senza il file: si vede il
  titolo con "File sul telefono di Marco" e non si apre (i file arrivano col
  lavoro successivo). Lo stesso per lo scontrino di una spesa di un altro.

### Uscire, essere tolti, eliminazione
- Uscendo dal viaggio, o se l'organizzatore ti toglie, o se lo elimina: il
  viaggio **sparisce dal telefono** (cancellazione morbida locale e file tolti,
  come l'eliminazione di oggi), con un messaggio la prima volta che si apre
  l'elenco ("Non fai più parte di «Giappone 2027»"). Da quel momento il
  sincronizzatore lo ignora. Le righe che quel membro aveva aggiunto restano
  agli altri.
- **Uscire dall'account** (decisione di Davide): i viaggi condivisi **restano
  sul telefono in pausa**. Si vedono e si usano come prima; le modifiche restano
  in attesa (segno "In pausa: accedi per sincronizzare"). Rientrando con **lo
  stesso account** il sincronizzatore riparte e manda quello che è stato fatto
  nel frattempo. Se sullo stesso telefono entra **un altro account**, i viaggi
  condivisi del primo spariscono dal telefono (come quando si esce dal viaggio,
  file e documenti personali compresi, e le modifiche non inviate si perdono);
  prima di accedere con l'altro account l'app avvisa: "Su questo telefono ci
  sono viaggi condivisi di un altro account: accedendo spariranno da qui."

## Come funziona dentro

### Dati locali (Drift, schema 12)
- Tabella nuova **`members`** (`SyncColumns` + `tripId`, `uid` dell'account
  Firebase, `displayName`, `role` `organizer` | `participant`). Per un membro,
  l'`id` è uguale al `uid` dell'account (così un membro è unico per viaggio e le
  regole lo trovano dall'utente): eccezione voluta alla regola "UUID v4".
- `trips`: `sharedAt` (quando è stato condiviso; null = solo sul telefono),
  `accountUid` (l'account con cui è stato condiviso o in cui si è entrati: il
  sincronizzatore lavora solo sui viaggi dell'account attuale) e
  `remoteRemovedAt` (tolto o eliminato dagli altri).
- `documents`: `shared` (bool, default false) e `addedBy` (uid, nullable).
- `expenses`: `addedBy` (uid, nullable) per "scontrino sul telefono di…".
- Ogni tabella sincronizzata: **`pushedAt`** (nullable). Una riga è "da
  inviare" quando `pushedAt` è null o minore di `updatedAt`. Una riga arrivata
  dal cloud si scrive con `pushedAt = updatedAt`, così non si rimanda indietro.
- **Categorie fisse della checklist:** il loro `id` diventa **deterministico**
  (UUID v5 di `tripId` + `kind`, con uno spazio dei nomi fisso scritto nel
  codice), così due telefoni che le creano da soli producono la stessa riga
  invece di due. La migrazione allo schema 12 dà il nuovo id alle categorie di
  **tutti** i viaggi e aggiorna le voci collegate (`checklist_items.categoryId`).

### Cosa si sincronizza
- Sì: `trips` (tranne `archivedAt`), `members`, `stops`, `itinerary_items`,
  `checklist_categories`, `checklist_items`, `expenses`, `documents` con
  `shared = true`.
- No: `documents` personali, `fx_rates` (cache dei cambi), `app_settings`, i
  file.
- Un documento che passa da comune a personale: nel cloud si scrive come
  cancellato (`deletedAt`) e gli altri lo tolgono; sul telefono di chi l'ha
  aggiunto resta. Se torna comune si riscrive con `deletedAt` vuoto e un
  `updatedAt` più recente, e ricompare agli altri (vince il più recente).

### Firestore
```
trips/{tripId}                      campi del viaggio + updatedAt/deletedAt
trips/{tripId}/members/{uid}        un documento per membro (id = uid)
trips/{tripId}/{tabella}/{rowId}    stops, itineraryItems, checklistCategories,
                                    checklistItems, expenses, documents
invites/{code}                      { tripId, createdBy, expiresAt }
trips/{tripId}/private/invite       { code, expiresAt } (codice attivo, solo
                                    per l'organizzatore; aggiunto il 27/12)
```
- Date come `Timestamp`, importi come interi, nomi dei campi uguali a quelli di
  Drift.
- I viaggi di un utente si trovano con una query "collection group" su
  `members` con `uid == utente`.

### Sincronizzatore
- Parte quando c'è un account e almeno un viaggio condiviso con
  `accountUid` uguale a quell'account; si ferma uscendo dall'account.
- **Invio:** guarda le righe "da inviare" dei viaggi condivisi e le scrive a
  gruppi (batch, al massimo 500 scritture ciascuno, limite di Firestore); dopo
  la conferma imposta `pushedAt`. La prima condivisione manda tutte le righe
  del viaggio (tranne i documenti personali) nello stesso modo. Riparte dopo una modifica
  locale (con un breve ritardo per raggruppare), all'avvio e al ritorno in primo
  piano.
- **Ricezione:** ascolta le raccolte dei viaggi condivisi; per ogni riga
  arrivata la scrive in Drift solo se il suo `updatedAt` è più recente di quello
  locale (a parità vince quella già sul telefono). Le cancellazioni sono righe
  con `deletedAt`.
- La copia offline di Firestore resta attiva (aiuta a ripartire), ma
  l'interfaccia non la legge mai.
- Limite noto: si confrontano gli orologi dei telefoni; uno sbagliato di poco
  può far vincere la modifica sbagliata. Un orologio avanti di più di un giorno
  è respinto dalle regole (vedi sotto) e l'app mostra "Controlla data e ora del
  telefono".

### Regole di sicurezza (il punto più importante)
- `trips/{tripId}` e le sottoraccolte: lettura e scrittura solo se esiste
  `trips/{tripId}/members/{request.auth.uid}`.
- `members/{uid}`:
  - creazione del primo membro (organizzatore) solo da chi crea il viaggio;
  - creazione di sé stessi come `participant` solo con un `inviteCode` valido
    (esiste `invites/{code}` per quel viaggio e non è scaduto);
  - cancellazione: sé stessi (uscire) o l'organizzatore (togliere);
  - nessuno cambia il proprio ruolo.
- `invites/{code}`: lo crea o cancella solo l'organizzatore del viaggio; si può
  leggere un singolo codice (per entrare) ma non elencarli.
- `trips/{tripId}/private/invite`: legge e scrive solo l'organizzatore; si
  scrive nella stessa scrittura di `invites/{code}` e deve indicare un invito
  di quel viaggio (solo `code` ed `expiresAt`). Serve a mostrare e a
  cancellare il codice da un altro telefono dello stesso organizzatore.
- Eliminare il viaggio (`deletedAt` su `trips/{tripId}`): solo l'organizzatore.
- **Campi che nessuno può cambiare dopo la creazione:** `id`, `tripId`,
  `createdAt`, `addedBy` (alla creazione deve essere l'utente stesso),
  `members.uid` e `members.role`. Si controlla con
  `diff().affectedKeys()`.
- `updatedAt` non può essere più di **un giorno** avanti rispetto all'ora del
  server (`request.time`).
- **Viaggio eliminato:** si legge ancora solo il documento `trips/{tripId}`
  (così i telefoni scoprono che è stato eliminato); tutte le sottoraccolte
  diventano illeggibili e non scrivibili. Le righe restano su Firestore (senza
  Cloud Functions non si cancellano in blocco), protette dalle regole.
- Tutto il resto è negato.
- Le regole stanno in `firestore.rules` nel repository e si provano con
  l'emulatore: per ogni regola un caso permesso e uno negato (non membro, membro
  tolto, codice scaduto, codice di un altro viaggio, partecipante che prova a
  diventare organizzatore, partecipante che elimina il viaggio).

## Test
- **Regole:** test con l'emulatore di Firestore (vedi sopra).
- **Sincronizzatore:** test in Dart con **due database Drift in memoria** e un
  cloud finto in memoria dietro un'interfaccia (`RemoteStore`), come per
  `AuthService` e `FxRateSource`: modifiche incrociate, stessa riga modificata
  su due telefoni, rete che cade a metà invio, cancellazioni, documento
  personale che non deve mai arrivare al cloud finto, categorie fisse senza
  doppioni.
- **Schermate:** condividere, entrare con un codice, membri, uscire.

## Lasciato al costruttore
- Dove esattamente mettere "Entra con un codice" in I miei viaggi (M3).
- Dimensione dei gruppi di invio e ritardo prima dell'invio.
- Come mostrare "In attesa di rete" senza disturbare.
- Struttura dei file in `lib/core/sync/` e `lib/features/members/`.

## Domande aperte
Nessuna.
