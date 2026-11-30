import { defineConfig } from "tsup";

export default defineConfig({
  entry: ["src/main.ts"],
  format: ["esm"],
  target: "node22",
  platform: "node",
  outDir: "dist",
  clean: true,
  sourcemap: true,
  // I pacchetti del monorepo sono sorgenti TypeScript: vanno inclusi nel bundle.
  noExternal: [/^@wooky\//],
});
