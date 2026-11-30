# Scenari della suite di conversazioni

Un file YAML per scenario. Formato in `../src/scenario.ts`.

- `ora`: ora simulata nel fuso dell'attività (`AAAA-MM-GG HH:MM`).
- `passi`: cosa fa il cliente (o lo staff, il titolare, Google Calendar) e cosa ci si aspetta dopo.
- Le asserzioni vanno sugli **effetti**; `testo_contiene` solo per i testi fissi del server.
- `rif_registro`: sigle del registro dei test del pilota (docs/registro_test_pilota.md).

Da coprire (specifica, sezione 11): tutti i test del registro. Settore sanitario escluso per ora (decisione del 30/11/2026).
