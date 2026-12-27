import { fileURLToPath } from "node:url";
import express from "express";
import { GoogleAuth } from "google-auth-library";

const PUBLIC_DIR = fileURLToPath(new URL("./public", import.meta.url));
const TIMEOUT_MS = 10_000;

export function createBackendClient({ backendUrl, backendAuth = "google" }) {
  if (!backendUrl) {
    throw new Error("BACKEND_URL is required");
  }
  if (!["google", "none"].includes(backendAuth)) {
    throw new Error('BACKEND_AUTH must be "google" or "none"');
  }

  const baseUrl = backendUrl.replace(/\/+$/, "");
  const messageUrl = `${baseUrl}/api/message`;

  if (backendAuth === "none") {
    return async () => {
      const response = await fetch(messageUrl, {
        signal: AbortSignal.timeout(TIMEOUT_MS),
      });
      if (!response.ok) {
        throw new Error(`Back end returned ${response.status}`);
      }
      return response.json();
    };
  }

  const auth = new GoogleAuth();
  let client;
  return async () => {
    client ??= await auth.getIdTokenClient(baseUrl);
    const response = await client.request({
      url: messageUrl,
      timeout: TIMEOUT_MS,
    });
    return response.data;
  };
}

export function createApp(getMessage) {
  const app = express();
  app.disable("x-powered-by");

  app.get("/health", (req, res) => {
    res.json({ status: "ok" });
  });

  app.get("/api/message", async (req, res) => {
    res.set("Cache-Control", "no-store");
    try {
      const { message } = await getMessage();
      res.json({ message });
    } catch (error) {
      console.error(`Back end call failed: ${error.message}`);
      res.status(502).json({ error: "Could not load the message" });
    }
  });

  app.use(express.static(PUBLIC_DIR));
  return app;
}

if (import.meta.main) {
  const getMessage = createBackendClient({
    backendUrl: process.env.BACKEND_URL,
    backendAuth: process.env.BACKEND_AUTH || "google",
  });
  const port = Number(process.env.PORT) || 8080;
  const server = createApp(getMessage).listen(port, () => {
    console.log(`Front end listening on port ${port}`);
  });
  process.on("SIGTERM", () => server.close());
}
