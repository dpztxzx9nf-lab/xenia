// Private, bounded moderation storage for the two authenticated chat adapters.
export const CHAT_KEEP_MS = 30 * 60 * 1000;
const REPORT_KEEP_MS = 7 * 24 * 60 * 60 * 1000;
const MAX_REPORTS = 1000;
const REASONS = new Set(["harassment", "spam", "other"]);
const reply = (body, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});

// The alias is random and distinct from the internal account identifier. Reuse it
// across channels so muting survives renames without publishing the account ID.
export function ensureChatAlias(db, accountId) {
  return db.prepare(
    "INSERT OR IGNORE INTO chat_aliases (account, alias) " +
    "SELECT id, lower(hex(randomblob(16))) FROM accounts WHERE id = ?"
  ).bind(accountId);
}

export async function reportChat(db, accountId, report, scope, rateOk, t) {
  if (!report || !Number.isSafeInteger(report.id) || report.id < 1 || !REASONS.has(report.reason)) {
    return reply({ error: "report_bad" }, 400);
  }
  if (!(await rateOk(db, "chat-report:" + accountId, 5, 60_000))) {
    return reply({ error: "slow_down" }, 429);
  }

  // Scope is selected by the authenticated adapter, not the HTTP client. For
  // private chat, eligibility and insertion are a single statement, so leaving
  // or switching parties cannot race the authorization check.
  const party = scope === "party";
  const statement = party
    ? "FROM party_members m JOIN party_members l ON l.member = m.leader AND l.leader = l.member " +
      "JOIN party_chat c ON c.leader = m.leader AND c.epoch = l.joined " +
      "WHERE m.member = ? AND c.sent >= m.joined AND c.id = ? AND c.sender <> m.member"
    : "FROM global_chat c JOIN accounts a ON a.id = ? " +
      "WHERE c.id = ? AND c.sender <> a.id";
  const args = [scope, accountId, report.reason, t, accountId, report.id, t - CHAT_KEEP_MS, MAX_REPORTS];
  await db.prepare("DELETE FROM chat_reports WHERE received < ?").bind(t - REPORT_KEEP_MS).run();
  const saved = await db.prepare(
    "INSERT OR IGNORE INTO chat_reports (channel, reporter, reason, received, message_id, sender, body, sent) " +
    "SELECT ?, ?, ?, ?, c.id, c.sender, c.body, c.sent " + statement +
    " AND c.sent >= ? AND (SELECT count(*) FROM chat_reports) < ? RETURNING message_id"
  ).bind(...args).first();
  if (saved) return reply({ ok: true });
  // Only check the caller's own previous report; no message visibility oracle.
  const previous = await db.prepare(
    "SELECT 1 FROM chat_reports WHERE channel = ? AND reporter = ? AND message_id = ?"
  ).bind(scope, accountId, report.id).first();
  return previous ? reply({ ok: true }) : reply({ error: "report_unavailable" }, 409);
}
