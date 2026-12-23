// Xenia Godot online relay (Cloudflare Worker + one Durable Object per world).
// Both games connect OUT over WebSocket, so friends can play without opening ports.
// PLAY puts everyone in the shared globe world ("GLOBE"). The relay only forwards
// messages between the players in a world. It keeps each player's network address
// only while they are connected, to limit how many places one connection can take.
//
// Client -> relay: {"to": 0 | peerId, "data": {...}}   (0 = everyone else)
// Relay -> client: {"op": "welcome", "id", "peers": [...]}
//                  {"op": "peer", "id"}  {"op": "left", "id"}
//                  {"op": "msg", "from", "data"}

import { networkOf, takeToken } from "./limits.js";

const MAX_PLAYERS = 8;
const MAX_MSG = 4096;
const CODE_RE = /^[A-Z0-9]{4,8}$/;
const MAX_PER_NETWORK = 4; // players in one world from the same home connection
const IDLE_MS = 60_000; // a silent player gives up their place when the world is full
// The busiest real player (hosting zombies while firing) sends about 60 messages a second.
const RATE = { perSec: 120, burst: 240 };
// Showing a changed look makes every other game rebuild that character, which is slow.
const LOOK_RATE = { perSec: 0.2, burst: 3 };
const MAX_DROPPED = 600; // then the connection is closed

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (url.pathname === "/health") return new Response("ok");
    if (url.pathname !== "/ws") return new Response("Xenia online relay");
    if (req.headers.get("Upgrade") !== "websocket") return new Response("expected websocket", { status: 426 });
    const code = (url.searchParams.get("code") || "GLOBE").toUpperCase();
    if (!CODE_RE.test(code)) return new Response("bad code", { status: 400 });
    if (env.JOINS) {
      const network = networkOf(req.headers.get("CF-Connecting-IP"));
      const { success } = await env.JOINS.limit({ key: network });
      if (!success) return new Response("slow down", { status: 429 });
    }
    return env.ROOMS.getByName(code).fetch(req);
  },
};

export class Room {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
    this.limits = new Map(); // socket -> message counters, only while in memory
  }

  _id(ws) {
    const a = ws.deserializeAttachment();
    return a ? a.id : 0;
  }

  _open() {
    return this.ctx.getWebSockets().filter((s) => s.readyState === 1);
  }

  // Close a player ourselves and tell the others right away.
  _drop(ws, code, reason) {
    this._left(ws);
    try { ws.close(code, reason); } catch {}
  }

  _left(ws) {
    const a = ws.deserializeAttachment();
    if (!a || a.gone) return;
    ws.serializeAttachment({ ...a, gone: true });
    this.limits.delete(ws);
    for (const s of this._open()) {
      if (s === ws) continue;
      try { s.send(JSON.stringify({ op: "left", id: a.id })); } catch {}
    }
  }

  // False when this message should not be passed on.
  _allowed(ws, data, now) {
    let l = this.limits.get(ws);
    if (!l) {
      l = { all: { tokens: RATE.burst, at: now }, looks: { tokens: LOOK_RATE.burst, at: now }, look: "", dropped: 0, saved: 0 };
      this.limits.set(ws, l);
    }
    if (!takeToken(l.all, RATE, now)) {
      l.dropped += 1;
      if (l.dropped > MAX_DROPPED) this._drop(ws, 1008, "too many messages");
      return false;
    }
    if (now - l.saved > IDLE_MS / 4) {
      l.saved = now;
      ws.serializeAttachment({ ...ws.deserializeAttachment(), seen: now });
    }
    if (data.t === "hello" || data.t === "look") {
      const look = JSON.stringify(data.look ?? null);
      if (look !== l.look) {
        if (!takeToken(l.looks, LOOK_RATE, now)) return false;
        l.look = look;
      }
    }
    return true;
  }

  async fetch(req) {
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    const now = Date.now();
    const net = networkOf(req.headers.get("CF-Connecting-IP"));
    let sockets = this._open();
    if (sockets.length >= MAX_PLAYERS) {
      for (const s of sockets) {
        if (now - (s.deserializeAttachment()?.seen || 0) > IDLE_MS) this._drop(s, 1001, "idle");
      }
      sockets = this._open();
    }
    const sameNet = net ? sockets.filter((s) => s.deserializeAttachment()?.net === net).length : 0;
    if (sockets.length >= MAX_PLAYERS || sameNet >= MAX_PER_NETWORK) {
      const msg = sockets.length >= MAX_PLAYERS
        ? "That world is full."
        : "Too many players from your connection.";
      server.accept();
      server.send(JSON.stringify({ op: "error", msg }));
      server.close(1000, "full");
      return new Response(null, { status: 101, webSocket: client });
    }
    let next = (await this.ctx.storage.get("next")) || 1;
    await this.ctx.storage.put("next", next + 1);
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ id: next, net, seen: now });
    const peers = sockets.map((s) => this._id(s)).filter((id) => id > 0);
    server.send(JSON.stringify({ op: "welcome", id: next, peers }));
    for (const s of sockets) {
      try { s.send(JSON.stringify({ op: "peer", id: next })); } catch {}
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, msg) {
    if (ws.readyState !== 1 || ws.deserializeAttachment()?.gone) return;
    let packet = null;
    if (typeof msg === "string" && msg.length <= MAX_MSG) {
      try { packet = JSON.parse(msg); } catch {}
    }
    const data = packet && packet.data;
    const valid = !!data && typeof data === "object" && !Array.isArray(data);
    // Junk counts against the limit too.
    if (!this._allowed(ws, valid ? data : {}, Date.now()) || !valid) return;
    const from = this._id(ws);
    const to = Number(packet.to) || 0;
    const out = JSON.stringify({ op: "msg", from, data });
    for (const s of this._open()) {
      if (s === ws) continue;
      if (to !== 0 && this._id(s) !== to) continue;
      try { s.send(out); } catch {}
    }
  }

  async webSocketClose(ws) {
    this._left(ws);
  }

  async webSocketError(ws) {
    this._left(ws);
  }
}
