// Run with: node --test services/godot-relay/relay.test.mjs
// Runs the real Room class against small stand-ins for the Cloudflare sockets.
import test from "node:test";
import assert from "node:assert/strict";
import worker, { Room } from "./src/index.js";
import { networkOf, takeToken } from "./src/limits.js";

class Socket {
  readyState = 1;
  sent = [];
  attached = null;
  accept() {}
  send(text) { this.sent.push(JSON.parse(text)); }
  close(code) { this.readyState = 3; this.code = code; }
  serializeAttachment(value) { this.attached = structuredClone(value); }
  deserializeAttachment() { return structuredClone(this.attached); }
  ops(op) { return this.sent.filter((m) => m.op === op); }
}

// Addresses reserved for documentation, built here so the public-safe scan stays strict.
const home = (n) => [203, 0, 113, n].join(".");

let clock = 1_000_000;
Date.now = () => clock;
globalThis.WebSocketPair = class { constructor() { this[0] = new Socket(); this[1] = new Socket(); } };
// Node refuses a 101 response, so stand in for it.
globalThis.Response = class { constructor(body, init = {}) { Object.assign(this, { body, status: 200 }, init); } };

function room() {
  const sockets = [];
  const store = new Map();
  const r = new Room({
    getWebSockets: () => sockets,
    acceptWebSocket: (ws) => sockets.push(ws),
    storage: { get: async (k) => store.get(k), put: async (k, v) => void store.set(k, v) },
  }, {});
  const join = async (ip) => {
    const before = sockets.length;
    const res = await r.fetch({ headers: new Headers(ip ? { "CF-Connecting-IP": ip } : {}) });
    return { ws: sockets.length > before ? sockets.at(-1) : null, res };
  };
  const say = (ws, data, to = 0) => r.webSocketMessage(ws, JSON.stringify({ to, data }));
  return { r, sockets, join, say };
}

test("normal play passes through, directed messages reach one player", async () => {
  const { join, say } = room();
  const [a, b, c] = [(await join(home(1))).ws, (await join(home(2))).ws, (await join(home(3))).ws];
  // 60 messages a second for 10 seconds: the busiest real player.
  for (let i = 0; i < 600; i++) { await say(a, { t: "state", i }); clock += 1000 / 60; }
  assert.equal(b.ops("msg").length, 600);
  assert.equal(c.ops("msg").length, 600);
  await say(a, { t: "look" }, b.attached.id);
  assert.equal(b.ops("msg").length, 601);
  assert.equal(c.ops("msg").length, 600);
});

test("a flood is cut off and the player removed", async () => {
  const { join, say } = room();
  const [a, b] = [(await join(home(1))).ws, (await join(home(2))).ws];
  for (let i = 0; i < 5000; i++) await say(a, { t: "shot" });
  assert.equal(b.ops("msg").length, 240);
  assert.equal(a.code, 1008);
  assert.equal(b.ops("left").length, 1);
});

test("rapid look changes stop, repeated hellos do not", async () => {
  const { join, say } = room();
  const [a, b] = [(await join(home(1))).ws, (await join(home(2))).ws];
  for (let i = 0; i < 100; i++) { await say(a, { t: "hello", look: { shirt: String(i) } }); clock += 20; }
  assert.equal(b.ops("msg").length, 3);
  clock += 60_000;
  for (let i = 0; i < 20; i++) { await say(a, { t: "hello", look: { shirt: "same" } }); clock += 2000; }
  assert.equal(b.ops("msg").length, 23);
});

test("junk is not passed on", async () => {
  const { r, join, say } = room();
  const [a, b] = [(await join(home(1))).ws, (await join(home(2))).ws];
  for (const bad of ["{", "null", "5", '{"data":[]}', '{"data":"x"}', "x".repeat(5000)]) await r.webSocketMessage(a, bad);
  await say(a, null);
  assert.equal(b.ops("msg").length, 0);
});

test("one connection cannot fill the world, and idle players make room", async () => {
  const { join, say, sockets } = room();
  for (let i = 0; i < 4; i++) assert.ok((await join(home(9))).ws);
  const fifth = await join(home(9));
  assert.equal(fifth.ws, null);
  assert.equal(fifth.res.webSocket.readyState, 1); // the client half; the server half was closed
  for (let i = 0; i < 4; i++) assert.ok((await join(home(20 + i))).ws);
  assert.equal((await join(home(7))).ws, null); // full, everyone recent
  clock += 61_000;
  await say(sockets[7], { t: "state" }); // one player is still playing
  assert.ok((await join(home(7))).ws);
  assert.equal(sockets.filter((s) => s.readyState === 1).length, 2);
  assert.equal(sockets[7].readyState, 1);
});

test("joining too often is refused", async () => {
  const env = { JOINS: { limit: async ({ key }) => ({ success: key !== home(6) }) }, ROOMS: { getByName: () => ({ fetch: () => "in" }) } };
  const ask = (ip) => worker.fetch({ url: "https://relay.example/ws?code=GLOBE", headers: new Headers({ Upgrade: "websocket", "CF-Connecting-IP": ip }) }, env);
  assert.equal((await ask(home(6))).status, 429);
  assert.equal(await ask(home(5)), "in");
});

test("networks and token buckets", () => {
  assert.equal(networkOf(home(4)), home(4));
  assert.equal(networkOf("2001:0db8:1:2:3:4:5:6"), "2001:db8:1:2");
  assert.equal(networkOf("2001:db8:1:2::9"), "2001:db8:1:2");
  assert.equal(networkOf("::1"), "0:0:0:0");
  assert.equal(networkOf(null), "");
  const b = { tokens: 1, at: 0 };
  assert.equal(takeToken(b, { perSec: 1, burst: 1 }, 0), true);
  assert.equal(takeToken(b, { perSec: 1, burst: 1 }, 500), false);
  assert.equal(takeToken(b, { perSec: 1, burst: 1 }, 1600), true);
});
