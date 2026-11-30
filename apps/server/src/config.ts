import { z } from "zod";

const vuotoComeAssente = (v: unknown) => (v === "" ? undefined : v);
const facoltativa = z.preprocess(vuotoComeAssente, z.string().min(1).optional());

/**
 * Configurazione da variabili d'ambiente (.env.example).
 * In fase 0 quasi tutto è facoltativo: le funzioni che non hanno la loro configurazione rispondono 503.
 */
export const Config = z.object({
  PORT: z.coerce.number().int().positive().default(3000),
  HOST: z.string().default("0.0.0.0"),
  LOG_LEVEL: z.enum(["fatal", "error", "warn", "info", "debug", "trace", "silent"]).default("info"),
  DATABASE_URL: facoltativa,
  META_APP_SECRET: facoltativa,
  META_VERIFY_TOKEN: facoltativa,
  META_GRAPH_VERSION: z.string().default("v24.0"),
  PUBLIC_BASE_URL: facoltativa,
});

export type Config = z.infer<typeof Config>;

export function leggiConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const esito = Config.safeParse(env);
  if (!esito.success) {
    throw new Error(`Configurazione non valida:\n${z.prettifyError(esito.error)}`);
  }
  return esito.data;
}
