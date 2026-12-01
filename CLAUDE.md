# Wooky – istruzioni per Claude Code

Assistente WhatsApp per le prenotazioni delle piccole attività italiane (Rightnow srl). Specifica completa: `docs/SPEC.md`. Leggila prima di ogni lavoro non banale.

## Regola d'oro

Il modello decide cosa dire e cosa proporre; **il codice decide cosa succede**. Il modello non esegue mai prenotazioni o disdette, non decide se rispondere, non cambia lo stato di controllo, non scrive i messaggi transazionali (conferme, esiti, passaggio all'operatore).

## Da non fare mai

- Passare `attivita_id` o `cliente_id` come argomenti dei tool dell'agente: li inietta il server.
- Mettere nel contesto dell'agente ID di database, token, URL interni, il numero del titolare o dati di altri clienti.
- Eseguire un'azione con effetti (prenotare, disdire, inviare template) senza una proposta confermata e una chiave di idempotenza.
- Scrivere testo dei messaggi o numeri di telefono nei log applicativi.
- Modificare lo schema dalla dashboard Supabase: solo migrazioni in `supabase/migrations/`.
- Usare il pooler Supabase in modalità transazione per il server (pg-boss usa LISTEN/NOTIFY e advisory lock).
- Toccare i workflow n8n del pilota o il suo database: il pilota resta in funzione finché l'applicativo non fa le stesse cose.
- Attivare attività del settore sanitario: rimandato (decisione del 30/11/2026, specifica sezione 9).

## Convenzioni

- Dominio e nomi in italiano (attivita, clienti, prenotazioni, azioni_in_attesa…), come nel pilota e nel prompt.
- TypeScript strict, ESM, import con estensione `.ts` tra file dello stesso pacchetto; tra pacchetti `@wooky/<nome>`.
- I pacchetti in `packages/` sono sorgenti TypeScript (niente build propria); il server li include nel bundle con tsup.
- Validazione con Zod di tutto ciò che entra (webhook, argomenti dei tool, output del modello, env).
- Ogni comportamento del pilota portato nel codice ha un test: unitario per le funzioni pure, scenario YAML per i flussi.
- Il pilota è la fonte di verità del comportamento; le differenze volute sono segnate nella specifica come "cambia rispetto al pilota".

## Comandi

```
pnpm install
pnpm check            # lint + typecheck + test
pnpm test             # vitest
pnpm build
pnpm dev:server       # legge ../../.env se esiste
supabase link --project-ref kvhsvkkbvsdwbfmeoggt   # una volta, poi:
supabase db push      # applica le migrazioni a wooky-dev
pnpm db:types         # rigenera packages/db/src/database.types.ts
```

## Ambienti

- Supabase `wooky-dev`: ref `kvhsvkkbvsdwbfmeoggt`, eu-central-1, organizzazione Rightnow (piano free, va in pausa se inattivo).
- `wooky-prod`: da creare prima della prima attività reale, su piano a pagamento.
- Meta: app "Rightnow Communication" (Tech Provider senza Solution Partner, richiesta in corso). Prima dell'approvazione solo numero di prova e account di prova.

## Database

- `supabase/migrations/`: schema del pilota (dump reale in `docs/riferimento_pilota/pilota_schema.sql`), modifiche della specifica sezione 4, correzioni degli advisor. Già applicate a `wooky-dev`.
- RLS su tutte le tabelle. Il server usa il ruolo di servizio. Il pannello legge solo le attività di cui l'utente è membro (`membri_attivita`), tramite `privato.ruolo_in_attivita()` (schema non esposto via API).
- `credenziali`, `outbox`, `webhook_grezzi`: nessuna policy, solo il server.
- Vincolo `attivita_sanitario_non_attivabile`: un'attività del settore sanitario non può andare in stato demo o attiva.
- Conservazione dei messaggi: 90 giorni (`attivita.conservazione_messaggi_giorni`, decisione del 1/12/2026).
- Dopo ogni migrazione: `supabase db push`, poi `pnpm db:types` e controllare gli advisor di Supabase.

## Stato

**Fase 0 completata il 1/12/2026**: monorepo, CI, testkit, funzioni pure del pilota (sì scritto, filtro vocali, firma webhook), progetto Supabase con le migrazioni applicate.

Prossimi passi (fase 1, specifica sezione 12):

1. `pnpm db:types` per generare i tipi del database (oggi c'è un segnaposto).
2. Estrarre dai workflow n8n le query e il codice dei nodi in `docs/riferimento_pilota/` (MCP di n8n, sola lettura).
3. Trasformare le 23 conversazioni di prova del prompt e il registro test del pilota in scenari YAML.
4. Ingresso dei webhook Meta: salvataggio in `webhook_grezzi`, job "normalizza" con pg-boss, dedup sul wamid.
5. Debounce per cliente, orchestratore, agente con i tool, proposte e bottoni, outbox.
