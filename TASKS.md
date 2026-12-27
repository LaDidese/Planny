# Planny — cose da fare

Lista aggiornata al 27/12/2026 (versione v0.11.3, ramo `condivisione`).

## 1. Adesso: condivisione e sincronizzazione
Piano: `docs/superpowers/plans/2026-12-26-condivisione.md`, eseguito con un revisore a ogni passo.
- [ ] Passo 1: schema 12 (membri, colonne di sincronizzazione, categorie deterministiche)
- [ ] Passo 2: strumenti e regole di Firestore
- [ ] Passo 3: RemoteStore e codifica delle righe
- [ ] Passo 4: SyncEngine (invio e ricezione)
- [ ] Passo 5: FirestoreRemoteStore e avvio del sincronizzatore
- [ ] Passo 6: condividere un viaggio e pagina Membri
- [ ] Passo 7: entrare con un codice
- [ ] Passo 8: uscire, essere tolti, eliminazione, cambio di account
- [ ] Passo 9: documenti personali e comuni
- [ ] Passo 10: regole online, prova su due simulatori, documentazione
  - **Davide:** creare il database Firestore nella console e fare `firebase login`
- [ ] **Davide:** limitare la chiave iOS di Firebase nella console (il repository è pubblico)

## 2. Dopo la condivisione
- [ ] Spese di gruppo: chi ha pagato, divisione tra persone, saldi (`payerId`, `ExpenseShare`)
- [ ] Proposte e voti (`lib/features/proposals` è vuota)
- [ ] Notifiche (Cloud Messaging)
- [ ] Lingua inglese (oggi c'è solo l'italiano)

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
