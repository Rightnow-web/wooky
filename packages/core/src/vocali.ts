import { contaLettere } from "./testo.ts";

/** Limite dei vocali trascritti (specifica 6.4): circa 2 minuti. */
export const MAX_BYTE_VOCALE = 1_000_000;

export const VOCALE_TROPPO_LUNGO = "[vocale troppo lungo]";
export const VOCALE_NON_COMPRENSIBILE = "[vocale non comprensibile]";

/** Frasi che il modello di trascrizione inventa sul silenzio (osservate nel pilota). */
const ALLUCINAZIONI =
  /(sottotitol|amara\.org|qtss|grazie per (la )?(visione|l.ascolto|l.attenzione)|iscriviti al canale|www\.)/i;

/** Testo da salvare per un vocale, dato il risultato della trascrizione. */
export function testoDaTrascrizione(trascrizione: string | null | undefined): string {
  const t = (trascrizione ?? "").trim();
  if (contaLettere(t) < 2 || ALLUCINAZIONI.test(t)) return VOCALE_NON_COMPRENSIBILE;
  return `[vocale] ${t}`;
}

/** true se il vocale va trascritto (dimensione dichiarata da Meta). */
export function vocaleTrascrivibile(fileSize: number | null | undefined): boolean {
  return typeof fileSize === "number" && fileSize > 0 && fileSize <= MAX_BYTE_VOCALE;
}
