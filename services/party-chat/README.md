# Party chat adapter

This is a local release candidate for the Xenia accounts Worker, not a new relay or a deployment. The current public accounts service already supports friends and invites, but does not expose the chat route yet.

To integrate it into the accounts Worker, add its SQL as the next migration, import the adapter, and dispatch this route beside the authenticated party endpoints:

    case '/v1/party/chat': return withDevice(env, b, (env2, d, b2) => partyChat(env2, d.account_id, b2, rateOk));

Do not deploy the adapter as a standalone unauthenticated Worker. Use existing request limits and account data bindings. The game reads the route with an empty payload (besides its existing session field) and sends with a single text field. It uses the existing authenticated account service, not the world relay. Keep the account service deployment separate from the Godot export; the public Windows ZIP is not sufficient to enable this route.

Messages are plain text, not shown to someone who is not in the party, and not carried over to a new party. The recent-chat window is 30 minutes and 60 messages; expired rows are cleaned up during sends. Before any hosted rollout, wire the expiration query to the Worker’s routine cleanup so inactive parties’ expired rows are also removed. No messages or session data belong in source control.


## Global tab

Mount the separate global handler behind the same verified device check:

    case '/v1/chat/global': return withDevice(env, b, (env2, d, b2) => globalChat(env2, d.account_id, b2, rateOk));

Use the same database migration. It creates \`global_chat\` separately from party history. Accounts do not need party membership. Enforce the existing Worker request-size limit; the adapter rate-limits reads and sends independently. Keep the feed limited to signed-in players and return only public display names and plain message text. Add \`DELETE FROM global_chat WHERE sent < ?\` to the routine expiry cleanup. Before a public rollout, establish operator moderation and abuse reporting. The lobby and online PLAY scene share this endpoint; neither uses the world relay for chat.

### Social preferences and moderation

Each chat feed returns a separate random, stable sender alias (not the account ID) for client-side local mute. Reports are submitted to the authenticated chat route itself as {"report":{"id":123,"reason":"harassment"}}; reasons are harassment, spam, and other. The server reads the actual subject/body from the eligible message, refuses self-reports, checks party membership at insertion, and never exposes the private queue via a player endpoint. A successful response means queued, not reviewed. The operator must wire a private review process before production. `chat_reports` is limited to 1,000 pending reports and a seven-day window; add its timestamp cutoff to routine expiry cleanup and remove resolved entries. The party endpoint also supports {"attention":true}, which returns only the latest eligible received message ID (not the message). Purge aliases and private reports alongside account deletion per your data-handling policy.
