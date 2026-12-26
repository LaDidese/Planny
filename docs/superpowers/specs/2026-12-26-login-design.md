# Login con email e password

## Perché
Davide vuole condividere un viaggio con altre persone, averlo in comune e
proporre attività. Il primo dei tre lavori (login → condivisione e
sincronizzazione → proposte e voti) è l'account: senza sapere chi è chi non
si può condividere. Questo progetto copre **solo il login**.

## Decisioni (con Davide, 26/12/2026)
- Accesso con **email e password** (Firebase Authentication). "Accedi con
  Apple" richiede l'Apple Developer Program a pagamento: arriverà prima
  dell'App Store (obbligatorio se c'è un altro accesso).
- Pacchetti nuovi approvati: `firebase_core`, `firebase_auth`.
- **Login facoltativo**: l'app funziona come oggi senza account; l'account
  servirà per condividere. I viaggi sul telefono restano dopo l'accesso e
  dopo l'uscita.

## Cosa vede Davide
- In **I miei viaggi**, a destra del titolo grande, un pulsante tondo:
  senza account l'icona `account_circle_outlined`; con l'account un cerchio
  con l'iniziale del nome (`primaryContainer`). Apre la pagina **Account**.
- **Account, senza accesso**: modulo "Accedi" (email, password, "Accedi"),
  sotto "Password dimenticata?" e "Non hai un account? Registrati".
  "Registrati" mostra il modulo con **nome** (come ti vedranno gli altri),
  email, password (almeno 8 caratteri), "Crea account".
- **Password dimenticata?**: dialogo con l'email (precompilata se scritta),
  "Invia"; poi messaggio "Ti abbiamo mandato un'email per reimpostare la
  password" (anche se l'email non esiste: non si rivela chi è registrato).
- **Account, con accesso**: nome ed email, "Modifica nome", "Esci" (con
  conferma: "I viaggi restano su questo telefono"), "Elimina account"
  (rosso; richiesto da Apple per l'App Store) con la password per
  conferma; i viaggi restano sul telefono.
- Errori in italiano, sotto il modulo: email o password non corretti; email
  già registrata; email non valida; password troppo corta; nessuna
  connessione; troppi tentativi (riprova più tardi).
- Senza rete: chi ha già fatto l'accesso resta dentro (Firebase ricorda
  l'accesso sul telefono); registrarsi e accedere richiedono la rete.

## Vincoli
- Material 3 secondo `docs/design/linee-guida.md`; testi negli ARB.
- Firebase dietro un'interfaccia (`AuthService`, come `FxRateSource`): nei
  test un servizio finto, nessuna rete.
- `Firebase.initializeApp()` in `main` prima di `runApp`; la configurazione
  sta in `ios/Runner/GoogleService-Info.plist` (scaricato da Davide dalla
  console Firebase, progetto con server in Europa). Android più avanti.
- Nessuna modifica al database locale in questo progetto.
- Nelle richieste ai servizi solo ciò che serve (nome, email, password
  verso Firebase Auth).

## Approcci considerati
- **Email e password** (scelto): pronto in Firebase, va sul simulatore,
  nessun account a pagamento.
- Link magico via email: servono i domini associati di iOS (account Apple a
  pagamento). Escluso per ora.
- Codice a 6 cifre via email: servono Cloud Functions (fatturazione attiva)
  e un servizio di invio email. Escluso.

## Non fa parte di questo progetto
- Condivisione, inviti, sincronizzazione, membri, proposte.
- Verifica dell'email, Accedi con Apple, Android.

## Lasciato a chi costruisce
- Struttura della pagina Account (una pagina con i due moduli che si
  scambiano, M3); validazione dei campi prima di chiamare Firebase.

## Aggiunta (Davide, 26/12/2026): schermata iniziale
- Alla prima apertura, prima di I miei viaggi: nome dell'app, a cosa serve,
  a cosa serve l'account, e tre pulsanti: **Accedi** (pieno), **Crea
  account** (tonale), **Continua come ospite** (testo).
- Accedi / Crea account aprono il modulo della pagina Account; fatto
  l'accesso si entra nell'app.
- Non compare più dopo una scelta: "ospite" o un accesso riuscito. Uscire
  dall'account non la fa tornare. Senza Firebase configurato non compare.
- La scelta si ricorda nel database locale (tabella `app_settings`,
  schema v11), nessun pacchetto nuovo.
