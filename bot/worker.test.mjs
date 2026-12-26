// node --test bot/*.test.mjs
import assert from "node:assert/strict";
import { afterEach, beforeEach, test } from "node:test";
import { ABOUT, dress, NAME } from "./profile.mjs";
import worker from "./worker.js";

const env = { BOT_TOKEN: "1:t", BOT_NAME: "sinov_bot", OWNER: "77", HOOK_SECRET: "maxfiy" };
const real = globalThis.fetch;
let calls, replies;

beforeEach(() => {
  calls = [];
  replies = {};
  globalThis.fetch = async (url, init) => {
    const method = url.split("/").pop();
    calls.push({ method, ...JSON.parse(init.body) });
    return Response.json(replies[method] ?? { ok: true, result: { message_id: 500 + calls.length } });
  };
});
afterEach(() => { globalThis.fetch = real; });

const post = (path, body, headers = {}, e = env) =>
  worker.fetch(new Request("https://x.dev" + path, { method: "POST", headers, body: typeof body === "string" ? body : JSON.stringify(body) }), e);
const app = (text, e) => post("/fikr", { text }, {}, e);
const telegram = (message, secret = env.HOOK_SECRET) => post("/telegram", { message }, { "x-telegram-bot-api-secret-token": secret });
const aziz = { id: 42, first_name: "Aziz", username: "aziz", language_code: "uz" };
const friend = (m, from = aziz) => ({ message_id: 9, chat: { id: from.id, type: "private" }, from, ...m });
const owner = (m) => ({ message_id: 10, chat: { id: 77, type: "private" }, from: { id: 77, first_name: "Egasi" }, ...m });

test("feedback arrives letter for letter, and its link is answered", async () => {
  const text = "#chinni Xato\n\nDisk xaritasi oçilmayapti + 100% <b>\n\nCubeam 0.7.1, macOS 27.3";
  const { reply } = await (await app(text)).json();
  assert.equal(calls[0].text, text);
  assert.equal(calls[0].chat_id, "77");
  const start = new URL(reply).searchParams.get("start");
  assert.match(reply, /^https:\/\/t\.me\/sinov_bot\?start=/);
  assert.match(start, /^[\w-]{1,64}$/);

  await telegram(friend({ text: "/start " + start }));
  assert.equal(calls[1].chat_id, "77");
  assert.equal(calls[1].text.split("\n")[0], "Aziz (@aziz) · #u42");
  assert.equal(calls[1].reply_parameters.message_id, 501);
  assert.equal(calls[2].chat_id, 42);
  assert.match(calls[2].text, /yetib bordi/);
});

test("a made-up link claims nothing", async () => {
  await telegram(friend({ text: "/start 501_AAAAAAAAAAAAAAAAAAAA" }));
  assert.deepEqual(calls.map((c) => c.chat_id), [42]);
});

test("only the app's own shape gets through", async () => {
  for (const text of ["salom", "#chinni Xato", "#chinni Xato\n\n  ", "Aziz · #u42\n\nsalom", "#chinni Xato · #u42\n\nsalom", "#chinni Xato\n\n" + "a".repeat(2600), 5, null]) {
    assert.equal((await app(text)).status, 400, String(text).slice(0, 30));
  }
  assert.equal((await post("/fikr", "{")).status, 400);
  assert.equal((await worker.fetch(new Request("https://x.dev/fikr"), env)).status, 404);
  assert.equal((await post("/", {})).status, 404);
  assert.equal((await app("#chinni Xato\n\nsalom", {})).status, 503);
  assert.equal(calls.length, 0);
});

test("too many at once are turned away", async () => {
  const full = { limit: async () => ({ success: false }) }, free = { limit: async () => ({ success: true }) };
  assert.equal((await app("#chinni Xato\n\nsalom", { ...env, PER_PERSON: full, ALTOGETHER: free })).status, 429);
  assert.equal((await app("#chinni Xato\n\nsalom", { ...env, PER_PERSON: free, ALTOGETHER: full })).status, 429);
  assert.equal(calls.length, 0);
});

test("the app hears when Telegram did not take it", async () => {
  replies.sendMessage = { ok: false, error_code: 429 };
  assert.equal((await app("#chinni Xato\n\nsalom")).status, 502);
});

test("only Telegram may knock on its door", async () => {
  for (const s of ["", "boşqa", "maxfi"]) assert.equal((await telegram(friend({ text: "salom" }), encodeURIComponent(s))).status, 403);
  assert.equal(calls.length, 0);
});

test("a friend's words and pictures reach the author with a name", async () => {
  await telegram(friend({ text: "Yana bir gap" }));
  assert.equal(calls[0].text, "Aziz (@aziz) · #u42\n\nYana bir gap");
  assert.equal(calls[1].method, "setMessageReaction");
  calls = [];
  await telegram(friend({ photo: [{}], caption: "mana" }));
  assert.equal(calls[0].method, "copyMessage");
  assert.equal(calls[0].caption, "Aziz (@aziz) · #u42\n\nmana");
  calls = [];
  await telegram(friend({ sticker: {} }));
  assert.deepEqual(calls.map((c) => c.method), ["copyMessage", "sendMessage", "setMessageReaction"]);
  assert.equal(calls[0].caption, undefined);
  assert.equal(calls[1].text, "Aziz (@aziz) · #u42");
  calls = [];
  await telegram(friend({ text: "a".repeat(4096) }));
  assert.deepEqual(calls.map((c) => c.method), ["copyMessage", "sendMessage", "setMessageReaction"]);
});

test("the author's answer goes to the person named, whatever the name holds", async () => {
  const to = (text, more = {}) => ({ from: { is_bot: true }, text, ...more });
  await telegram(owner({ text: "Tuzatdim", reply_to_message: to("Aziz (@aziz) · #u42\n\nsalom · #u99") }));
  assert.equal(calls[0].method, "copyMessage");
  assert.equal(calls[0].chat_id, "42");
  calls = [];
  await telegram(owner({ text: "Rahmat", reply_to_message: { from: { is_bot: true }, caption: "Aziz · #u42\n\nmana" } }));
  assert.equal(calls[0].chat_id, "42");
  // A name that pretends to be another person's line.
  calls = [];
  await telegram(friend({ text: "salom" }, { id: 43, first_name: "Ali · #u42\n", last_name: "#u42" }));
  const line = calls[0].text.split("\n")[0];
  calls = [];
  await telegram(owner({ text: "Salom", reply_to_message: to(line) }));
  assert.equal(calls[0].chat_id, "43");
});

test("the author is told when there is nobody to answer", async () => {
  await telegram(owner({ text: "Kimga?" }));
  await telegram(owner({ text: "Rahmat", reply_to_message: { from: { is_bot: true }, text: "#chinni Xato\n\nyiqildi · #u42" } }));
  // The author's own words are never taken for a person's line.
  await telegram(owner({ text: "Rahmat", reply_to_message: { from: { is_bot: false }, text: "Aziz · #u42" } }));
  assert.ok(calls.length === 3 && calls.every((c) => c.chat_id === "77" && c.method === "sendMessage"));
  calls = [];
  replies.copyMessage = { ok: false, error_code: 403 };
  await telegram(owner({ text: "Rahmat", reply_to_message: { from: { is_bot: true }, text: "Aziz · #u42" } }));
  assert.match(calls[1].text, /töxtatib/);
});

test("Telegram is asked to bring a message again only when it was lost on the way", async () => {
  replies.sendMessage = { ok: false, error_code: 502 };
  assert.equal((await telegram(friend({ text: "salom" }))).status, 500);
  replies.sendMessage = { ok: false, error_code: 400 };
  assert.equal((await telegram(friend({ text: "salom" }))).status, 200);
  assert.equal((await telegram({ ...friend({ text: "salom" }), chat: { id: -5, type: "group" } })).status, 200);
});

test("speaks the friend's language", async () => {
  for (const [code, start] of [["ru", "Здравствуйте"], ["uz", "Assalomu"], ["de", "Hello"], [undefined, "Hello"]]) {
    calls = [];
    await telegram(friend({ text: "/start" }, { ...aziz, language_code: code }));
    assert.ok(calls[0].text.startsWith(start));
  }
});

test("the bot's looks fit what Telegram takes, and only the picture goes as a file", async () => {
  for (const a of Object.values(ABOUT)) assert.ok(a.description.length <= 512 && a.short.length <= 120 && a.description.includes(NAME));
  const sent = [];
  const refused = await dress(async (method, body) => { sent.push([method, body]); return method === "setMyName" ? { ok: false, description: "Too Many Requests" } : { ok: true }; }, new Uint8Array([1, 2, 3]));
  assert.deepEqual(refused, ["setMyName: Too Many Requests"]);
  assert.deepEqual(sent.map(([m]) => m), ["setMyName", ...Object.keys(ABOUT).flatMap(() => ["setMyDescription", "setMyShortDescription"]), "setMyProfilePhoto"]);
  assert.equal(sent.at(-1)[1].get("picture").size, 3);
  assert.ok(sent.slice(0, -1).every(([, b]) => !(b instanceof FormData)));
});
