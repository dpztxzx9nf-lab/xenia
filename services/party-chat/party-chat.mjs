// Adapter for the Xenia accounts Worker. The caller must authenticate the device
// first and supply its server-resolved account ID, never one supplied by the client.
import { CHAT_KEEP_MS as KEEP_MS, ensureChatAlias, reportChat } from "./moderation.mjs";
const MAX_MESSAGES = 60;
const MAX_BODY = 240;
const CONTROL = /[\p{Cc}\p{Cf}]/gu;
const REPLY_HEADERS = { "Content-Type": "application/json", "Cache-Control": "no-store" };

const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: REPLY_HEADERS });

export async function partyChat(env, accountId, input, rateOk, now = Date.now) {
  const db = env.DB;
  const t = now();
  if (!accountId) return json({ error: "signin" }, 401);
  if (Object.hasOwn(input, "report")) return reportChat(db, accountId, input.report, "party", rateOk, t);
  if (input.attention === true) {
    const latest = await db.prepare(
      "SELECT coalesce(max(c.id), 0) AS latest FROM party_members m " +
      "JOIN party_members l ON l.member = m.leader AND l.leader = l.member " +
      "JOIN party_chat c ON c.leader = m.leader AND c.epoch = l.joined " +
      "WHERE m.member = ? AND c.sender <> m.member AND c.sent >= m.joined AND c.sent >= ?"
    ).bind(accountId, t - KEEP_MS).first();
    return json({ latest: latest?.latest ?? 0 });
  }
  // User-supplied party IDs and display names are deliberately ignored.
  if (Object.hasOwn(input, "text")) {
    const text = typeof input.text === "string" ? input.text.replace(CONTROL, "").trim() : "";
    if (!text || [...text].length > MAX_BODY) return json({ error: "message_bad" }, 400);
    if (!(await rateOk(db, "party-chat:" + accountId, 8, 10_000))) return json({ error: "slow_down" }, 429);
    // Check membership in the same statement that writes, including the leader's
    // own membership row. The leader's join time identifies this party incarnation.
    const saved = await db.prepare(
      "INSERT INTO party_chat (leader, epoch, sender, body, sent) " +
      "SELECT m.leader, l.joined, m.member, ?, ? FROM party_members m " +
      "JOIN party_members l ON l.member = m.leader AND l.leader = l.member " +
      "WHERE m.member = ? RETURNING id, leader, epoch"
    ).bind(text, t, accountId).first();
    if (!saved) return json({ error: "no_party" }, 403);
    await db.batch([
      ensureChatAlias(db, accountId),
      db.prepare("DELETE FROM party_chat WHERE id IN (SELECT id FROM party_chat WHERE sent < ? LIMIT 250)").bind(t - KEEP_MS),
      db.prepare("DELETE FROM party_chat WHERE leader = ? AND epoch = ? AND id NOT IN " +
        "(SELECT id FROM party_chat WHERE leader = ? AND epoch = ? ORDER BY id DESC LIMIT ?)")
        .bind(saved.leader, saved.epoch, saved.leader, saved.epoch, MAX_MESSAGES),
    ]);
    return json({ ok: true }, 200);
  }
  // A new member cannot read messages sent before they joined. An old party's
  // history is never carried into a new party, even if the leader is the same.
  const result = await db.prepare(
    "SELECT c.id, a.name, c.body AS text, p.alias AS sender_key, c.sender = m.member AS own FROM party_members m " +
    "JOIN party_members l ON l.member = m.leader AND l.leader = l.member " +
    "JOIN party_chat c ON c.leader = m.leader AND c.epoch = l.joined " +
    "JOIN accounts a ON a.id = c.sender LEFT JOIN chat_aliases p ON p.account = c.sender " +
    "WHERE m.member = ? AND c.sent >= m.joined AND c.sent >= ? ORDER BY c.id DESC LIMIT ?"
  ).bind(accountId, t - KEEP_MS, MAX_MESSAGES).all();
  const messages = result.results.reverse();
  if (!messages.length) {
    const member = await db.prepare("SELECT 1 FROM party_members WHERE member = ?").bind(accountId).first();
    if (!member) return json({ error: "no_party" }, 403);
  }
  return json({ messages, reporting: true });
}
