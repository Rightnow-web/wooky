--
-- PostgreSQL database dump
--


-- Dumped from database version 17.12 (Debian 17.12-1.pgdg13+1)
-- Dumped by pg_dump version 17.12 (Debian 17.12-1.pgdg13+1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: btree_gist; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;


--
-- Name: EXTENSION btree_gist; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION btree_gist IS 'support for indexing common datatypes in GiST';


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: attivita; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.attivita (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    nome text NOT NULL,
    slug text NOT NULL,
    timezone text DEFAULT 'Europe/Rome'::text NOT NULL,
    phone_number_id text,
    waba_id text,
    calendar_id text,
    tono text DEFAULT 'cordiale e professionale, dai del lei'::text,
    preavviso_min_minuti integer DEFAULT 120 NOT NULL,
    anticipo_max_giorni integer DEFAULT 60 NOT NULL,
    termine_disdetta_ore integer DEFAULT 24 NOT NULL,
    attiva boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    telefono_titolare text,
    pausa_operatore_ore integer DEFAULT 12 NOT NULL,
    nome_assistente text DEFAULT 'Wooky'::text NOT NULL
);


--
-- Name: azioni_in_attesa; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.azioni_in_attesa (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    attivita_id uuid NOT NULL,
    cliente_id uuid NOT NULL,
    tipo text NOT NULL,
    parametri jsonb NOT NULL,
    riepilogo text NOT NULL,
    stato text DEFAULT 'in_attesa'::text NOT NULL,
    scade_at timestamp with time zone DEFAULT (now() + '00:10:00'::interval) NOT NULL,
    esito jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    eseguita_at timestamp with time zone,
    CONSTRAINT azioni_in_attesa_stato_check CHECK ((stato = ANY (ARRAY['in_attesa'::text, 'confermata'::text, 'eseguita'::text, 'scaduta'::text, 'sostituita'::text, 'rifiutata'::text, 'fallita'::text]))),
    CONSTRAINT azioni_in_attesa_tipo_check CHECK ((tipo = ANY (ARRAY['prenota'::text, 'disdici'::text])))
);


--
-- Name: clienti; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.clienti (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    attivita_id uuid NOT NULL,
    telefono text NOT NULL,
    nome text,
    consenso_privacy_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    bot_in_pausa_fino timestamp with time zone,
    elaborazione_fino timestamp with time zone
);


--
-- Name: messaggi; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.messaggi (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    attivita_id uuid NOT NULL,
    cliente_id uuid,
    direzione text NOT NULL,
    wamid text,
    tipo text DEFAULT 'text'::text NOT NULL,
    testo text,
    payload jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    gestito_at timestamp with time zone,
    CONSTRAINT messaggi_direzione_check CHECK ((direzione = ANY (ARRAY['in'::text, 'out'::text])))
);


--
-- Name: orari_lavoro; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.orari_lavoro (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    attivita_id uuid NOT NULL,
    giorno_settimana smallint NOT NULL,
    apre time without time zone NOT NULL,
    chiude time without time zone NOT NULL,
    CONSTRAINT orari_lavoro_check CHECK ((chiude > apre)),
    CONSTRAINT orari_lavoro_giorno_settimana_check CHECK (((giorno_settimana >= 1) AND (giorno_settimana <= 7)))
);


--
-- Name: prenotazioni; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.prenotazioni (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    attivita_id uuid NOT NULL,
    cliente_id uuid NOT NULL,
    servizio_id uuid NOT NULL,
    inizio timestamp with time zone NOT NULL,
    fine timestamp with time zone NOT NULL,
    stato text DEFAULT 'confermata'::text NOT NULL,
    google_event_id text,
    origine text DEFAULT 'whatsapp'::text NOT NULL,
    promemoria_inviato_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT prenotazioni_check CHECK ((fine > inizio)),
    CONSTRAINT prenotazioni_stato_check CHECK ((stato = ANY (ARRAY['richiesta'::text, 'confermata'::text, 'annullata'::text, 'completata'::text, 'no_show'::text])))
);


--
-- Name: richieste_operatore; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.richieste_operatore (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    attivita_id uuid NOT NULL,
    cliente_id uuid NOT NULL,
    motivo text NOT NULL,
    riepilogo text,
    stato text DEFAULT 'aperta'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    chiusa_at timestamp with time zone,
    CONSTRAINT richieste_operatore_stato_check CHECK ((stato = ANY (ARRAY['aperta'::text, 'chiusa'::text])))
);


--
-- Name: servizi; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.servizi (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    attivita_id uuid NOT NULL,
    nome text NOT NULL,
    durata_minuti integer NOT NULL,
    buffer_minuti integer DEFAULT 0 NOT NULL,
    prezzo_indicativo numeric(8,2),
    attivo boolean DEFAULT true NOT NULL,
    CONSTRAINT servizi_buffer_minuti_check CHECK ((buffer_minuti >= 0)),
    CONSTRAINT servizi_durata_minuti_check CHECK ((durata_minuti > 0))
);


--
-- Name: attivita attivita_phone_number_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.attivita
    ADD CONSTRAINT attivita_phone_number_id_key UNIQUE (phone_number_id);


--
-- Name: attivita attivita_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.attivita
    ADD CONSTRAINT attivita_pkey PRIMARY KEY (id);


--
-- Name: attivita attivita_slug_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.attivita
    ADD CONSTRAINT attivita_slug_key UNIQUE (slug);


--
-- Name: azioni_in_attesa azioni_in_attesa_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.azioni_in_attesa
    ADD CONSTRAINT azioni_in_attesa_pkey PRIMARY KEY (id);


--
-- Name: clienti clienti_attivita_id_telefono_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clienti
    ADD CONSTRAINT clienti_attivita_id_telefono_key UNIQUE (attivita_id, telefono);


--
-- Name: clienti clienti_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clienti
    ADD CONSTRAINT clienti_pkey PRIMARY KEY (id);


--
-- Name: messaggi messaggi_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.messaggi
    ADD CONSTRAINT messaggi_pkey PRIMARY KEY (id);


--
-- Name: messaggi messaggi_wamid_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.messaggi
    ADD CONSTRAINT messaggi_wamid_key UNIQUE (wamid);


--
-- Name: prenotazioni no_sovrapposizioni; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prenotazioni
    ADD CONSTRAINT no_sovrapposizioni EXCLUDE USING gist (attivita_id WITH =, tstzrange(inizio, fine) WITH &&) WHERE ((stato = ANY (ARRAY['richiesta'::text, 'confermata'::text])));


--
-- Name: orari_lavoro orari_lavoro_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orari_lavoro
    ADD CONSTRAINT orari_lavoro_pkey PRIMARY KEY (id);


--
-- Name: prenotazioni prenotazioni_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prenotazioni
    ADD CONSTRAINT prenotazioni_pkey PRIMARY KEY (id);


--
-- Name: richieste_operatore richieste_operatore_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.richieste_operatore
    ADD CONSTRAINT richieste_operatore_pkey PRIMARY KEY (id);


--
-- Name: servizi servizi_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.servizi
    ADD CONSTRAINT servizi_pkey PRIMARY KEY (id);


--
-- Name: azioni_una_in_attesa_per_cliente; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX azioni_una_in_attesa_per_cliente ON public.azioni_in_attesa USING btree (cliente_id) WHERE (stato = 'in_attesa'::text);


--
-- Name: messaggi_cliente_id_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX messaggi_cliente_id_created_at_idx ON public.messaggi USING btree (cliente_id, created_at DESC);


--
-- Name: messaggi_cliente_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX messaggi_cliente_id_idx ON public.messaggi USING btree (cliente_id) WHERE ((direzione = 'in'::text) AND (gestito_at IS NULL));


--
-- Name: prenotazioni_attivita_id_inizio_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prenotazioni_attivita_id_inizio_idx ON public.prenotazioni USING btree (attivita_id, inizio);


--
-- Name: prenotazioni_stato_inizio_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prenotazioni_stato_inizio_idx ON public.prenotazioni USING btree (stato, inizio) WHERE (promemoria_inviato_at IS NULL);


--
-- Name: richieste_operatore_attivita_id_stato_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX richieste_operatore_attivita_id_stato_idx ON public.richieste_operatore USING btree (attivita_id, stato);


--
-- Name: azioni_in_attesa azioni_in_attesa_attivita_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.azioni_in_attesa
    ADD CONSTRAINT azioni_in_attesa_attivita_id_fkey FOREIGN KEY (attivita_id) REFERENCES public.attivita(id) ON DELETE CASCADE;


--
-- Name: azioni_in_attesa azioni_in_attesa_cliente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.azioni_in_attesa
    ADD CONSTRAINT azioni_in_attesa_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES public.clienti(id);


--
-- Name: clienti clienti_attivita_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clienti
    ADD CONSTRAINT clienti_attivita_id_fkey FOREIGN KEY (attivita_id) REFERENCES public.attivita(id) ON DELETE CASCADE;


--
-- Name: messaggi messaggi_attivita_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.messaggi
    ADD CONSTRAINT messaggi_attivita_id_fkey FOREIGN KEY (attivita_id) REFERENCES public.attivita(id) ON DELETE CASCADE;


--
-- Name: messaggi messaggi_cliente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.messaggi
    ADD CONSTRAINT messaggi_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES public.clienti(id);


--
-- Name: orari_lavoro orari_lavoro_attivita_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orari_lavoro
    ADD CONSTRAINT orari_lavoro_attivita_id_fkey FOREIGN KEY (attivita_id) REFERENCES public.attivita(id) ON DELETE CASCADE;


--
-- Name: prenotazioni prenotazioni_attivita_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prenotazioni
    ADD CONSTRAINT prenotazioni_attivita_id_fkey FOREIGN KEY (attivita_id) REFERENCES public.attivita(id) ON DELETE CASCADE;


--
-- Name: prenotazioni prenotazioni_cliente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prenotazioni
    ADD CONSTRAINT prenotazioni_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES public.clienti(id);


--
-- Name: prenotazioni prenotazioni_servizio_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prenotazioni
    ADD CONSTRAINT prenotazioni_servizio_id_fkey FOREIGN KEY (servizio_id) REFERENCES public.servizi(id);


--
-- Name: richieste_operatore richieste_operatore_attivita_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.richieste_operatore
    ADD CONSTRAINT richieste_operatore_attivita_id_fkey FOREIGN KEY (attivita_id) REFERENCES public.attivita(id) ON DELETE CASCADE;


--
-- Name: richieste_operatore richieste_operatore_cliente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.richieste_operatore
    ADD CONSTRAINT richieste_operatore_cliente_id_fkey FOREIGN KEY (cliente_id) REFERENCES public.clienti(id);


--
-- Name: servizi servizi_attivita_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.servizi
    ADD CONSTRAINT servizi_attivita_id_fkey FOREIGN KEY (attivita_id) REFERENCES public.attivita(id) ON DELETE CASCADE;


--
-- Name: attivita; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.attivita ENABLE ROW LEVEL SECURITY;

--
-- Name: azioni_in_attesa; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.azioni_in_attesa ENABLE ROW LEVEL SECURITY;

--
-- Name: clienti; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.clienti ENABLE ROW LEVEL SECURITY;

--
-- Name: messaggi; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.messaggi ENABLE ROW LEVEL SECURITY;

--
-- Name: orari_lavoro; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.orari_lavoro ENABLE ROW LEVEL SECURITY;

--
-- Name: prenotazioni; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.prenotazioni ENABLE ROW LEVEL SECURITY;

--
-- Name: richieste_operatore; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.richieste_operatore ENABLE ROW LEVEL SECURITY;

--
-- Name: servizi; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.servizi ENABLE ROW LEVEL SECURITY;

--
-- PostgreSQL database dump complete
--


