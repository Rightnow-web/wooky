import { normalizza } from "./testo.ts";

/**
 * Riconoscimento del "sì" scritto (specifica 6.3, query del pilota si_scritto.sql).
 *
 * Questa funzione controlla solo il TESTO. Le altre condizioni (esattamente una
 * proposta in_attesa non scaduta, ultimo messaggio inviato = suo riepilogo) le
 * verifica l'orchestratore con il database.
 */
const PAROLE_SI =
  "si+|sì|sisi|ok+|okay|va bene|vabbene|va benissimo|confermo|confermato|confermiamo|perfetto|certo|certamente|esatto|giusto|benissimo|d accordo|daccordo|ottimo|vai|vai pure|procedi|procediamo|fai pure|fallo|assolutamente";

const ESPRESSIONE_SI = new RegExp(`^((${PAROLE_SI}) ?){1,3}(grazie( mille)?|ti ringrazio)?$`, "u");

const EMOJI_SI = new Set(["👍", "👌", "✅"]);

export const MAX_MESSAGGI_SI_SCRITTO = 3;

/** true se il testo, da solo, vale come conferma. */
export function eUnSi(testo: string): boolean {
  if (EMOJI_SI.has(testo.trim())) return true;
  const norm = normalizza(testo);
  return norm.length > 0 && ESPRESSIONE_SI.test(norm);
}

/**
 * true se i messaggi di testo non gestiti del turno, letti insieme, valgono come conferma.
 * Servono da 1 a 3 messaggi (es. "sì" + "grazie" in due messaggi).
 */
export function messaggiConfermano(testi: readonly string[]): boolean {
  if (testi.length < 1 || testi.length > MAX_MESSAGGI_SI_SCRITTO) return false;
  if (testi.length === 1) return eUnSi(testi[0] ?? "");
  return eUnSi(testi.join(" "));
}
