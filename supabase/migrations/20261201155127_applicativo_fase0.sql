-- Fase 0: modifiche allo schema del pilota per l'applicativo (specifica, sezione 4).
-- Settore sanitario rimandato (30/11/2026): il modello lo prevede ma un'attività "sanitario" non si può attivare.

create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------------------
-- attivita
-- ---------------------------------------------------------------------------
alter table public.attivita
  drop column attiva,
  add column stato text not null default 'configurazione'
    check (stato in ('configurazione', 'demo', 'attiva', 'sospesa')),
  add column numeri_autorizzati text[] not null default '{}',
  add column settore text not null default 'benessere'
    check (settore in ('benessere', 'sanitario', 'altro')),
  add column max_prenotazioni_future integer not null default 3 check (max_prenotazioni_future >= 1),
  add column conservazione_messaggi_giorni integer not null default 90
    check (conservazione_messaggi_giorni between 1 and 3650),
  add column pausa_staff_ore integer not null default 12 check (pausa_staff_ore between 1 and 720),
  add column limite_msg_10min integer not null default 40 check (limite_msg_10min > 0),
  add column limite_msg_24h integer not null default 300 check (limite_msg_24h > 0),
  add column display_name text,
  add column coexistence boolean not null default false,
  add column updated_at timestamptz not null default now(),
  add constraint attivita_sanitario_non_attivabile
    check (not (settore = 'sanitario' and stato in ('demo', 'attiva'))),
  add constraint attivita_numeri_autorizzati_e164
    check (array_to_string(numeri_autorizzati, ',') ~ '^([1-9][0-9]{6,14}(,[1-9][0-9]{6,14})*)?$');

comment on column public.attivita.numeri_autorizzati is
  'Solo in stato demo: il bot risponde solo a questi numeri (E.164 senza +).';
comment on constraint attivita_sanitario_non_attivabile on public.attivita is
  'Settore sanitario rimandato (decisione 30/11/2026, specifica sezione 9).';

-- ---------------------------------------------------------------------------
-- servizi, clienti, messaggi, azioni_in_attesa
-- ---------------------------------------------------------------------------
alter table public.servizi
  add column nome_cliente text;
comment on column public.servizi.nome_cliente is 'Nome mostrato al cliente; se vuoto si usa nome.';

alter table public.clienti
  add column consenso_versione text,
  add column controllo text not null default 'BOT'
    check (controllo in ('BOT', 'ATTESA_OPERATORE', 'UMANO_ATTIVO')),
  add column versione bigint not null default 0,
  add column ultimo_msg_cliente_at timestamptz,
  add column ultimo_msg_staff_at timestamptz;
comment on column public.clienti.versione is
  'Contatore dei turni: un turno dell''agente si invia solo se la versione non è cambiata (specifica 6.2).';

alter table public.messaggi
  add column origine text check (origine in ('cliente', 'bot', 'staff_app', 'sistema')),
  add column meta_ts timestamptz,
  add column stato_consegna text check (stato_consegna in ('sent', 'delivered', 'read', 'failed'));

alter table public.azioni_in_attesa
  add column chiave_idempotenza text unique;

-- ---------------------------------------------------------------------------
-- Tabelle nuove
-- ---------------------------------------------------------------------------
create table public.membri_attivita (
  user_id uuid not null references auth.users (id) on delete cascade,
  attivita_id uuid not null references public.attivita (id) on delete cascade,
  ruolo text not null default 'titolare' check (ruolo in ('titolare', 'staff')),
  created_at timestamptz not null default now(),
  primary key (user_id, attivita_id)
);

-- Token di Meta e Google, cifrati dall'applicazione (AES-256-GCM, formato "v<versione chiave>:<iv>:<tag>:<testo>").
create table public.credenziali (
  id uuid primary key default gen_random_uuid(),
  attivita_id uuid not null references public.attivita (id) on delete cascade,
  tipo text not null check (tipo in ('meta_business_token', 'google_refresh_token')),
  cifrato text not null,
  versione_chiave integer not null default 1,
  scade_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (attivita_id, tipo)
);

create table public.canali_calendar (
  id uuid primary key default gen_random_uuid(),
  attivita_id uuid not null references public.attivita (id) on delete cascade,
  calendar_id text not null,
  channel_id text not null unique,
  resource_id text,
  scadenza timestamptz not null,
  sync_token text,
  created_at timestamptz not null default now()
);

create table public.outbox (
  id uuid primary key default gen_random_uuid(),
  attivita_id uuid not null references public.attivita (id) on delete cascade,
  cliente_id uuid references public.clienti (id) on delete set null,
  chiave_idempotenza text not null unique,
  tipo text not null check (tipo in ('testo', 'interattivo', 'template', 'stato')),
  payload jsonb not null,
  stato text not null default 'in_coda' check (stato in ('in_coda', 'inviato', 'fallito', 'annullato')),
  tentativi integer not null default 0,
  prossimo_tentativo_at timestamptz not null default now(),
  wamid_out text unique,
  errore jsonb,
  created_at timestamptz not null default now(),
  inviato_at timestamptz
);

-- Registro append-only: audit e asserzioni dei test.
create table public.eventi (
  id bigint generated always as identity primary key,
  attivita_id uuid not null references public.attivita (id) on delete cascade,
  cliente_id uuid references public.clienti (id) on delete set null,
  tipo text not null,
  dati jsonb not null default '{}',
  attore text not null default 'sistema' check (attore in ('sistema', 'agente', 'cliente', 'staff', 'titolare')),
  created_at timestamptz not null default now()
);

-- Payload come arrivati, conservati 7 giorni.
create table public.webhook_grezzi (
  id bigint generated always as identity primary key,
  fonte text not null check (fonte in ('meta', 'google', 'smistatore')),
  payload jsonb not null,
  ricevuto_at timestamptz not null default now(),
  elaborato_at timestamptz,
  errore text
);

create table public.template_attivita (
  id uuid primary key default gen_random_uuid(),
  attivita_id uuid not null references public.attivita (id) on delete cascade,
  waba_id text not null,
  nome text not null,
  lingua text not null default 'it',
  categoria text not null default 'UTILITY',
  stato text not null default 'PENDING',
  meta_template_id text,
  aggiornato_at timestamptz not null default now(),
  unique (attivita_id, nome, lingua)
);

-- ---------------------------------------------------------------------------
-- Indici (chiavi esterne e lavori periodici)
-- ---------------------------------------------------------------------------
create index on public.azioni_in_attesa (attivita_id);
create index on public.azioni_in_attesa (cliente_id);
create index azioni_in_attesa_da_scadere_idx on public.azioni_in_attesa (scade_at) where stato = 'in_attesa';
create index on public.messaggi (attivita_id, created_at);
create index on public.orari_lavoro (attivita_id);
create index on public.prenotazioni (cliente_id);
create index on public.prenotazioni (servizio_id);
create index on public.richieste_operatore (cliente_id);
create index on public.servizi (attivita_id);
create index on public.membri_attivita (attivita_id);
create index on public.canali_calendar (attivita_id);
create index on public.canali_calendar (scadenza);
create index on public.outbox (attivita_id);
create index on public.outbox (cliente_id);
create index outbox_da_inviare_idx on public.outbox (prossimo_tentativo_at) where stato = 'in_coda';
create index on public.eventi (attivita_id, created_at);
create index on public.eventi (cliente_id, created_at);
create index webhook_grezzi_da_elaborare_idx on public.webhook_grezzi (ricevuto_at) where elaborato_at is null;

-- ---------------------------------------------------------------------------
-- RLS: il server usa il ruolo di servizio (salta RLS); il pannello vede solo le righe
-- delle attività di cui l'utente è membro. Credenziali, outbox e webhook: nessuna policy,
-- quindi visibili solo al server.
-- ---------------------------------------------------------------------------
alter table public.membri_attivita enable row level security;
alter table public.credenziali enable row level security;
alter table public.canali_calendar enable row level security;
alter table public.outbox enable row level security;
alter table public.eventi enable row level security;
alter table public.webhook_grezzi enable row level security;
alter table public.template_attivita enable row level security;

create function public.ruolo_in_attivita(p_attivita_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select m.ruolo
  from public.membri_attivita m
  where m.attivita_id = p_attivita_id
    and m.user_id = (select auth.uid())
$$;

revoke execute on function public.ruolo_in_attivita(uuid) from public, anon;
grant execute on function public.ruolo_in_attivita(uuid) to authenticated;

-- Lettura per i membri
create policy "membri leggono l'attivita" on public.attivita
  for select to authenticated using ((select public.ruolo_in_attivita(id)) is not null);

do $$
declare
  t text;
begin
  foreach t in array array[
    'servizi', 'orari_lavoro', 'clienti', 'prenotazioni', 'messaggi',
    'azioni_in_attesa', 'richieste_operatore', 'eventi', 'template_attivita', 'canali_calendar'
  ] loop
    execute format(
      'create policy "membri leggono" on public.%I for select to authenticated
         using ((select public.ruolo_in_attivita(attivita_id)) is not null)', t);
  end loop;
end
$$;

create policy "utente vede le sue appartenenze" on public.membri_attivita
  for select to authenticated using (user_id = (select auth.uid()));

-- Il titolare modifica impostazioni, servizi e orari dal pannello
create policy "titolare modifica l'attivita" on public.attivita
  for update to authenticated
  using ((select public.ruolo_in_attivita(id)) = 'titolare')
  with check ((select public.ruolo_in_attivita(id)) = 'titolare');

create policy "titolare gestisce i servizi" on public.servizi
  for all to authenticated
  using ((select public.ruolo_in_attivita(attivita_id)) = 'titolare')
  with check ((select public.ruolo_in_attivita(attivita_id)) = 'titolare');

create policy "titolare gestisce gli orari" on public.orari_lavoro
  for all to authenticated
  using ((select public.ruolo_in_attivita(attivita_id)) = 'titolare')
  with check ((select public.ruolo_in_attivita(attivita_id)) = 'titolare');

-- Nessun accesso anonimo
revoke all on all tables in schema public from anon;
