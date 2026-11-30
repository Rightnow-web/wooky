import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { parse } from "yaml";
import { Scenario } from "./scenario.ts";

export const CARTELLA_SCENARI = new URL("../scenari/", import.meta.url).pathname;

export type ScenarioCaricato = { file: string; scenario: Scenario };

/** Carica e valida tutti gli scenari YAML di una cartella. Lancia un errore leggibile se uno non è valido. */
export function caricaScenari(cartella: string = CARTELLA_SCENARI): ScenarioCaricato[] {
  return readdirSync(cartella)
    .filter((f) => f.endsWith(".yaml") || f.endsWith(".yml"))
    .sort()
    .map((file) => {
      const grezzo = parse(readFileSync(join(cartella, file), "utf8"));
      const esito = Scenario.safeParse(grezzo);
      if (!esito.success) {
        throw new Error(`Scenario non valido: ${file}\n${esito.error.message}`);
      }
      return { file, scenario: esito.data };
    });
}
