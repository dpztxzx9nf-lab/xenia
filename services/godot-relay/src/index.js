// Xenia Godot online relay (Cloudflare Worker + one Durable Object per world).
// Both games connect OUT over WebSocket, so friends can play without opening ports.
// PLAY puts everyone in the shared globe world ("GLOBE"). The relay only forwards
// messages between the players in a world and stores nothing.
//
// Client -> relay: {"to": 0 | peerId, "data": {...}}   (0 = everyone else)
// Relay -> client: {"op": "welcome", "id", "peers": [...]}
//                  {"op": "peer", "id"}  {"op": "left", "id"}
//                  {"op": "msg", "from", "data"}

const MAX_PLAYERS = 8;
const MAX_MSG = 4096;
const CODE_RE = /^[A-Z0-9]{4,8}$/;

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (url.pathname === "/health") return new Response("ok");
    if (url.pathname !== "/ws") return new Response("Xenia online relay");
    if (req.headers.get("Upgrade") !== "websocket") return new Response("expected websocket", { status: 426 });
    const code = (url.searchParams.get("code") || "GLOBE").toUpperCase();
    if (!CODE_RE.test(code)) return new Response("bad code", { status: 400 });
    return env.ROOMS.getByName(code).fetch(req);
  },
};

export class Room {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
  }

  _id(ws) {
    const a = ws.deserializeAttachment();
    return a ? a.id : 0;
  }

  async fetch(req) {
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    const sockets = this.ctx.getWebSockets();
    if (sockets.length >= MAX_PLAYERS) {
      server.accept();
      server.send(JSON.stringify({ op: "error", msg: "That world is full." }));
      server.close(1000, "full");
      return new Response(null, { status: 101, webSocket: client });
    }
    let next = (await this.ctx.storage.get("next")) || 1;
    await this.ctx.storage.put("next", next + 1);
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ id: next });
    const peers = sockets.map((s) => this._id(s)).filter((id) => id > 0);
    server.send(JSON.stringify({ op: "welcome", id: next, peers }));
    for (const s of sockets) {
      try { s.send(JSON.stringify({ op: "peer", id: next })); } catch {}
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, msg) {
    if (typeof msg !== "string" || msg.length > MAX_MSG) return;
    let packet;
    try { packet = JSON.parse(msg); } catch { return; }
    const from = this._id(ws);
    const to = Number(packet && packet.to) || 0;
    const out = JSON.stringify({ op: "msg", from, data: packet && packet.data });
    for (const s of this.ctx.getWebSockets()) {
      if (s === ws) continue;
      if (to !== 0 && this._id(s) !== to) continue;
      try { s.send(out); } catch {}
    }
  }

  async webSocketClose(ws) {
    const id = this._id(ws);
    for (const s of this.ctx.getWebSockets()) {
      if (s !== ws) {
        try { s.send(JSON.stringify({ op: "left", id })); } catch {}
      }
    }
  }

  async webSocketError(ws) {
    await this.webSocketClose(ws);
  }
}
