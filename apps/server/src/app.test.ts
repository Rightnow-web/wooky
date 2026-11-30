import { firma } from "@wooky/whatsapp";
import { afterAll, describe, expect, it } from "vitest";
import { creaApp } from "./app.ts";
import { leggiConfig } from "./config.ts";

const SEGRETO = "segreto-test";
const app = creaApp(
  leggiConfig({ LOG_LEVEL: "silent", META_APP_SECRET: SEGRETO, META_VERIFY_TOKEN: "verifica" }),
);
afterAll(() => app.close());

describe("server", () => {
  it("GET /health", async () => {
    const r = await app.inject({ method: "GET", url: "/health" });
    expect(r.statusCode).toBe(200);
    expect(r.json()).toEqual({ ok: true });
  });

  it("verifica della sottoscrizione Meta", async () => {
    const ok = await app.inject({
      method: "GET",
      url: "/webhooks/whatsapp?hub.mode=subscribe&hub.verify_token=verifica&hub.challenge=42",
    });
    expect(ok.statusCode).toBe(200);
    expect(ok.body).toBe("42");

    const ko = await app.inject({
      method: "GET",
      url: "/webhooks/whatsapp?hub.mode=subscribe&hub.verify_token=sbagliato&hub.challenge=42",
    });
    expect(ko.statusCode).toBe(403);
  });

  it("POST con firma valida → 200, senza o sbagliata → 401", async () => {
    const body = JSON.stringify({ object: "whatsapp_business_account", entry: [] });
    const buono = await app.inject({
      method: "POST",
      url: "/webhooks/whatsapp",
      headers: { "content-type": "application/json", "x-hub-signature-256": firma(body, SEGRETO) },
      payload: body,
    });
    expect(buono.statusCode).toBe(200);

    const senza = await app.inject({
      method: "POST",
      url: "/webhooks/whatsapp",
      headers: { "content-type": "application/json" },
      payload: body,
    });
    expect(senza.statusCode).toBe(401);

    const alterato = await app.inject({
      method: "POST",
      url: "/webhooks/whatsapp",
      headers: { "content-type": "application/json", "x-hub-signature-256": firma(body, SEGRETO) },
      payload: body.replace("[]", "[1]"),
    });
    expect(alterato.statusCode).toBe(401);
  });

  it("senza configurazione Meta i webhook rispondono 503", async () => {
    const vuota = creaApp(leggiConfig({ LOG_LEVEL: "silent" }));
    const r = await vuota.inject({ method: "POST", url: "/webhooks/whatsapp", payload: {} });
    expect(r.statusCode).toBe(503);
    await vuota.close();
  });
});
