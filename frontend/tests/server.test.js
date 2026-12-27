import assert from "node:assert/strict";
import { once } from "node:events";
import { createServer } from "node:http";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { createApp, createBackendClient } from "../server.js";

const servers = [];

async function start(handler) {
  const server = createServer(handler).listen(0, "127.0.0.1");
  await once(server, "listening");
  servers.push(server);
  return `http://127.0.0.1:${server.address().port}`;
}

function sendJson(res, status, body) {
  res.writeHead(status, { "Content-Type": "application/json" });
  res.end(JSON.stringify(body));
}

function fakeIdToken(audience) {
  const encode = (value) =>
    Buffer.from(JSON.stringify(value)).toString("base64url");
  const exp = Math.floor(Date.now() / 1000) + 3600;
  return `${encode({ alg: "none" })}.${encode({ aud: audience, exp })}.signature`;
}

before(() => {
  process.env.HOME = mkdtempSync(join(tmpdir(), "home-"));
  delete process.env.GOOGLE_APPLICATION_CREDENTIALS;
});

after(() => servers.forEach((server) => server.close()));

test("serves the page", async () => {
  const url = await start(createApp(async () => ({ message: "Hi" })));
  const response = await fetch(url);
  assert.equal(response.status, 200);
  assert.match(await response.text(), /<script src="app.js"/);
});

test("returns the message from the back end", async () => {
  const backendUrl = await start((req, res) => {
    assert.equal(req.url, "/api/message");
    assert.equal(req.headers.authorization, undefined);
    sendJson(res, 200, { message: "From the back end" });
  });
  const getMessage = createBackendClient({ backendUrl, backendAuth: "none" });
  const url = await start(createApp(getMessage));
  const response = await fetch(`${url}/api/message`);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { message: "From the back end" });
});

test("returns 502 when the back end fails", async () => {
  const backendUrl = await start((req, res) => sendJson(res, 503, {}));
  const getMessage = createBackendClient({ backendUrl, backendAuth: "none" });
  const url = await start(createApp(getMessage));
  const response = await fetch(`${url}/api/message`);
  assert.equal(response.status, 502);
  assert.deepEqual(await response.json(), {
    error: "Could not load the message",
  });
});

test("sends a Google identity token by default and reuses it", async () => {
  const audiences = [];
  const metadataUrl = await start((req, res) => {
    const url = new URL(req.url, "http://metadata");
    res.setHeader("Metadata-Flavor", "Google");
    if (url.pathname.endsWith("/identity")) {
      audiences.push(url.searchParams.get("audience"));
      res.end(fakeIdToken(url.searchParams.get("audience")));
    } else {
      res.end("ok");
    }
  });
  process.env.GCE_METADATA_HOST = new URL(metadataUrl).host;
  process.env.METADATA_SERVER_DETECTION = "assume-present";

  const received = [];
  const backendUrl = await start((req, res) => {
    received.push(req.headers.authorization);
    sendJson(res, 200, { message: "Private" });
  });

  const getMessage = createBackendClient({ backendUrl: `${backendUrl}/` });
  assert.deepEqual(await getMessage(), { message: "Private" });
  await getMessage();

  assert.deepEqual(audiences, [backendUrl]);
  assert.equal(received.length, 2);
  const payload = received[0].match(/^Bearer [^.]+\.([^.]+)\./)[1];
  assert.equal(JSON.parse(Buffer.from(payload, "base64url")).aud, backendUrl);
});

test("rejects missing or wrong settings", () => {
  assert.throws(() => createBackendClient({}), /BACKEND_URL is required/);
  assert.throws(
    () => createBackendClient({ backendUrl: "http://x", backendAuth: "off" }),
    /BACKEND_AUTH must be/,
  );
});
