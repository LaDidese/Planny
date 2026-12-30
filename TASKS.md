# Planny — cose da fare

Lista aggiornata al 28/12/2026 (versione v0.12.0).

## 1. Adesso: condivisione e sincronizzazione
Piano: `docs/superpowers/plans/2026-12-26-condivisione.md`, eseguito con un revisore a ogni passo.
- [x] Passo 1: schema 12 (membri, colonne di sincronizzazione, categorie deterministiche)
- [x] Passo 2: strumenti e regole di Firestore
- [x] Passo 3: RemoteStore e codifica delle righe
- [x] Passo 4: SyncEngine (invio e ricezione)
- [x] Passo 5: FirestoreRemoteStore e avvio del sincronizzatore
- [x] Passo 6: condividere un viaggio e pagina Membri
- [x] Passo 7: entrare con un codice
- [x] Passo 8: uscire, essere tolti, eliminazione, cambio di account
- [x] Passo 9: documenti personali e comuni
- [x] Passo 10: regole online, prova su due simulatori, documentazione
  - [x] Database Firestore creato (Milano), `firebase login` fatto, regole e indice pubblicati
- [x] Dopo la revisione: "Esci dal viaggio" anche in Membri, codice d'invito leggibile dall'organizzatore su ogni telefono, nuovo codice dopo "Togli", viaggi che tornano da soli con lo stesso account
- [x] Chiave iOS di Firebase limitata all'app `it.didone.planny` (29/12/2026) e a 4 servizi (Firestore, Identity Toolkit, Token Service, Installations); chiave del browser limitata ai siti `*.firebaseapp.com` e `*.web.app` del progetto e a 2 servizi (serve alla pagina "reimposta la password")

## 2. Dopo la condivisione
- [x] Spese di gruppo: chi ha pagato, divisione (parti uguali, quote, importi diversi), saldi, rimborsi e avviso del saldo aperto (`payerId`, `split`)
  - [x] Regole di Firestore pubblicate e prova con due account fatta (0.13.0, 29/12/2026); tutti i telefoni del gruppo vanno aggiornati
- [ ] Proposte e voti (`lib/features/proposals` è vuota)
- [ ] Notifiche (Cloud Messaging)
- [ ] Lingua inglese (oggi c'è solo l'italiano)
- [ ] File di documenti e scontrini nel cloud (Firebase Storage); oggi degli altri arriva solo la riga
- [ ] Piccole cose rimaste dalla condivisione:
  - stato della sincronizzazione per viaggio, non per account;
  - "Viaggio non trovato" se il viaggio sparisce mentre è aperto;
  - aggiornare tutti i telefoni dell'organizzatore alla stessa versione (con una build vecchia il codice d'invito sugli altri può essere vecchio);
  - nome del luogo e etichetta dei documenti in una riga sola: l'etichetta può essere tagliata

## 3. Obbligatorie prima dell'App Store
- [ ] Accedi con Apple (serve l'Apple Developer Program)
- [ ] Sostituire il radar RainViewer (solo uso personale), es. Rainbow.ai
- [ ] Server Photon nostro per la ricerca dei luoghi
- [ ] Registrare la licenza OFL di Roboto Flex nel `LicenseRegistry`

## 4. Funzioni rimandate
- [ ] Mappa offline (passo 3 della specifica della mappa)
- [ ] Budget del viaggio, "quanto resta", "speso oggi" in Oggi
- [ ] Copiare la checklist da un altro viaggio
- [ ] "Condividi → Planny" (Share Extension)
- [ ] VoiceOver: "Sposta su/giù" al posto del trascinamento nella checklist
- [ ] Android: rotazione dei telefoni e app in generale

## 5. Da controllare sul telefono vero
- [ ] "Annulla" del messaggio in basso forse sotto il pulsante "Nuovo viaggio" (soprattutto iPad)
- [ ] Emoji incollate nel simulatore viste come quadratini (causa non chiara)

## 6. Piccole correzioni aperte
### Spese
- [ ] "Nessuna connessione" anche quando il servizio non ha il cambio
- [ ] Data dell'ultimo cambio sbagliata di un giorno a ovest di UTC
- [ ] 10 secondi di attesa con un wifi a pagamento (pagina di accesso)
- [ ] Nessun nuovo tentativo al ritorno dal modulo
- [ ] Attese a turni fissi nei test
- [ ] "Inverti" tiene il numero ma ne cambia il significato
- [ ] "27.000" nella finestra del cambio letto come 27
### Viaggi
- [ ] Calendario limitato a ±5/10 anni per i viaggi vecchi
- [ ] Nessun messaggio se archiviare o eliminare non riesce
- [ ] Doppio tocco su Elimina apre due finestre
- [ ] Modulo di modifica in caricamento infinito se il viaggio non c'è più
- [ ] Riga "Archiviati" senza stato aperto/chiuso per VoiceOver
### Varie
- [ ] Radar che si aggiorna anche nelle schede nascoste
- [ ] Spazi scritti a mano invece dei valori del tema
- [ ] Alcuni test deboli
- [ ] Il pulsante Windy schiaccia la barra di avanzamento
