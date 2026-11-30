import { z } from "zod";

/**
 * Formato degli scenari della suite di conversazioni (specifica, sezione 11).
 * Le asserzioni vanno sugli EFFETTI (proposte, prenotazioni, stato di controllo, eventi);
 * sul testo solo dove serve.
 */

const dataOra = z.string().regex(/^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}$/, "formato AAAA-MM-GG HH:MM");

const Servizio = z.object({
  id: z.string(),
  nome: z.string(),
  durata_min: z.number().int().positive(),
  buffer_min: z.number().int().nonnegative().default(0),
  prezzo: z.number().nonnegative().optional(),
});

const Orario = z.object({
  giorno: z.number().int().min(1).max(7), // 1 = lunedì
  dalle: z.string().regex(/^\d{2}:\d{2}$/),
  alle: z.string().regex(/^\d{2}:\d{2}$/),
});

const Prenotazione = z.object({
  rif: z.string(),
  servizio: z.string(),
  inizio: dataOra,
  del_cliente: z.boolean().default(true),
});

const Passo = z.discriminatedUnion("tipo", [
  z.object({ tipo: z.literal("testo"), testo: z.string() }),
  z.object({
    tipo: z.literal("vocale"),
    trascrizione: z.string().nullable(),
    byte: z.number().int().optional(),
  }),
  z.object({
    tipo: z.literal("bottone"),
    scelta: z.enum(["si", "no"]),
    proposta: z.string().default("ultima"),
  }),
  z.object({
    tipo: z.literal("media"),
    media: z.enum(["image", "document", "video", "sticker", "location"]),
  }),
  z.object({ tipo: z.literal("eco_staff"), testo: z.string() }),
  z.object({ tipo: z.literal("titolare"), testo: z.string() }),
  z.object({ tipo: z.literal("attendi"), minuti: z.number().positive() }),
  z.object({
    tipo: z.literal("calendar"),
    azione: z.enum(["sposta", "cancella"]),
    prenotazione: z.string(),
    inizio: dataOra.optional(),
  }),
]);

const Asserzioni = z
  .object({
    risposte: z.number().int().nonnegative().optional(),
    proposta_aperta: z.enum(["prenota", "disdici", "sposta"]).nullable().optional(),
    prenotazioni_confermate: z.number().int().nonnegative().optional(),
    controllo: z.enum(["BOT", "ATTESA_OPERATORE", "UMANO_ATTIVO"]).optional(),
    eventi: z.array(z.string()).optional(),
    agente_chiamato: z.boolean().optional(),
    testo_contiene: z.array(z.string()).optional(),
    testo_non_contiene: z.array(z.string()).optional(),
  })
  .strict();

export const Scenario = z
  .object({
    nome: z.string(),
    rif_registro: z.array(z.string()).default([]), // sigle del registro test del pilota, es. ["9.6-2"]
    descrizione: z.string().optional(),
    ora: dataOra, // ora simulata, fuso dell'attività
    attivita: z
      .object({
        nome: z.string().default("Studio Prova Estetica"),
        stato: z.enum(["configurazione", "demo", "attiva", "sospesa"]).default("attiva"),
        termine_disdetta_ore: z.number().int().default(24),
        max_prenotazioni_future: z.number().int().default(3),
      })
      .default({
        nome: "Studio Prova Estetica",
        stato: "attiva",
        termine_disdetta_ore: 24,
        max_prenotazioni_future: 3,
      }),
    servizi: z.array(Servizio).min(1),
    orari: z.array(Orario).min(1),
    cliente: z.object({ nome: z.string().nullable().default(null) }).default({ nome: null }),
    prenotazioni: z.array(Prenotazione).default([]),
    passi: z.array(z.object({ passo: Passo, atteso: Asserzioni.optional() })).min(1),
  })
  .strict();

export type Scenario = z.infer<typeof Scenario>;
