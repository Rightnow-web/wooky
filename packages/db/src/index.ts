import postgres from "postgres";

export type Sql = postgres.Sql;

/**
 * Connessione al database (Supabase).
 * Il server usa la connessione diretta o il pooler in modalità SESSIONE:
 * pg-boss usa LISTEN/NOTIFY e advisory lock, che col pooler in modalità transazione non funzionano.
 */
export function creaConnessione(
  databaseUrl: string,
  opzioni: postgres.Options<Record<string, postgres.PostgresType>> = {},
): Sql {
  return postgres(databaseUrl, {
    max: 10,
    idle_timeout: 30,
    connect_timeout: 10,
    prepare: true,
    ...opzioni,
  });
}

export type { Database } from "./database.types.ts";
