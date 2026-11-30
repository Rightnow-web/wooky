import { creaApp } from "./app.ts";
import { leggiConfig } from "./config.ts";

const config = leggiConfig();
const app = creaApp(config);

const chiudi = async (segnale: string) => {
  app.log.info({ segnale }, "chiusura");
  await app.close();
  process.exit(0);
};
process.on("SIGTERM", () => void chiudi("SIGTERM"));
process.on("SIGINT", () => void chiudi("SIGINT"));

await app.listen({ port: config.PORT, host: config.HOST });
