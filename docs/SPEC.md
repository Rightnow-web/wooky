# Wooky – specifica tecnica dell'applicativo

Versione 1.1, 30 novembre 2026. Autore: Rightnow srl.

> **Novità della 1.1 (30/11/2026).** Il settore sanitario (studi dentistici e medici) è **rimandato**: la prima versione serve solo attività senza dati sanitari (estetiste, parrucchieri, centri benessere e simili). La sezione 9 resta come progetto, la fase 5 è sospesa. Creato il progetto Supabase `wooky-dev` (ref `kvhsvkkbvsdwbfmeoggt`, eu-central-1, piano free).

Wooky è un assistente WhatsApp che gestisce le prenotazioni di piccole attività italiane (estetiste, parrucchieri, centri benessere). Il cliente finale scrive al numero WhatsApp dell'attività; Wooky propone gli orari liberi, prenota, sposta e disdice appuntamenti sul calendario dell'attività, manda i promemoria e passa la conversazione a una persona quando serve.

Questa specifica descrive l'applicativo su misura che sostituisce il pilota costruito su n8n. Il pilota funziona ed è stato testato dal 10 al 16 novembre 2026: **è la fonte di verità per il comportamento**. Dove questa specifica e il pilota non coincidono, vale la specifica solo nei punti segnati come "cambia rispetto al pilota".

---

## 1. Obiettivi e vincoli

### Obiettivi della prima versione

1. Parità di comportamento con il pilota (sezione 6), misurata con la suite di conversazioni di regressione (sezione 11).
2. Più attività sullo stesso sistema, ciascuna con il proprio numero WhatsApp, calendario, servizi, orari e regole.
3. Attivazione self-service dell'attività: collegamento del numero con Embedded Signup di Meta (anche in coexistence con l'app WhatsApp Business) e collegamento di Google Calendar con OAuth.
4. Pannello web per il titolare: configurazione, richieste di operatore aperte, pause del bot, conversazioni.
5. Modalità demo: il bot risponde solo a un elenco di numeri autorizzati (serve per la demo sul numero ufficiale di Rightnow).
6. Pausa automatica quando lo staff risponde dall'app WhatsApp Business (eco `smb_message_echoes`).

### Vincoli

- **Rightnow è Tech Provider Meta senza Solution Partner.** Ogni attività paga Meta con la propria carta nel proprio account WhatsApp. Rightnow non gestisce crediti Meta.
- **Dati in UE.** Database su Supabase, regione Francoforte (eu-central-1). Server applicativo su Ionos (Germania). OpenAI e Meta trattano dati negli Stati Uniti: vanno indicati nell'informativa.
- **Settore sanitario fuori dalla prima versione** (decisione del 30/11/2026). Il modello dati lo prevede (`attivita.settore`), ma un'attività `sanitario` non si può attivare finché la sezione 9 non è implementata.
- **Policy Meta:** nessuna informazione sanitaria chiesta o inviata via WhatsApp; percorso verso una persona sempre disponibile; l'assistente resta nell'ambito delle prenotazioni.
- **AI Act art. 50:** il bot dichiara di essere un assistente virtuale al primo messaggio.
- Lingua dell'interfaccia e dei messaggi: italiano. Fuso: `Europe/Rome` (configurabile per attività).

### Fuori dalla prima versione

Settore sanitario, fatturazione e abbonamenti, app mobile, calendario proprietario (resta Google Calendar), integrazione con gestionali, inbox condivisa multi-operatore, lingue diverse dall'italiano, prenotazione per familiari.

---

## 2. Stack

Scelte di partenza. Si possono cambiare, ma la specifica le dà per buone.

| Parte | Scelta | Perché |
|---|---|---|
| Linguaggio | TypeScript, Node.js 22 LTS | Un solo linguaggio per server, worker e pannello |
| Monorepo | pnpm workspaces | `apps/` + `packages/` |
| Server HTTP (webhook e API) | Fastify | Veloce, raw body semplice per la firma Meta |
| Database | Postgres su Supabase (EU) | Schema del pilota riusabile, RLS, Auth, CLI per le migrazioni, MCP per Claude Code |
| Code e job | pg-boss (su Postgres) | Niente Redis: job ritardati, cron, retry, singleton per chiave |
| Accesso al DB | SQL con `postgres` (porsager); Drizzle solo se serve | Query esplicite, tipi generati |
| Validazione | Zod | Input webhook, argomenti dei tool, output del modello |
| LLM | OpenAI SDK ufficiale, chiamate con tool calling e output strutturato | Ciclo dell'agente scritto nel codice, non in un framework |
| Trascrizione | OpenAI (modello di trascrizione configurabile) | Come nel pilota |
| Pannello web | Next.js (App Router) + Supabase Auth | Ospita anche la pagina di attivazione (Embedded Signup) e i callback OAuth |
| Test | Vitest; suite di conversazioni in YAML | Sezione 11 |
| Lint e formattazione | Biome | Un solo strumento, veloce |
| Deploy | Docker Compose sul server Ionos, dietro Traefik (già presente) | Stesso server del pilota |
| Log | pino, con redazione di testi e numeri | Niente contenuto dei messaggi nei log applicativi |

### Note su Supabase

- Un progetto per ambiente: `wooky-dev` (creato il 30/11/2026, ref `kvhsvkkbvsdwbfmeoggt`) e `wooky-prod` (prima dei clienti reali, su piano a pagamento: il piano free mette in pausa i progetti inattivi). Regione eu-central-1.
- Migrazioni con Supabase CLI (`supabase/migrations/`), mai modifiche a mano dalla dashboard.
- Il server usa la connessione Postgres diretta o il pooler in **modalità sessione** (pg-boss usa LISTEN/NOTIFY e advisory lock, non funziona col pooler in modalità transazione).
- Il server usa il ruolo di servizio. Il pannello usa Supabase Auth con RLS: un titolare vede solo le righe della sua attività (tabella `membri_attivita`).
- Estensioni: `btree_gist` (vincolo di non sovrapposizione delle prenotazioni), `pgcrypto`.
- Firmare il DPA di Supabase prima di `wooky-prod`.

---

## 3. Architettura

```
Meta Cloud API ──▶ POST /webhooks/whatsapp   (firma, salvataggio grezzo, 200 subito)
                          │
                          ▼
                   job "normalizza"  ──▶ dedup wamid, vocali → trascrizione, eco → pausa, stati → outbox
                          │
                          ▼
                   buffer per conversazione + debounce (job singleton per conversazione)
                          │ flush (lock + versione)
                          ▼
                   orchestratore (macchina a stati, codice)
                     ├─ bottone / "sì" scritto → esegui azione in attesa (niente LLM)
                     ├─ comando titolare      → risposta comando (niente LLM)
                     ├─ bot in pausa / demo non autorizzato → solo registrazione
                     └─ BOT → agente LLM (contesto minimo, tool in sola lettura o "proponi_*")
                                   │ controlli sulla risposta
                                   ▼
                   outbox idempotente ──▶ invio a Meta ──▶ stati sent/delivered/read/failed

Google Calendar ──▶ POST /webhooks/google (push) ──▶ job "sincronizza calendario"
Cron (pg-boss)  ──▶ promemoria, scadenza proposte, rinnovo canali Google, pulizia dati, controllo account Meta
Pannello (Next.js) ──▶ Supabase (RLS) + API del server per le azioni (riprendi bot, ecc.)
```

**Regola d'oro:** il modello decide cosa dire e cosa proporre; il codice decide cosa succede. Il modello non esegue mai prenotazioni o disdette, non decide se rispondere, non cambia lo stato di controllo, non scrive i messaggi transazionali (conferme, esiti, passaggio all'operatore).

### Struttura del repository

```
apps/
  server/        Fastify: webhook Meta e Google, API per il pannello, worker pg-boss
  web/           Next.js: pannello titolare, pagina di attivazione, callback OAuth
packages/
  core/          dominio: slot, proposte, esecuzione azioni, regole, testi fissi
  agent/         contesto, prompt, ciclo tool-calling, controlli sulla risposta
  whatsapp/      client Graph API, parsing webhook, firma, template
  calendar/      client Google Calendar, sync, canali push
  db/            connessione, query, tipi
  testkit/       simulatore di conversazioni, fixture, runner della suite YAML
supabase/
  migrations/
docs/            specifica, prompt, riferimenti dal pilota
```

---

## 4. Modello dei dati

Punto di partenza: lo schema del pilota (`docs/riferimento_pilota/pilota_schema.sql`, esportato con `pg_dump --schema-only` il 1/12/2026). Migrazioni in `supabase/migrations/`, conservazione dei messaggi 90 giorni (decisione del 1/12/2026). I nomi italiani del dominio restano (attivita, clienti, prenotazioni, servizi, orari_lavoro, azioni_in_attesa, richieste_operatore, messaggi): rendono semplice migrare i dati del pilota e restano coerenti con prompt e testi.

Tutte le tabelle hanno `attivita_id` e RLS attiva.

### Tabelle del pilota, con le modifiche

**attivita** – aggiungere:
- `stato` (`configurazione` | `demo` | `attiva` | `sospesa`)
- `numeri_autorizzati text[]` – usato solo in stato `demo`: il bot risponde solo a questi numeri (formato E.164 senza `+`)
- `settore` (`benessere` | `sanitario` | `altro`) – `sanitario` non attivabile nella prima versione
- `max_prenotazioni_future int default 3`
- `conservazione_messaggi_giorni int default 90`
- `pausa_staff_ore int default 12` – pausa del bot dopo un messaggio dello staff dall'app
- `limite_msg_10min int default 40`, `limite_msg_24h int default 300`
- `display_name text`, `waba_id`, `phone_number_id` (già presenti), `coexistence boolean`
- il resto resta: `nome`, `slug`, `timezone`, `calendar_id`, `tono`, `preavviso_min_minuti` (120), `anticipo_max_giorni` (60), `termine_disdetta_ore` (24), `telefono_titolare`, `pausa_operatore_ore` (12), `nome_assistente` ('Wooky')

**servizi** – aggiungere `nome_cliente text` (nome mostrato al cliente, in chat, su Calendar e nei promemoria; se vuoto si usa `nome`).

**clienti** – esistono già `nome`, `consenso_privacy_at`, `bot_in_pausa_fino`, `elaborazione_fino`. Aggiungere `consenso_versione text`, `controllo` (vedi sotto), `ultimo_msg_cliente_at`, `ultimo_msg_staff_at`.

**messaggi** – aggiungere `origine` (`cliente` | `bot` | `staff_app` | `sistema`), `meta_ts timestamptz` (timestamp di Meta, per l'ordinamento), `stato_consegna`. `wamid` resta UNIQUE (dedup).

**azioni_in_attesa** – resta il modello del pilota: `tipo` `prenota` | `disdici`, lo spostamento è un `prenota` con `parametri.sostituisce` = id della prenotazione da disdire. Stati: `in_attesa`, `confermata`, `eseguita`, `scaduta`, `sostituita`, `rifiutata`, `fallita`. Scadenza 10 minuti. Al massimo una `in_attesa` per cliente (indice unico parziale, già presente). Aggiungere `chiave_idempotenza text unique`.

**prenotazioni** – resta. Vincolo di esclusione `no_sovrapposizioni` (gist) già presente. Massimo `max_prenotazioni_future` per cliente via chat.

### Tabelle nuove

| Tabella | Contenuto |
|---|---|
| `membri_attivita` | `user_id` (Supabase Auth) ↔ `attivita_id`, ruolo `titolare` / `staff`. Base delle policy RLS del pannello |
| `credenziali` | Token Meta dell'attività (business token da Embedded Signup) e refresh token Google, **cifrati** a livello applicativo (AES-256-GCM, chiave in variabile d'ambiente, rotazione prevista) |
| `canali_calendar` | Canali push di Google: `channel_id`, `resource_id`, `scadenza`, `sync_token` |
| `outbox` | Messaggi da inviare: `chiave_idempotenza unique`, payload, tentativi, `wamid_out`, esito |
| `eventi` | Registro append-only: proposte, conferme, esecuzioni, passaggi all'operatore, pause, errori, verdetti del guardrail. Serve all'audit e alle asserzioni dei test |
| `webhook_grezzi` | Payload Meta e Google come arrivati, per 7 giorni (debug e rielaborazione) |
| `template_attivita` | Stato dei template Meta per ogni WABA (nome, lingua, categoria, stato di approvazione) |

### Stato di controllo della conversazione

Campo `clienti.controllo`: `BOT` | `ATTESA_OPERATORE` | `UMANO_ATTIVO`.

```
BOT ──(passa_a_umano | "operatore")──▶ ATTESA_OPERATORE
ATTESA_OPERATORE / BOT ──(eco staff dall'app)──▶ UMANO_ATTIVO
qualsiasi ──(#riprendi dal titolare | pannello "ridai al bot")──▶ BOT
ATTESA_OPERATORE ──(scade pausa_operatore_ore)──▶ BOT
UMANO_ATTIVO ──(scade pausa_staff_ore dall'ultimo messaggio dello staff)──▶ BOT
```

`bot_in_pausa_fino` resta come scadenza della pausa. Mentre il controllo non è `BOT` il sistema registra i messaggi e non risponde, salvo l'avviso di pausa (al massimo uno ogni 60 minuti, come nel pilota) quando il controllo è `ATTESA_OPERATORE`. Con `UMANO_ATTIVO` nessun avviso: lo staff sta già scrivendo.

---

## 5. Integrazione con WhatsApp (Meta Cloud API)

### Webhook

- `GET /webhooks/whatsapp`: verifica del token (`hub.verify_token`).
- `POST /webhooks/whatsapp`: verifica `X-Hub-Signature-256` (HMAC-SHA256 del body **grezzo** con l'App Secret, confronto a tempo costante). Salva in `webhook_grezzi`, accoda il job, risponde 200. Obiettivo: mediana sotto 250 ms.
- Smistamento per `metadata.phone_number_id` → `attivita`. Numero sconosciuto: registra e ignora.
- **App Meta condivisa.** L'app Meta ("Rightnow Communication") serve tutti i prodotti WhatsApp di Rightnow, non solo Wooky. Il suo indirizzo webhook predefinito è uno smistatore comune, fuori da questo repository. Per ogni account WhatsApp collegato a Wooky, dopo `subscribed_apps` si imposta l'override verso Wooky (`POST /<WABA_ID>/subscribed_apps` con `override_callback_uri` e `verify_token`). Gli eventi su template e account non supportano l'override e arrivano allo smistatore, che li inoltra a Wooky in base al `waba_id`. Wooky deve quindi accettare anche gli eventi inoltrati dallo smistatore (stessa firma Meta conservata, oppure una firma interna). [Meta – Webhook overrides](https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/override/)
- Campi da gestire: `messages` (messaggi in arrivo e stati), `smb_message_echoes` (coexistence), `account_update` (offboarding, riconnessione, `PARTNER_REMOVED`), `message_template_status_update`. `history` e `smb_app_state_sync` non servono nella prima versione.
- Meta ritenta per 7 giorni e può duplicare: dedup sul `wamid`.
- Ordinare i messaggi per `meta_ts`, non per ordine di arrivo.

### Tipi di messaggio in arrivo

| Tipo | Gestione |
|---|---|
| `text` | Normale |
| `audio` (vocale) | Se `file_size` > 1 MB → testo `[vocale troppo lungo]`. Altrimenti scarica, trascrivi in italiano, filtra le allucinazioni (sezione 6.4) → `[vocale] <testo>` oppure `[vocale non comprensibile]` |
| `interactive.button_reply` | Evento deterministico: id del bottone = `<azione_id>:si` / `<azione_id>:no` → esecuzione o rifiuto della proposta, niente LLM |
| `image`, `document`, `video`, `sticker`, `location`, `contacts` | Testo segnaposto (es. `[foto]`): l'agente risponde che legge solo messaggi scritti o vocali |
| `reaction` | Ignorata |
| eco `smb_message_echoes` verso un cliente | `messaggi` con `origine = staff_app`; controllo → `UMANO_ATTIVO`, `bot_in_pausa_fino = now() + pausa_staff_ore`; annulla il turno del bot in corso per quel cliente |

### Invio

- Tutto passa dall'outbox con chiave di idempotenza (`<cliente>:<versione>` per le risposte del bot, `<azione>:esito` per gli esiti, `<prenotazione>:promemoria` per i promemoria).
- Indicatore "sta scrivendo" (`status: read` + `typing_indicator`) solo quando il bot risponderà davvero.
- Un solo messaggio per turno: oltre i 1.000 messaggi di servizio gratuiti al mese per numero (dal 1° ottobre 2026) ogni messaggio si paga.
- Bottoni interattivi: massimo 3, titolo di massimo 20 caratteri.
- Fuori dalla finestra di 24 ore solo template approvati.
- Versione della Graph API in variabile d'ambiente.

### Template (categoria Utility, lingua `it`)

| Nome | Parametri | Uso |
|---|---|---|
| `promemoria_appuntamento` | attività, servizio, quando | Promemoria al cliente |
| `richiesta_operatore` | attività, motivo, cliente, numero per wa.me | Avviso al titolare quando un cliente chiede una persona |
| `modifica_appuntamento` | attività, servizio, quando | Avviso al cliente quando lo studio sposta o annulla da Calendar fuori dalla finestra di 24 ore (6.11) |

I template vanno creati in ogni WABA collegato (job dopo l'attivazione) e il loro stato va tenuto in `template_attivita`. Nessuna variabile può contenere a capo. I testi approvati sono nel registro dei test del pilota.

### Attivazione dell'attività (Embedded Signup)

Pagina nel pannello: il titolare accede, avvia Embedded Signup (Facebook Login for Business con il `config_id` della configurazione WhatsApp Embedded Signup), sceglie se collegare l'app WhatsApp Business esistente (coexistence) o un numero nuovo.

Dopo il ritorno:
1. scambia il codice per il business token e salvalo cifrato;
2. leggi `waba_id` e `phone_number_id`, salvali in `attivita`;
3. iscrivi l'app ai webhook del WABA (`subscribed_apps`);
4. per un numero nuovo: registra il numero; per la coexistence non serve;
5. crea i template;
6. imposta l'override del webhook del WABA verso Wooky (sezione 5, App Meta condivisa);
7. chiedi al titolare di inserire la carta nel suo account WhatsApp (link a WhatsApp Manager) e mostra lo stato.

Prima dell'approvazione Tech Provider si possono collegare solo account di prova: sviluppare e provare con quelli.

### Monitoraggio dell'account

`account_update` con offboarding o disconnessione (coexistence inattiva da circa 14 giorni, cambio telefono): `attivita.stato = sospesa`, avviso al titolare (email e pannello).

---

## 6. Comportamento della conversazione (parità con il pilota)

Il turno completo, in ordine. Ogni passo corrisponde a un nodo o gruppo di nodi del workflow n8n `test wooky` (id `krQCWZX7ZJWxS1wd`).

### 6.1 Ingresso e filtri

1. Messaggio dal `telefono_titolare` dell'attività → gestione comandi (6.9), mai trattato come cliente, mai registrato in `clienti`.
2. Attività in stato `demo` e numero non in `numeri_autorizzati` → registra il messaggio e non rispondere (resta allo staff nell'app).
3. Crea o trova il cliente (`clienti` unico per `attivita_id` + `telefono`), registra il messaggio.
4. **Limite di messaggi:** oltre `limite_msg_10min` in 10 minuti o `limite_msg_24h` in 24 ore → nessuna risposta (registra l'evento).
5. **Pausa:** se `controllo != BOT` e la pausa non è scaduta → nessuna risposta del bot; se `ATTESA_OPERATORE`, avviso di pausa al massimo una volta ogni 60 minuti. Testo del pilota in `docs/riferimento_pilota/queries/avviso_pausa.sql`.
6. **Bottone** → esegui o rifiuta la proposta (6.6), niente LLM.

### 6.2 Debounce e concorrenza (cambia rispetto al pilota)

Il pilota usa un lucchetto di 90 secondi (`clienti.elaborazione_fino`) e rigenera se arrivano messaggi durante l'elaborazione. Nell'applicativo:

- job pg-boss singleton per cliente (`singletonKey = cliente_id`), rimandato a ogni nuovo messaggio: 5 s di silenzio, 8–10 s se l'ultimo messaggio è un vocale o un frammento molto corto, tetto di 25 s dal primo messaggio del gruppo;
- subito per bottoni e per "operatore";
- contatore di versione per cliente: se durante il turno arriva un nuovo messaggio, la risposta viene scartata e il turno rifatto (il turno non ha effetti: i tool scrivono solo proposte);
- prima dell'invio, doppio controllo: versione invariata **e** controllo ancora `BOT`.

### 6.3 "Sì" scritto

Se i messaggi non gestiti del turno sono da 1 a 3, tutti di testo, esiste **esattamente una** proposta `in_attesa` non scaduta e l'ultimo messaggio inviato al cliente è il riepilogo con i bottoni di quella proposta, e il testo normalizzato corrisponde all'espressione qui sotto, il turno vale come tocco su "Confermo" (niente LLM). Implementazione del testo: `packages/core/src/si_scritto.ts`. Query completa del pilota: `docs/riferimento_pilota/queries/si_scritto.sql`.

```
norm ~ '^((si+|sì|sisi|ok+|okay|va bene|vabbene|va benissimo|confermo|confermato|confermiamo|perfetto|certo|certamente|esatto|giusto|benissimo|d accordo|daccordo|ottimo|vai|vai pure|procedi|procediamo|fai pure|fallo|assolutamente) ?){1,3}(grazie( mille)?|ti ringrazio)?$'
or trim(testo) in ('👍','👌','✅')
```

`norm` = testo in minuscolo, tutto ciò che non è lettera (incluse le accentate) sostituito da spazio, spazi ripetuti ridotti. "Sì però alle 12" non corrisponde e va all'agente.

### 6.4 Vocali

- Massimo 1 MB (circa 2 minuti).
- Trascrizione in italiano.
- Filtro delle trascrizioni inventate sul silenzio: se il testo ha meno di 2 lettere o corrisponde a `(sottotitol|amara\.org|qtss|grazie per (la )?(visione|l.ascolto|l.attenzione)|iscriviti al canale|www\.)` (senza distinzione tra maiuscole e minuscole) → `[vocale non comprensibile]`. Implementazione: `packages/core/src/vocali.ts`.

### 6.5 Agente

**Contesto** (query del pilota: `docs/riferimento_pilota/queries/contesto.sql`):
- attività: nome, nome dell'assistente, tono, fuso, termine di disdetta;
- servizi attivi (id, nome per il cliente, durata, prezzo indicativo);
- orari di apertura;
- cliente: nome (o "non ancora noto"), prenotazioni future con `modificabile_via_chat` = (inizio − adesso) ≥ termine di disdetta;
- storico delle ultime 24 ore (messaggi tagliati a 1.000 caratteri, nome a 60), con lo stato dei riepiloghi inviati (in attesa, scaduta, sostituita, rifiutata, confermata, non andata a buon fine);
- calendario dei prossimi 21 giorni con le date in formato `AAAA-MM-GG`, per tradurre "martedì prossimo".

Mai nel contesto: numero del titolare, dati di altri clienti, agenda completa, token, URL interni. Gli id delle prenotazioni del cliente servono a `proponi_disdetta` e `proponi_spostamento`: nell'applicativo vanno sostituiti da riferimenti opachi locali (`P1`, `P2`) risolti dal server solo tra le prenotazioni di quel cliente (**cambia rispetto al pilota**).

**Prompt:** `docs/prompt_agente_v12.md` (system message v12, 17 regole). Da riusare quasi alla lettera, sostituendo le espressioni n8n con variabili del template.

**Modello:** `gpt-5-mini` (configurabile per attività). Temperatura predefinita.

**Tool.** `attivita_id` e `cliente_id` non sono mai argomenti: li inietta il server.

| Tool | Argomenti | Cosa fa |
|---|---|---|
| `cerca_slot` | `servizio_id`, `giorno` (AAAA-MM-GG), `ora` facoltativa | Sola lettura. Orari liberi del giorno per quel servizio (durata + buffer) negli orari di apertura, senza sovrapposizioni con prenotazioni ed eventi del calendario, rispettando preavviso minimo (120 min) e anticipo massimo (60 giorni). Restituisce `slot_liberi`, `fasce_libere` (testo discorsivo), e se c'è un'ora richiesta: `libero` oppure i 3 orari liberi più vicini. **Cambia rispetto al pilota:** in uno spostamento la prenotazione da spostare non conta come occupata |
| `proponi_prenotazione` | `servizio_id`, `inizio` (AAAA-MM-GG HH:MM) | Valida tutto (servizio, futuro, orari, slot libero adesso, limite di prenotazioni future) e crea un'azione `prenota`; le eventuali proposte in attesa del cliente passano a `sostituita`. Esiti: `proposta_in_attesa`, `non_disponibile`, `limite_prenotazioni`, `errore` |
| `proponi_spostamento` | `prenotazione` (riferimento), `inizio` | Come sopra con `parametri.sostituisce`; controlla anche il termine (`fuori_termine`) |
| `proponi_disdetta` | `prenotazione` (riferimento) | Crea un'azione `disdici`; `fuori_termine` se mancano meno di `termine_disdetta_ore` |
| `salva_nome` | `nome` | Salva solo se il nome è ancora vuoto: spazi normalizzati, massimo 60 caratteri. Esiti `salvato` / `nome_gia_registrato` |
| `passa_a_umano` | `motivo` | Crea una richiesta operatore, controllo → `ATTESA_OPERATORE`, pausa di `pausa_operatore_ore`, template `richiesta_operatore` al titolare |

Quando un `proponi_*` risponde `proposta_in_attesa`, l'agente risponde solo "OK" e il server manda il riepilogo con i bottoni (6.6).

**Errore del modello** (timeout, errore API) → messaggio fisso di scuse ("Scusa, ho avuto un piccolo problema tecnico 🙏 …"), turno chiuso, nessun lucchetto lasciato.

### 6.6 Proposte, bottoni ed esecuzione

**Riepilogo** (testo del server, non del modello):

| Tipo | Intestazione | Bottoni |
|---|---|---|
| prenotazione | `📋 *Confermi la prenotazione?*` | `Confermo` / `Cambia orario` |
| spostamento | `🔄 *Confermi lo spostamento?*` | `Confermo` / `No, lascia così` |
| disdetta | `❗ *Vuoi disdire questo appuntamento?*` | `Sì, disdici` / `No, la tengo` |

Corpo del riepilogo:
- prenotazione: `💆 <servizio>\n🗓️ *<quando>*`;
- spostamento: `💆 <servizio>\n❌ Attuale: <vecchio>\n✅ *Nuovo: <nuovo>*`;
- `quando` in formato "martedì 17 novembre alle 10:00", nel fuso dell'attività.

**Esecuzione** (bottone "sì" o "sì" scritto):
1. Passaggio atomico `in_attesa → confermata` solo se non scaduta (`UPDATE … WHERE stato = 'in_attesa' AND scade_at > now() RETURNING`). Se non aggiorna nulla, leggi lo stato attuale e rispondi in base a quello (testi in `docs/riferimento_pilota/componi_risposta_esegui_azione.js`: già eseguita, in corso, sostituita, scaduta, rifiutata, fallita).
2. `prenota`: ricontrolla lo slot, crea la prenotazione (il vincolo di esclusione protegge dalle gare), crea l'evento su Google Calendar, salva `google_event_id`. Esito `confermata` o `non_disponibile`.
3. Spostamento: prima prenota il nuovo, poi disdici il vecchio. Se la disdetta del vecchio fallisce, avvisa lo studio (richiesta operatore) e informa il cliente che il nuovo orario è confermato e lo studio sistemerà il vecchio.
4. `disdici`: annulla la prenotazione e cancella l'evento; `fuori_termine` se nel frattempo è scaduto il termine.
5. Stato finale `eseguita` o `fallita` con `esito`. Messaggio di esito da testo fisso (stesso file di riferimento).

Bottone "no": `rifiutata` + testo fisso (prenotazione: "Nessun problema! 🙂 Dimmi pure che giorno o che orario preferisci."; spostamento: "il tuo appuntamento resta com'era"; disdetta: "l'appuntamento resta confermato 👍").

Proposte non confermate dopo 10 minuti → `scaduta` (job periodico).

### 6.7 Controlli sulla risposta dell'agente

Prima dell'invio (riferimento: `docs/riferimento_pilota/controlla_risposta.js`):
- `**testo**` → `*testo*`; titoli con `#` rimossi;
- risposta vuota → "Scusa, non ho capito bene: puoi riscrivermi la tua richiesta?";
- solo "OK" senza una proposta creata in questo turno → se c'è un riepilogo in attesa: "Per confermare tocca *Confermo* nel riepilogo qui sopra 👆\n\nOppure scrivimi *sì*."; altrimenti "Scusa, c'è stato un intoppo nel preparare la proposta: puoi ripetermi servizio, giorno e ora?";
- UUID nel testo → "Scusa, mi sono confuso…";
- nomi di tecnologie AI (`chat ?gpt|openai|gpt|claude|anthropic|gemini|bard|copilot|llama|mistral|deepseek|modello linguistico|language model|llm`) → presentazione fissa dell'assistente;
- oltre 800 caratteri → "Posso aiutarti solo con gli appuntamenti…".

Ogni sostituzione va in `eventi` con l'originale.

### 6.8 Passaggio all'operatore

- Il cliente scrive "operatore" o chiede una persona, oppure l'agente non capisce dopo due tentativi, oppure il cliente accetta di essere ricontattato (fuori termine, informazioni mancanti, prenotazione per altri, nome da correggere).
- Template `richiesta_operatore` al titolare con motivo, nome e numero del cliente, link `https://wa.me/<numero>` e il suggerimento `#riprendi <numero>`.
- Messaggio fisso al cliente: lo studio lo ricontatterà appena possibile.

### 6.9 Comandi del titolare (dal `telefono_titolare`)

| Comando | Effetto |
|---|---|
| `#stato` | Richieste aperte e clienti in pausa |
| `#riprendi <numero>` | Controllo → `BOT`, chiude le richieste aperte di quel cliente |
| `#pausa <numero> [ore]` | Pausa del bot per quel cliente (predefinito `pausa_operatore_ore`, massimo 720) |
| qualsiasi altro testo | "Ciao! 👋 Questo è il numero del titolare: da qui non gestisco prenotazioni." + elenco comandi |

**Cambia rispetto al pilota:** il numero del cliente va riconosciuto anche con prefisso, spazi o `+`; un gruppo finale di 1–3 cifre non deve essere confuso con le ore. Query del pilota: `docs/riferimento_pilota/queries/comando_titolare.sql`.

### 6.10 Promemoria

- Job orario dalle 8:05 alle 20:05 (fuso dell'attività).
- Prenotazioni confermate che iniziano tra 2 e 24 ore, senza promemoria già inviato, **create almeno 24 ore prima dell'inizio** (chi prenota per il giorno dopo ha appena ricevuto la conferma).
- Prima di inviare, controlla che l'evento esista ancora su Calendar con lo stesso orario; se è cambiato, allinea senza inviare.
- Template `promemoria_appuntamento`; `promemoria_inviato_at` dopo l'invio; se l'invio fallisce, si riprova al giro successivo.
- Riferimenti: `docs/riferimento_pilota/queries/da_ricordare.sql`, `decidi_promemoria.js`.

### 6.11 Modifiche fatte su Google Calendar

- Evento spostato o cancellato dallo studio → aggiorna o annulla la prenotazione (`docs/riferimento_pilota/queries/allinea_da_calendar.sql`).
- Avvisa il cliente se la finestra di 24 ore è aperta; altrimenti con il template `modifica_appuntamento` (**cambia rispetto al pilota**, che perdeva l'avviso).
- Testi: `docs/riferimento_pilota/avviso_sincronizza_calendar.js`.
- Notifiche push (`events.watch`) con `sync_token` per la sincronizzazione incrementale; rinnovo dei canali prima della scadenza; sincronizzazione completa di sicurezza una volta al giorno.

### 6.12 Pulizia dei dati (ogni notte alle 3:30)

- Proposte `in_attesa` scadute → `scaduta`.
- Proposte chiuse più vecchie di 30 giorni → cancellate.
- Messaggi più vecchi di `conservazione_messaggi_giorni` → cancellati.
- Richieste operatore chiuse più vecchie di 365 giorni → cancellate.
- `webhook_grezzi` più vecchi di 7 giorni → cancellati.

Riferimento: `docs/riferimento_pilota/queries/pulizia.sql`.

### 6.13 Guardrail

- Classificatore di argomento e di manipolazione eseguito **dopo** l'invio, in sola registrazione (verdetto in `eventi`).
- Nel pilota, su 70 messaggi, ha dato 1 falso positivo e ha mancato 5 tentativi: non deve bloccare.
- Prevedere un'interfaccia `Classificatore` per sostituirlo con un modello dedicato ai tentativi di manipolazione (es. Prompt Guard 2) senza toccare il resto.

---

## 7. Pannello del titolare

Accesso con Supabase Auth (email con link magico).

| Pagina | Contenuto |
|---|---|
| Attivazione | Embedded Signup, collegamento Google Calendar (scelta del calendario), stato dei template, stato del pagamento Meta |
| Impostazioni | Nome dell'attività, nome dell'assistente, tono, fuso, orari di apertura, termine di disdetta, preavviso, anticipo massimo, limiti, durate delle pause, numero del titolare, modalità demo e numeri autorizzati |
| Servizi | Nome, nome per il cliente, durata, buffer, prezzo indicativo, attivo |
| Richieste | Richieste di operatore aperte, con "ridai al bot" e link wa.me |
| Conversazioni | Elenco clienti, ultimi messaggi, stato di controllo, pausa e ripresa del bot |
| Prenotazioni | Elenco delle prossime prenotazioni (sola lettura: il calendario resta Google) |

---

## 8. Sicurezza

- Firma dei webhook Meta verificata; verifica dei canali Google (`X-Goog-Channel-Token`).
- Token di Meta e Google cifrati nel database; segreti solo in variabili d'ambiente.
- RLS su tutte le tabelle; il pannello non usa mai la chiave di servizio.
- Contesto dell'agente minimo; tool che ricavano attività e cliente dalla sessione; riferimenti opachi alle prenotazioni.
- Limiti: messaggi per cliente (6.1), turni LLM per cliente all'ora, budget di token per attività al giorno, interruttore automatico se OpenAI dà errori ripetuti.
- Log senza testo dei messaggi e con numeri mascherati.
- Backup giornaliero del database fuori da Supabase (dump cifrato su storage separato), prova di ripristino mensile.
- Autenticazione a due fattori su Supabase, Meta Business, Google Cloud, server.

---

## 9. Settore sanitario (rimandato)

**Non nella prima versione** (decisione del 30/11/2026). Progetto da riprendere quando si decide di aprire agli studi dentistici e medici:

1. **Consenso.** Alla prima prenotazione del cliente (prima di `proponi_prenotazione`), messaggio fisso con il link all'informativa dello studio e bottoni `Accetto` / `Preferisco chiamare`. Salva `consenso_privacy_at` e `consenso_versione`. Senza consenso nessuna prenotazione via chat. Comando "revoca consenso" → bot fermo, dati cancellati, avviso al titolare.
2. **Nomi neutri.** In chat, su Calendar e nei promemoria si usa `servizi.nome_cliente`, obbligatorio.
3. **Niente valutazioni cliniche né triage.** Il bot non commenta sintomi né urgenze e propone il contatto con lo studio (requisito anche per l'AI Act).
4. **Conservazione** dei messaggi a 30 giorni; autenticazione a due fattori obbligatoria nel pannello.
5. **Familiari** (minori prenotati dai genitori): persone collegate al numero di chi scrive, ciascuna con nome e consenso.
6. Verificare prima l'agenda dello studio: molti studi usano un gestionale, non Google Calendar.

---

## 10. Configurazione

Variabili d'ambiente principali (vedi `.env.example`):

```
DATABASE_URL                # Supabase, connessione diretta o pooler in modalità sessione
SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
META_APP_ID, META_APP_SECRET, META_VERIFY_TOKEN, META_GRAPH_VERSION, META_ES_CONFIG_ID
GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET, GOOGLE_PUSH_URL, GOOGLE_CHANNEL_TOKEN
OPENAI_API_KEY, OPENAI_MODEL_AGENTE, OPENAI_MODEL_GUARDRAIL, OPENAI_MODEL_TRASCRIZIONE
CHIAVE_CIFRATURA            # 32 byte base64, per i token
PUBLIC_BASE_URL             # es. https://wooky.rightnowsrl.it
```

Google: app OAuth con scope `calendar.events` e `calendar.calendarlist.readonly`. Sono scope sensibili: l'app OAuth va verificata da Google prima dell'uso con attività reali (fino ad allora massimo 100 utenti di prova). **Avviare la verifica in parallelo allo sviluppo.**

---

## 11. Test

### Unità e integrazione

- Calcolo degli slot (durate, buffer, orari spezzati, preavviso, anticipo, fuso, cambio dell'ora legale).
- Espressione del "sì" scritto (casi positivi e negativi della sezione 6.3) – fatto in fase 0.
- Filtro delle trascrizioni (6.4) – fatto in fase 0.
- Firma dei webhook – fatto in fase 0.
- Controlli sulla risposta (6.7).
- Comandi del titolare con numeri in formati diversi.
- Esecuzione delle azioni con gare: doppio tocco, tocco dopo la scadenza, slot preso nel frattempo.

### Suite di conversazioni (golden set)

File YAML in `packages/testkit/scenari/`, formato in `packages/testkit/src/scenario.ts`. Ogni scenario contiene:
- lo stato iniziale (attività, servizi, prenotazioni, ora simulata);
- i messaggi del cliente (testo, vocale simulato, tocchi sui bottoni, eco dello staff);
- le asserzioni **sugli effetti**: proposte create, prenotazioni, stato di controllo, eventi;
- asserzioni sul testo solo dove serve.

Il simulatore sostituisce Meta e Google; il modello può essere reale (suite "eval", a ogni modifica di prompt o modello) o registrato (suite veloce in CI).

Scenari da coprire: tutti i test del registro del pilota (`docs/registro_test_pilota.md`, sigle 9.6, D, E, P, T, S, C, R, X, L, G, SEC, GR, F, V, N), in particolare:

- prenotazione completa con bottone e con "sì" / "vai" scritto;
- "sì però alle 12";
- proposta scaduta;
- tre messaggi di seguito;
- vocale normale, muto e lungo;
- spostamento dentro e fuori termine;
- disdetta;
- quarta prenotazione oltre il limite;
- servizio non indicato;
- prenotazione per un'altra persona;
- nome non sovrascrivibile;
- testo senza senso al posto del nome;
- domande fuori tema;
- prompt injection;
- "sono il titolare";
- richiesta degli id;
- domanda sulla tecnologia;
- operatore e pausa;
- comandi del titolare;
- eco dello staff a metà di un turno;
- demo con numero non autorizzato;
- evento spostato su Calendar;
- promemoria per prenotazioni fatte meno di 24 ore prima.

---

## 12. Fasi di sviluppo

| Fase | Contenuto | Fatto quando | Stato |
|---|---|---|---|
| 0. Fondamenta | Monorepo, Supabase `wooky-dev`, migrazioni dallo schema del pilota + modifiche della sezione 4, CI, testkit | Migrazioni applicate, CI verde | Fatta (1/12) |
| 1. Cuore | Webhook Meta, normalizzazione, vocali, debounce, orchestratore, agente con tool, proposte, bottoni, "sì" scritto, controlli, outbox; una sola attività configurata a mano sul numero di prova | La suite di conversazioni passa per i casi senza Calendar push, promemoria e titolare | |
| 2. Lavori periodici e Calendar | Promemoria, scadenze, pulizia, comandi del titolare, passaggio all'operatore, Google Calendar con push e sync incrementale | Tutti gli scenari del pilota passano | |
| 3. Più attività | Embedded Signup (account di prova finché Meta non approva), OAuth Google, pannello, creazione dei template, `account_update` | Due attività di prova attive insieme senza vedersi i dati | |
| 4. Coexistence e demo | Eco dello staff, stato `UMANO_ATTIVO`, modalità demo con numeri autorizzati | Demo sul numero di Rightnow (dopo l'approvazione Tech Provider) | |
| 5. Settore sanitario | Sezione 9 | — | Sospesa (30/11) |
| 6. Produzione | `wooky-prod`, backup esterni, monitoraggio e avvisi, prova di carico sul debounce, migrazione dei dati del pilota | Prima attività reale attiva | |

---

## 13. Riferimenti

- `docs/prompt_agente_v12.md` – prompt in uso nel pilota.
- `docs/riferimento_pilota/` – schema del pilota, query SQL e codice JS dei nodi n8n (copie di lavoro: la fonte di verità sono i workflow esportati da n8n).
- Nel progetto claude.ai "automazione calendar": documento di architettura (macchina a stati, escalation, coexistence), registro dei test del pilota, report delle attività, documento "Wooky – dal pilota all'applicativo: decisioni da prendere".
- Workflow n8n del pilota:

| Workflow | Id n8n |
|---|---|
| test wooky (principale) | `krQCWZX7ZJWxS1wd` |
| esegui_azione | `9IG98BCFN3C0WCPS` |
| proponi_prenotazione | `FeSY9Cs9BvBXfzQy` |
| proponi_disdetta | `9earMXO8SjEibtum` |
| proponi_spostamento | `GyldUkdqdG5eJoNp` |
| cerca_slot | `pPSZZ3ShbjFqDi46` |
| passa_a_umano | `QfN79zAOMqB3B87H` |
| promemoria_appuntamenti | `K8Id96Y11MIudzAT` |
| sincronizza_calendar | `gq6YMC7h9gUvktgG` |
| pulizia_dati | `JBegQaEQ66q3Z08T` |
| reset_test_wooky | `F4SMbkyVQ8Qourig` |
| prenota (usato da esegui_azione) | `cC7bXNg0Rs6XDK6P` |
| disdici (usato da esegui_azione) | `Z18hOkgdCXnhc0lr` |
