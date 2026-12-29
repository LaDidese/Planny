# Spese di gruppo: chi ha pagato, divisione, saldi

## Perché
Davide usa Planny in gruppo, a partire dal viaggio in Giappone. Ognuno paga
qualcosa, spesso in yen. A fine viaggio, o durante, il gruppo deve sapere chi
è in credito, chi è in debito e chi deve dare quanto a chi, senza tenere i
conti a parte.

Tutti nel gruppo usano Planny (decisione di Davide, 28/12/2026). Le persone
delle spese sono quindi i **membri del viaggio**: niente persone aggiunte a mano.

## Obiettivi
- Nei viaggi condivisi ogni spesa dice **chi ha pagato** e **tra chi si divide**:
  in parti uguali (di default tutti) o con importi diversi.
- **Saldi** nella valuta del viaggio: per ogni persona, quanto è in credito o in debito.
- **Chi dà a chi**: il minor numero possibile di passaggi di soldi per pareggiare.
- **Segna come rimborsato**: registra un rimborso che azzera il debito.
- Ogni telefono fa **esattamente** gli stessi conti, al centesimo.

## Non obiettivi
- Persone senza l'app, o aggiunte solo con il nome.
- Pagamenti veri, link a PayPal, Satispay e simili.
- Più persone che pagano la stessa spesa (si fanno due spese).
- Budget, "quanto resta", grafici per persona.
- Viaggi non condivisi: non cambiano.

## Anti-obiettivi
Il lavoro è fallito, anche se funziona, se:
- due telefoni mostrano saldi diversi per gli stessi dati;
- un rimborso cambia i totali spesi o le percentuali per categoria;
- un membro uscito fa sparire o sbagliare i conti degli altri;
- il modulo della spesa diventa più lento da compilare per chi paga e divide
  tra tutti, che è il caso più comune: deve bastare l'importo, come oggi.

## Vincoli
- Le regole di CLAUDE.md:
  - importi interi in unità minori, mai `double` per i soldi;
  - l'interfaccia legge solo Drift;
  - cancellazione morbida;
  - la regola dei dettagli;
  - Material 3;
  - testi italiani in ARB.
- La sincronizzazione fa vincere la **riga intera** con `updatedAt` più recente
  (`lib/core/sync/`). Chi ha pagato e la divisione devono cambiare insieme.
- Un membro uscito o tolto si cancella davvero nel cloud
  (`FirestoreRemoteStore.deleteMember`).
  - Sui telefoni che lo conoscevano resta come riga cancellata in `members`
    (`SyncEngine._dropMissingMembers`).
  - Un telefono che entra dopo non ne sa niente: non conosce né il suo id
    né il suo nome.
- Regole di Firestore: ogni regola nuova ha un caso permesso e uno negato in
  `test/firestore_rules`.

## Approcci considerati
1. **Divisione dentro la riga della spesa (scelto).**
   - Due colonne nuove su `expenses`, sincronizzate con il resto della riga:
     - `kind`: `expense` | `settlement`;
     - `split`: un testo JSON.
   - Vantaggi:
     - chi ha pagato e la divisione viaggiano sempre insieme: due modifiche
       contemporanee non possono mescolare due divisioni;
     - niente raccolta nuova nel cloud né regole nuove per le righe.
   - Costo: la divisione non si interroga in SQL. Serve solo per i conti, che
     si fanno in Dart sulle spese del viaggio, come già i totali.
2. **Tabella `ExpenseShare` separata** (quella del modello in CLAUDE.md).
   - È più "da database", ma ogni quota sarebbe una riga sincronizzata da
     sola. Se Davide e Marco modificano la stessa spesa insieme, potrebbero
     restare quote di tutte e due le versioni, con una somma sbagliata.
   - Servirebbero anche una raccolta, un codec e delle regole nuove.
   - Scartato per questo.
3. **Rimborsi in una tabella `settlements` a parte.**
   - È più pulito da leggere, ma serve un'altra raccolta sincronizzata.
   - Scartato a favore di `kind = settlement` (approccio 1). Un rimborso da
     A a B è matematicamente una "spesa" pagata da A e divisa tutta su B,
     quindi i saldi non hanno casi speciali. Basta escluderlo da totali,
     percentuali e cambi.

CLAUDE.md va aggiornato: `ExpenseShare` non diventa una tabella.

## Cosa vede Davide

### Modulo della spesa (solo nei viaggi condivisi)
Sotto l'importo, due righe nuove:

```
Pagato da        Davide (tu)        ›
Diviso tra       Tutti (4) · in parti uguali   ›
```

- **Pagato da**: di default chi crea la spesa. Toccando la riga si apre
  l'elenco dei membri attivi.
- **Diviso tra**: di default tutti i membri attivi, in parti uguali. Toccando
  la riga si apre un foglio con:
  - un elenco di membri con una casella ciascuno (almeno uno spuntato);
  - un selettore **Parti uguali / Quote / Importi diversi**.
    - Con **Quote** (idea presa da Splitwise, scelta di Davide il 28/12/2026),
      ogni persona spuntata ha un contatore − 1 + (minimo 1): una coppia vale 2,
      chi mangia il doppio vale 2. Accanto a ognuno si vede quanto gli tocca.
    - Con **Importi diversi**, ogni persona spuntata ha un campo importo nella
      **valuta pagata**.
    - In fondo, "Restano X" oppure "Troppo di X". Si salva solo quando la
      somma è esatta.
- Chi riempie solo l'importo e salva ottiene "pagato da me, diviso tra tutti
  in parti uguali". Il modulo non è più lento di oggi.
- Le **spese di prima della condivisione** (`payerId` nullo) si aprono con
  "Pagato da: nessuno". Restano fuori dai saldi finché qualcuno non sceglie
  chi ha pagato.
  - Se si sceglie, la divisione di default è tra tutti i membri attivi.

### Schermata Spese
- Nei viaggi condivisi c'è una scheda **Saldi** sotto il riepilogo:

  ```
  Saldi
  Davide   +42,10 €
  Marco    −30,00 €
  Giulia   −12,10 €
  Vedi chi dà a chi ›
  ```

  - Se ci sono spese senza chi ha pagato, compare una riga: "2 spese senza chi
    ha pagato: non contano". Toccandola, l'elenco filtra quelle spese.
- La scheda Saldi mostra anche **"La tua parte del viaggio: X"**: quanto hai
  consumato tu (la somma delle tue quote nelle spese che contano, rimborsi
  esclusi), non quanto hai pagato. Idea presa da Splitwise.
- **Elenco delle spese:**
  - ogni spesa mostra in piccolo "Pagato da Marco";
  - accanto, cosa ti riguarda (idea presa da Splitwise): "Hai prestato X" se hai
    pagato tu (il totale meno la tua quota), "Devi X" se hai una quota e ha
    pagato un altro, niente se non ti riguarda; per un rimborso "Hai dato X" o
    "Hai ricevuto X". Una spesa da sistemare non mostra niente;
  - i rimborsi hanno un'icona diversa e il testo "Marco → Davide · rimborso";
  - un rimborso non entra nel totale del giorno.
- Il **riepilogo** (totale e percentuali per categoria) ignora i rimborsi.

### Pagina Saldi (`/trips/:tripId/expenses/balances`)
- In alto i saldi di ognuno, come nella scheda.
- Sotto, **Chi dà a chi**:

  ```
  Marco  → Davide   30,00 €   [Segna come rimborsato]
  Giulia → Davide   12,10 €   [Segna come rimborsato]
  ```

- **Segna come rimborsato** apre una conferma con l'importo modificabile, per
  un rimborso parziale. La conferma crea una spesa con:
  - `kind = settlement`;
  - pagato da chi dà;
  - divisa tutta su chi riceve;
  - valuta del viaggio, cambio 1, categoria `other`, data di oggi.
- Un rimborso si modifica o si elimina dall'elenco come una spesa: si apre un
  modulo ridotto con chi dà, chi riceve, importo e data.
- Tutti a zero: "Siete pari".

### Uscire o togliere un membro con un saldo aperto
- La conferma di **Esci dal viaggio** e di **Togli** aggiunge una riga, per
  esempio: "Marco deve ancora 30,00 € al gruppo" (o "Il gruppo deve ancora
  30,00 € a Marco"; per sé "Devi ancora … al gruppo" / "Il gruppo ti deve ancora …").
- **Non blocca:** decide l'utente.

## Regole dei conti

### Formato di `split` (JSON in una colonna `TEXT`)
```json
{"payerName":"Davide","mode":"equal","members":[{"id":"uidA","name":"Davide"},{"id":"uidB","name":"Marco"}]}
{"payerName":"Davide","mode":"amounts","members":[{"id":"uidA","name":"Davide","amountMinor":1500},…]}
{"payerName":"Davide","mode":"shares","members":[{"id":"uidA","name":"Davide","shares":2},…]}
```

- **`amountMinor`**: è nella **valuta pagata** (`currency`), e la somma è
  uguale ad `amountMinor` della spesa.
- **`shares`**: intero da 1 in su, solo in modo `shares`.
- **`name`**: il nome al momento del salvataggio, per i telefoni che non
  conoscono più quel membro (vedi "Membri usciti"). Se il membro è
  conosciuto, si mostra il suo nome attuale.
- **Ordine dei membri:** l'elenco si salva ordinato per `id`, così due telefoni
  scrivono lo stesso testo.
- **`payerName`:** il nome di chi ha pagato al momento del salvataggio, per la
  stessa ragione (in un rimborso chi dà non è tra le quote). *Scelta mia.*
  Esempio completo:
  `{"payerName":"Davide","mode":"equal","members":[…]}`.
- Il modulo scrive **sempre** `split` insieme a `payerId`, quindi chi entra dopo
  non finisce nelle spese vecchie.
- **`payerId` impostato ma `split` nullo o illeggibile** (può arrivare solo da
  un telefono con una versione vecchia): la spesa **non conta** nei saldi, come
  quelle senza pagatore, e compare nella riga "N spese da sistemare: non
  contano". Aprendola, il modulo propone tutti i membri attivi. *Scelta mia:*
  "i membri attivi adesso" darebbe conti diversi su telefoni diversi.

### Quote nella valuta del viaggio
Ogni spesa ha già `baseAmountMinor`. Le quote si ricavano da lì, in interi:

- **Divisione esatta** (decisione di Davide, 28/12/2026): ognuno deve la sua
  parte esatta al centesimo, arrotondata per difetto. I centesimi che avanzano
  li paga **chi ha pagato**, anche se non è tra le persone della divisione.
  Così nessuno paga più degli altri e la somma dei saldi resta 0.
- **`equal`:** `baseAmountMinor ÷ n`, arrotondato per difetto.
  - Esempio: 100,00 € tra 3 → 33,33 ciascuno; il centesimo che avanza resta a
    chi ha pagato (la sua quota è 33,34, o 0,01 se non è nella divisione).
- **`amounts`:** ogni quota è `amountMinor_i × base ÷ amount`, arrotondata per
  difetto; i centesimi che avanzano vanno a chi ha pagato. La somma è sempre
  esattamente `baseAmountMinor`.
- **`shares`:** ogni quota è `shares_i × base ÷ (somma delle quote)`,
  arrotondata per difetto; i centesimi che avanzano vanno a chi ha pagato.
  - Esempio: 100,00 € con Davide 2 e Marco 1 → 66,66 e 33,33; il centesimo
    resta a chi ha pagato.
- Le quote si ricalcolano ogni volta da `baseAmountMinor`. Quando un cambio
  provvisorio si aggiorna da solo, le quote lo seguono.

### Saldo di una persona
saldo = (somma di `baseAmountMinor` delle spese che ha pagato)
        − (somma delle sue quote)

- Il calcolo conta spese e rimborsi non cancellati, con `payerId` impostato.
- La somma dei saldi è sempre 0. Se non lo è, è un errore e va testato.

### Chi dà a chi
Per ridurre i passaggi si fa così:
1. si prende chi ha il debito più grande e chi ha il credito più grande;
2. il primo paga al secondo il minimo tra i due importi;
3. si ripete finché tutti sono a zero.

- A parità di importo vince l'ordine di `id`, così il risultato è uguale su
  ogni telefono.
- È una funzione pura in `expense_summary.dart` (o in un file `balances.dart`
  accanto), con test.

### Membri usciti
- I saldi includono chiunque compaia come pagatore o nelle quote, anche se non
  è più membro.
- Il nome si cerca in quest'ordine:
  1. membro attivo;
  2. riga cancellata in `members`;
  3. `name` salvato in `split`;
  4. "Ex membro".
- Gli ex membri non si possono scegliere in spese nuove. Restano in quelle
  vecchie e in "Chi dà a chi", con il nome in grigio.
- **Riaprire una spesa con un ex membro** (*scelta mia*):
  - nel foglio "Diviso tra" l'ex membro compare spuntato e in grigio: si può
    togliere, ma una volta tolto non si rimette;
  - un ex membro che ha pagato resta come pagatore; si può cambiare con un
    membro attivo, non rimettere;
  - la divisione salvata **non si ricostruisce mai** dai membri attuali:
    cambiando solo l'importo restano le stesse persone. Così la quota di chi
    è uscito non passa di nascosto agli altri.

## Dati
- **Schema 14:** `expenses` riceve due colonne.
  - `kind`: testo, `expense` | `settlement`, default `expense`.
  - `split`: testo, può essere nullo.
  - Le righe esistenti non cambiano (`kind = expense`, `split = null`).
- **Trigger di `updatedAt`:** la migrazione verifica che si attivi anche sulle
  colonne nuove (sono colonne normali, sincronizzate).
- **Codec:** `kind` e `split` si aggiungono alla riga.
  - Nel cloud `split` resta una **stringa**. Così il JSON è identico su ogni
    telefono e la riga intera vince come oggi.
  - Una riga senza `kind` vale `expense`.
  - Un `split` illeggibile si tratta come assente e non ferma la ricezione.
- **Regole di Firestore:**
  - `kind`, se c'è, è `'expense'` o `'settlement'`;
  - `split`, se c'è, è una stringa lunga al massimo 10 000 caratteri;
  - un caso permesso e uno negato per ciascuna.
  - Le regole non controllano che `payerId` sia un membro: un membro uscito
    resta nelle spese vecchie.
  - **Telefoni con la versione vecchia** (*scelta mia*): la 0.12 riscrive la
    spesa intera senza `kind` e `split`, anche da sola quando aggiorna un
    cambio provvisorio. Una regola rifiuta l'aggiornamento di una spesa che
    aveva `kind` o `split` se li toglie (caso permesso e caso negato). La
    modifica del telefono vecchio resta lì come "respinta", e nel cloud il
    rimborso resta un rimborso. In più, prima di usare le spese di gruppo,
    tutti aggiornano l'app (nota nel piano di prova).
- **Repository:** il repository delle spese salva pagatore e divisione insieme
  all'importo, in una sola scrittura.
  - Totali, percentuali, totale del giorno e aggiornamento dei cambi
    provvisori ignorano `kind = settlement`.
  - I rimborsi sono nella valuta del viaggio, quindi non hanno cambi provvisori.

## Lasciato a chi costruisce
- La forma precisa dei fogli, con componenti M3 come nel resto dell'app (vedi
  `docs/design/linee-guida.md`).
- I nomi delle classi e dove vive la funzione dei saldi, purché sia pura e
  testata.
- Le animazioni, secondo la regola dei dettagli.
