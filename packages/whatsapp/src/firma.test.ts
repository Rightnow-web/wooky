import { describe, expect, it } from "vitest";
import { firma, firmaValida, verificaSottoscrizione } from "./firma.ts";

const SEGRETO = "segreto-di-prova";
const BODY = '{"object":"whatsapp_business_account","entry":[]}';

describe("firma dei webhook Meta", () => {
  it("accetta una firma corretta", () => {
    expect(firmaValida(BODY, firma(BODY, SEGRETO), SEGRETO)).toBe(true);
    expect(firmaValida(Buffer.from(BODY), firma(BODY, SEGRETO), SEGRETO)).toBe(true);
  });

  it("rifiuta body modificato, segreto sbagliato, formato errato o assente", () => {
    const f = firma(BODY, SEGRETO);
    expect(firmaValida(`${BODY} `, f, SEGRETO)).toBe(false);
    expect(firmaValida(BODY, f, "altro")).toBe(false);
    expect(firmaValida(BODY, f.replace("sha256=", "sha1="), SEGRETO)).toBe(false);
    expect(firmaValida(BODY, "sha256=zz", SEGRETO)).toBe(false);
    expect(firmaValida(BODY, undefined, SEGRETO)).toBe(false);
    expect(firmaValida(BODY, f, "")).toBe(false);
  });
});

describe("verifica della sottoscrizione", () => {
  it("restituisce il challenge con il token giusto", () => {
    expect(
      verificaSottoscrizione(
        { "hub.mode": "subscribe", "hub.verify_token": "abc", "hub.challenge": "123" },
        "abc",
      ),
    ).toEqual({ ok: true, challenge: "123" });
  });

  it("rifiuta token sbagliato o mode diverso", () => {
    expect(
      verificaSottoscrizione(
        { "hub.mode": "subscribe", "hub.verify_token": "abd", "hub.challenge": "1" },
        "abc",
      ).ok,
    ).toBe(false);
    expect(
      verificaSottoscrizione({ "hub.mode": "x", "hub.verify_token": "abc", "hub.challenge": "1" }, "abc").ok,
    ).toBe(false);
    expect(verificaSottoscrizione({}, "")).toEqual({ ok: false });
  });
});
