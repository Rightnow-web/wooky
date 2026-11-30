# Wooky

Assistente WhatsApp che gestisce le prenotazioni delle piccole attività (estetiste, parrucchieri, centri benessere): propone gli orari liberi, prenota, sposta e disdice sul Google Calendar dell'attività, manda i promemoria e passa la conversazione a una persona quando serve. Prodotto di Rightnow srl.

Sostituisce il pilota costruito su n8n. Specifica: [`docs/SPEC.md`](docs/SPEC.md). Istruzioni per Claude Code: [`CLAUDE.md`](CLAUDE.md).

## Struttura

```
apps/server      Fastify: webhook Meta e Google, API, worker pg-boss
apps/web         Next.js: pannello del titolare e attivazione
packages/core    dominio: slot, proposte, regole, testi fissi
packages/agent   contesto, prompt, ciclo tool-calling
packages/whatsapp  Graph API, webhook, firma, template
packages/calendar  Google Calendar
packages/db      connessione e tipi
packages/testkit suite di conversazioni in YAML
supabase/        configurazione CLI e migrazioni
docs/            specifica, prompt, riferimenti dal pilota
```

## Per iniziare

Serve Node 22 e pnpm 10.

```
pnpm install
cp .env.example .env     # e compila
pnpm check               # lint, tipi, test
pnpm dev:server          # http://localhost:3000/health
```

Database: `supabase link --project-ref kvhsvkkbvsdwbfmeoggt`, poi `supabase db push`.
