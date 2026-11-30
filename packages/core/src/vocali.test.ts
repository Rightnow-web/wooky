import { describe, expect, it } from "vitest";
import { testoDaTrascrizione, VOCALE_NON_COMPRENSIBILE, vocaleTrascrivibile } from "./vocali.ts";

describe("trascrizione dei vocali", () => {
  it("testo normale", () => {
    expect(testoDaTrascrizione(" Vorrei una manicure mercoledì alle 11 ")).toBe(
      "[vocale] Vorrei una manicure mercoledì alle 11",
    );
  });

  it.each([
    "Sottotitoli creati dalla comunità Amara.org",
    "Grazie per la visione!",
    "grazie per l'ascolto",
    "Iscriviti al canale",
    "...",
    "a",
    "",
    null,
  ])("non comprensibile: %s", (t) => {
    expect(testoDaTrascrizione(t)).toBe(VOCALE_NON_COMPRENSIBILE);
  });

  it("limite di dimensione", () => {
    expect(vocaleTrascrivibile(500_000)).toBe(true);
    expect(vocaleTrascrivibile(1_000_000)).toBe(true);
    expect(vocaleTrascrivibile(1_000_001)).toBe(false);
    expect(vocaleTrascrivibile(undefined)).toBe(false);
  });
});
