import { createHmac, timingSafeEqual } from "node:crypto";

/**
 * Verifica X-Hub-Signature-256 di Meta: HMAC-SHA256 del body GREZZO con l'App Secret,
 * nel formato "sha256=<hex>". Confronto a tempo costante.
 */
export function firmaValida(
  bodyGrezzo: Buffer | string,
  intestazione: string | undefined,
  appSecret: string,
): boolean {
  if (!intestazione || !appSecret) return false;
  const [schema, ricevuta] = intestazione.split("=", 2);
  if (schema !== "sha256" || !ricevuta || !/^[0-9a-f]{64}$/i.test(ricevuta)) return false;

  const attesa = createHmac("sha256", appSecret).update(bodyGrezzo).digest();
  const data = Buffer.from(ricevuta, "hex");
  return data.length === attesa.length && timingSafeEqual(data, attesa);
}

/** Calcola l'intestazione di firma: serve ai test e al simulatore. */
export function firma(bodyGrezzo: Buffer | string, appSecret: string): string {
  return `sha256=${createHmac("sha256", appSecret).update(bodyGrezzo).digest("hex")}`;
}

/** Verifica della sottoscrizione (GET con hub.mode, hub.verify_token, hub.challenge). */
export function verificaSottoscrizione(
  query: Record<string, unknown>,
  verifyToken: string,
): { ok: true; challenge: string } | { ok: false } {
  const mode = query["hub.mode"];
  const token = query["hub.verify_token"];
  const challenge = query["hub.challenge"];
  if (
    mode === "subscribe" &&
    typeof token === "string" &&
    typeof challenge === "string" &&
    verifyToken.length > 0 &&
    token.length === verifyToken.length &&
    timingSafeEqual(Buffer.from(token), Buffer.from(verifyToken))
  ) {
    return { ok: true, challenge };
  }
  return { ok: false };
}
