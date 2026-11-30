/**
 * Normalizzazione del testo come nel pilota (specifica 6.3):
 * minuscolo, tutto ciò che non è una lettera (accentate comprese) diventa spazio,
 * spazi ripetuti ridotti a uno, spazi iniziali e finali tolti.
 */
export function normalizza(testo: string): string {
  return testo
    .toLowerCase()
    .replace(/[^\p{L}]+/gu, " ")
    .replace(/\s+/g, " ")
    .trim();
}

/** Numero di lettere (Unicode) nel testo. */
export function contaLettere(testo: string): number {
  return (testo.match(/\p{L}/gu) ?? []).length;
}
