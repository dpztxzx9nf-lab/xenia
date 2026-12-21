// Authenticated global channel shared by the lobby and open world.
import { CHAT_KEEP_MS as KEEP_MS, ensureChatAlias, reportChat } from "./moderation.mjs";
const MAX_MESSAGES = 60;
const MAX_BODY = 240;
const CONTROL = /[\p{Cc}\p{Cf}]/gu;
const reply = (body, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});

export async function globalChat(env, accountId, input, rateOk, now = Date.now) {
  if (!accountId) return reply({ error: "signin" }, 401);
  const db = env.DB;
  const t = now();
  if (Object.hasOwn(input, "report")) return reportChat(db, accountId, input.report, "global", rateOk, t);
  const sending = Object.hasOwn(input, "text");
  if (!(await rateOk(db, (sending ? "global-send:" : "global-read:") + accountId, sending ? 4 : 8, 10_000))) {
    return reply({ error: "slow_down" }, 429);
  }
  if (sending) {
    const raw = input.text;
    const text = typeof raw === "string" && raw.length <= MAX_BODY * 4 ? raw.replace(CONTROL, "").trim() : "";
    if (!text || [...text].length > MAX_BODY) return reply({ error: "message_bad" }, 400);
    // Use the authenticated account, never a client-supplied name or room.
    const saved = await db.prepare(
      "INSERT INTO global_chat (sender, body, sent) SELECT id, ?, ? FROM accounts WHERE id = ? RETURNING id"
    ).bind(text, t, accountId).first();
    if (!saved) return reply({ error: "signin" }, 401);
    await db.batch([
      ensureChatAlias(db, accountId),
      db.prepare("DELETE FROM global_chat WHERE sent < ?").bind(t - KEEP_MS),
      db.prepare("DELETE FROM global_chat WHERE id NOT IN (SELECT id FROM global_chat ORDER BY id DESC LIMIT ?)").bind(MAX_MESSAGES),
    ]);
    return reply({ ok: true });
  }
  const result = await db.prepare(
    "SELECT c.id, a.name, c.body AS text, p.alias AS sender_key, c.sender = ? AS own FROM global_chat c " +
    "JOIN accounts a ON a.id = c.sender LEFT JOIN chat_aliases p ON p.account = c.sender " +
    "WHERE c.sent >= ? ORDER BY c.id DESC LIMIT ?"
  ).bind(accountId, t - KEEP_MS, MAX_MESSAGES).all();
  return reply({ messages: result.results.reverse(), reporting: true });
}
