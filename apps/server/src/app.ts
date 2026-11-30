import { firmaValida, verificaSottoscrizione } from "@wooky/whatsapp";
import Fastify, { type FastifyInstance } from "fastify";
import type { Config } from "./config.ts";

declare module "fastify" {
  interface FastifyRequest {
    bodyGrezzo?: Buffer;
  }
}

/**
 * Costruisce l'app Fastify. Fase 0: salute del servizio e ingresso dei webhook Meta
 * (verifica della sottoscrizione e della firma). Dalla fase 1 il POST salva il payload
 * in webhook_grezzi, accoda il job "normalizza" e risponde 200 (obiettivo: mediana < 250 ms).
 */
export function creaApp(config: Config): FastifyInstance {
  const app = Fastify({
    logger: {
      level: config.LOG_LEVEL,
      // Niente contenuto dei messaggi né numeri nei log applicativi.
      redact: { paths: ["req.headers.authorization", "req.headers['x-hub-signature-256']"], remove: true },
    },
    bodyLimit: 1_048_576,
  });

  // Il body JSON resta anche grezzo: la firma Meta si calcola sui byte ricevuti.
  app.addContentTypeParser("application/json", { parseAs: "buffer" }, (req, body, done) => {
    req.bodyGrezzo = body as Buffer;
    try {
      done(null, (body as Buffer).length ? JSON.parse((body as Buffer).toString("utf8")) : {});
    } catch {
      const errore = new Error("JSON non valido") as Error & { statusCode: number };
      errore.statusCode = 400;
      done(errore, undefined);
    }
  });

  app.get("/health", async () => ({ ok: true }));

  app.get("/webhooks/whatsapp", async (req, reply) => {
    if (!config.META_VERIFY_TOKEN) return reply.code(503).send();
    const esito = verificaSottoscrizione(req.query as Record<string, unknown>, config.META_VERIFY_TOKEN);
    if (!esito.ok) return reply.code(403).send();
    return reply.type("text/plain").send(esito.challenge);
  });

  app.post("/webhooks/whatsapp", async (req, reply) => {
    if (!config.META_APP_SECRET) return reply.code(503).send();
    const intestazione = req.headers["x-hub-signature-256"];
    const valida = firmaValida(
      req.bodyGrezzo ?? Buffer.alloc(0),
      typeof intestazione === "string" ? intestazione : undefined,
      config.META_APP_SECRET,
    );
    if (!valida) {
      req.log.warn("webhook WhatsApp con firma non valida");
      return reply.code(401).send();
    }
    // TODO fase 1: salva in webhook_grezzi e accoda "normalizza".
    return reply.code(200).send();
  });

  return app;
}
