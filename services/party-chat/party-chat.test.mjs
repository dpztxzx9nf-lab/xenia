import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { globalChat } from './global-chat.mjs';
import { partyChat } from './party-chat.mjs';

const sql = new DatabaseSync(':memory:');
sql.exec('CREATE TABLE accounts (id TEXT PRIMARY KEY, name TEXT NOT NULL);' +
  'CREATE TABLE party_members (member TEXT PRIMARY KEY, leader TEXT NOT NULL, joined INTEGER NOT NULL);');
sql.exec(readFileSync(new URL('./party-chat.sql', import.meta.url), 'utf8'));
const DB = {
  prepare(source) {
    return { bind: (...args) => ({
      first: async () => sql.prepare(source).get(...args) ?? null,
      all: async () => ({ results: sql.prepare(source).all(...args) }),
      run: async () => sql.prepare(source).run(...args),
    }) };
  },
  batch: async (statements) => Promise.all(statements.map(s => s.run())),
};
const id = { a: 'fixture-a', b: 'fixture-b', c: 'fixture-c' };
for (const [key, value] of Object.entries(id)) {
  sql.prepare('INSERT INTO accounts VALUES (?, ?)').run(value, 'Player ' + key.toUpperCase());
}
const join = (member, leader, joined) => sql.prepare('INSERT OR REPLACE INTO party_members VALUES (?,?,?)').run(member, leader, joined);
const leave = (member) => sql.prepare('DELETE FROM party_members WHERE member=?').run(member);
let now = 1_000_000;
let limited = false;
const chat = async (who, data = {}) => {
  const r = await partyChat({ DB }, who, data, async () => !limited, () => now);
  assert.equal(r.headers.get('Cache-Control'), 'no-store');
  return [r.status, await r.json()];
};
join(id.a, id.a, now);
assert.equal((await chat('', {text: 'Anything'}))[0], 401);
assert.equal((await chat(id.c, {leader:id.a}))[0], 403);
assert.equal((await chat(id.c, {text: 'Not a member', leader:id.a}))[0], 403);
now += 10;
assert.equal((await chat(id.a, {text: 'Before your invite'}))[0], 200);
now += 10;
join(id.b, id.a, now);
assert.deepEqual(await chat(id.b), [200, {messages:[], reporting:true}]);
now += 10;
assert.equal((await chat(id.b, {text: '[b]Hi[/b]', name:'Not Player B'}))[0], 200);
const [status, body] = await chat(id.a);
assert.equal(status, 200);
assert.deepEqual(body.messages.map(({name, text}) => [name, text]),
  [['Player A','Before your invite'], ['Player B','[b]Hi[/b]']]);
assert.equal((await chat(id.b, {text:' '.repeat(8)}))[0], 400);
assert.equal((await chat(id.b, {text:'a'.repeat(241)}))[0], 400);
limited = true;
assert.equal((await chat(id.b, {text:'Rate-limited'}))[0], 429);
limited = false;
leave(id.b);
assert.equal((await chat(id.b))[0], 403);
leave(id.a);
now += 10;
join(id.a, id.a, now);
join(id.b, id.a, now);
assert.deepEqual(await chat(id.a), [200, {messages:[], reporting:true}]);
for (let i = 0; i < 64; i++) {
  now++;
  assert.equal((await chat(id.a, {text:'Fixture '+i}))[0], 200);
}
assert.equal((await chat(id.b))[1].messages.length, 60);
now += 30 * 60 * 1000 + 1;
assert.deepEqual(await chat(id.b), [200, {messages:[], reporting:true}]);
await chat(id.a, {text:'Cleaned up'});
assert.equal(sql.prepare('SELECT COUNT(*) AS n FROM party_chat').get().n, 1);
console.log('PASS: authenticated party chat, correct sender, bounded messages, member-only history, leave/rejoin isolation, expiry and rate limits.');


const global = async (who, data = {}) => {
  const response = await globalChat({ DB }, who, data, async () => !limited, () => now);
  assert.equal(response.headers.get('Cache-Control'), 'no-store');
  return [response.status, await response.json()];
};
assert.equal((await global(''))[0], 401);
assert.equal((await global('', { text: 'Unsigned' }))[0], 401);
assert.equal((await global('missing-account', { text: 'Unknown' }))[0], 401);
assert.equal((await global(id.c, { text: 'Hello lobby', name: 'Other name', place: 'world' }))[0], 200);
assert.deepEqual((await global(id.a, { place: 'menu' }))[1].messages.map(m => [m.name, m.text]),
  [['Player C', 'Hello lobby']]);
assert.equal((await chat(id.a))[1].messages.some(m => m.text === 'Hello lobby'), false);
assert.equal((await global(id.b))[1].messages.some(m => m.text === 'Cleaned up'), false);
assert.equal((await global(id.c, { text: 'a'.repeat(241) }))[0], 400);
assert.equal((await global(id.c, { text: '  ' }))[0], 400);
limited = true;
assert.equal((await global(id.c))[0], 429);
assert.equal((await global(id.c, { text: 'Rate-limited' }))[0], 429);
limited = false;
for (let i = 0; i < 64; i++) {
  now++;
  assert.equal((await global(id.c, { text: 'Fixture '+i }))[0], 200);
}
assert.equal((await global(id.b))[1].messages.length, 60);
now += 30 * 60 * 1000 + 1;
assert.deepEqual(await global(id.c), [200, {messages:[], reporting:true}]);
await global(id.c, {text: 'Fresh'});
assert.equal(sql.prepare('SELECT COUNT(*) AS n FROM global_chat').get().n, 1);
console.log('PASS: signed-in nonmembers share global history, independent of party chat, with expiry and rate limits.');

// Mere scope claims do not grant access to private party history.
now += 1;
await chat(id.b, {text: "Private report fixture"});
const privateFeed = (await chat(id.a))[1];
const privateMessage = privateFeed.messages.at(-1);
const report = {id: privateMessage.id, reason: "harassment", sender: id.c, body: "not actual body"};
assert.equal(privateFeed.reporting, true);
assert.match(privateMessage.sender_key, /^[0-9a-f]{32}$/);
assert.equal(privateMessage.own, 0);
assert.equal((await chat(id.b))[1].messages.at(-1).own, 1);
assert.equal((await chat(id.c, {report}))[0], 409);
assert.equal((await chat(id.b, {report}))[0], 409);
assert.equal((await chat(id.a, {report:{...report,reason:"bogus"}}))[0], 400);
const [attentionStatus, attention] = await chat(id.a, {attention:true});
assert.equal(attentionStatus, 200);
assert.deepEqual(attention, {latest:privateMessage.id});
assert.equal((await chat(id.a, {report}))[0], 200);
assert.equal((await chat(id.a, {report}))[0], 200);
const stored = sql.prepare("SELECT * FROM chat_reports").all();
assert.equal(stored.length, 1);
assert.equal(stored[0].body, "Private report fixture");
assert.equal(stored[0].sender, id.b);
assert.equal(stored[0].reporter, id.a);
assert.equal(stored[0].channel, "party");
leave(id.a);
assert.equal((await chat(id.b, {report}))[0], 409);
assert.deepEqual((await chat(id.b, {attention:true}))[1], {latest:0});
assert.equal((await global(id.b, {text:"Global report fixture"}))[0], 200);
const globalFeed = (await global(id.c))[1];
const globalMessage = globalFeed.messages.at(-1);
assert.equal(globalMessage.sender_key, privateMessage.sender_key);
assert.equal(globalFeed.reporting, true);
sql.prepare("UPDATE accounts SET name=? WHERE id=?").run("Renamed B", id.b);
assert.equal((await global(id.c))[1].messages.at(-1).sender_key, privateMessage.sender_key);
assert.equal((await global(id.b, {report:{id:globalMessage.id,reason:"spam"}}))[0], 409);
assert.equal((await global(id.c, {report:{id:globalMessage.id,reason:"spam"}}))[0], 200);
assert.equal(sql.prepare("SELECT count(*) AS n FROM chat_reports WHERE channel='global'").get().n, 1);
now += 7 * 24 * 60 * 60 * 1000 + 1;
assert.equal((await global(id.c, {report:{id:globalMessage.id,reason:"spam"}}))[0], 409);
assert.equal(sql.prepare("SELECT count(*) AS n FROM chat_reports").get().n, 0);
console.log("PASS: report scope, random stable mute aliases, report capability, sender integrity, deduplication, and expiry.");
