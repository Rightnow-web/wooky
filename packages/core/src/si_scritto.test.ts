import { describe, expect, it } from "vitest";
import { eUnSi, messaggiConfermano } from "./si_scritto.ts";

// Casi dal registro dei test del pilota (9.6) e dalle correzioni del 16/11.
describe("sì scritto", () => {
  it.each([
    "sì",
    "Sì!",
    "si",
    "SI'",
    "sì grazie",
    "Sì, grazie mille",
    "ok",
    "okk",
    "ok perfetto",
    "va bene",
    "va benissimo",
    "vai",
    "vai pure",
    "procedi",
    "d'accordo",
    "sisi",
    "certamente",
    "perfetto ti ringrazio",
    "👍",
    " ✅ ",
  ])("conferma: %s", (testo) => {
    expect(eUnSi(testo)).toBe(true);
  });

  it.each([
    "sì però alle 12",
    "vai alle 12",
    "no",
    "grazie",
    "",
    "   ",
    "ok ok ok ok",
    "si può spostare?",
    "👍🏻👍🏻",
    "sì ma domani",
  ])("non conferma: %s", (testo) => {
    expect(eUnSi(testo)).toBe(false);
  });

  it("due messaggi: sì + grazie valgono una conferma", () => {
    expect(messaggiConfermano(["sì", "grazie"])).toBe(true);
  });

  it("quattro messaggi non valgono come conferma", () => {
    expect(messaggiConfermano(["sì", "sì", "sì", "sì"])).toBe(false);
  });

  it("nessun messaggio", () => {
    expect(messaggiConfermano([])).toBe(false);
  });
});
