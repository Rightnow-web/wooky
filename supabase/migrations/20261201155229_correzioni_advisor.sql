-- Correzioni dai controlli di Supabase (advisor) dopo la fase 0:
-- 1. la funzione usata dalle policy non deve essere chiamabile via API (/rest/v1/rpc): va in uno schema non esposto;
-- 2. una sola policy permissiva per azione: il titolare scrive con policy separate per insert, update e delete.
-- Restano, volute, le tabelle con RLS senza policy (credenziali, outbox, webhook_grezzi): solo il server le usa.

create schema if not exists privato;
revoke all on schema privato from public, anon;
grant usage on schema privato to authenticated;

alter function public.ruolo_in_attivita(uuid) set schema privato;

drop policy "titolare gestisce i servizi" on public.servizi;
drop policy "titolare gestisce gli orari" on public.orari_lavoro;

do $$
declare
  t text;
  azione text;
begin
  foreach t in array array['servizi', 'orari_lavoro'] loop
    foreach azione in array array['insert', 'update', 'delete'] loop
      execute format(
        'create policy %I on public.%I for %s to authenticated %s %s',
        'titolare ' || azione,
        t,
        azione,
        case when azione = 'insert' then '' else
          'using ((select privato.ruolo_in_attivita(attivita_id)) = ''titolare'')' end,
        case when azione = 'delete' then '' else
          'with check ((select privato.ruolo_in_attivita(attivita_id)) = ''titolare'')' end
      );
    end loop;
  end loop;
end
$$;
