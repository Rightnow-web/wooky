# Riferimenti dal pilota n8n

Copie di lavoro del pilota. La fonte di verità sono i workflow n8n (id nella specifica, sezione 13).

Da aggiungere:

- `pilota_schema.sql` – `pg_dump --schema-only` del database del pilota del 1/12/2026 (base della prima migrazione), presente;
- `queries/` – query SQL dei nodi Postgres (contesto, si_scritto, comando_titolare, avviso_pausa, da_ricordare, allinea_da_calendar, pulizia);
- codice JS dei nodi Code (controlla_risposta, componi_risposta_esegui_azione, decidi_promemoria, avviso_sincronizza_calendar);
- `n8n/` – export JSON dei workflow.

Le query e il codice si possono estrarre dai workflow con l'MCP di n8n.
