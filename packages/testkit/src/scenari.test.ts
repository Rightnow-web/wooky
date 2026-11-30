import { describe, expect, it } from "vitest";
import { caricaScenari } from "./carica.ts";

// Fase 0: gli scenari devono essere validi. Dalla fase 1 il runner li esegue
// contro l'orchestratore con Meta e Google simulati.
describe("suite di conversazioni", () => {
  const scenari = caricaScenari();

  it("contiene almeno uno scenario", () => {
    expect(scenari.length).toBeGreaterThan(0);
  });

  it("nomi univoci", () => {
    const nomi = scenari.map((s) => s.scenario.nome);
    expect(new Set(nomi).size).toBe(nomi.length);
  });
});
