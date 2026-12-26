// Sets the feedback bot up from start to finish: node bot/setup.mjs
// The bot's key is typed here without being shown. It goes to Telegram and into Cloudflare's secrets, and is never written to this Mac.
// Running it again is fine: that is also how a new key is put in.
import { spawn, spawnSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createInterface } from "node:readline/promises";
import { dress } from "./profile.mjs";

const here = import.meta.dirname, wrangler = ["--yes", "wrangler@4"];
const say = (s = "") => console.log(s);
const stop = (s) => { say(`\n✗ ${s}`); process.exit(1); };
const ask = async (q) => { const r = createInterface({ input: process.stdin, output: process.stdout }); const a = await r.question(q); r.close(); return a.trim(); };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

/** Reads a line without showing it. */
function secret(question) {
  return new Promise((done) => {
    process.stdout.write(question);
    let text = "";
    process.stdin.setRawMode(true).setEncoding("utf8").resume();
    process.stdin.on("data", function take(part) {
      for (const c of part) {
        if (c === "\u0003") process.exit(1);
        if (c === "\r" || c === "\n") {
          process.stdin.off("data", take).setRawMode(false).pause();
          process.stdout.write("\n");
          // Some terminals wrap pasted text in signs of their own.
          return done(text.replace(/\u001b?\[20[01]~/g, "").trim());
        }
        text = c === "\u007f" ? text.slice(0, -1) : text + c;
      }
    });
  });
}

let token;
async function telegram(method, body = {}) {
  try {
    const plain = !(body instanceof FormData);
    const r = await fetch(`https://api.telegram.org/bot${token}/${method}`, { method: "POST", ...(plain && { headers: { "content-type": "application/json" } }), body: plain ? JSON.stringify(body) : body });
    return await r.json();
  } catch { return { ok: false, description: "internet" }; }
}

if (!process.stdin.isTTY) stop("Buni Terminal oynasida ishga tushiring.");

say("1/4  Bot kaliti");
token = await secret("     BotFather bergan kalitni qoʻying va Enter bosing (ekranda koʻrinmaydi): ");
if (!/^\d+:[\w-]{30,}$/.test(token)) stop("Bu bot kalitiga oʻxshamaydi. U 123456789:AAE… koʻrinishida boʻladi.");
const me = await telegram("getMe");
if (!me.ok) stop(me.description === "internet" ? "Telegramga ulanib boʻlmadi." : "Telegram bu kalitni tanimadi.");
const bot = me.result.username;
say(`     ✓ @${bot}`);
const refused = await dress(telegram, readFileSync(join(here, "avatar.jpg")));
say(refused.length ? `     Nomi yoki rasmi toʻliq qoʻyilmadi (${refused.join("; ")}). Bot baribir ishlaydi.` : "     ✓ Nomi, tavsifi va rasmi qoʻyildi");

say("\n2/4  Fikrlar kimga borsin");
const code = randomBytes(9).toString("base64url"), door = `https://t.me/${bot}?start=${code}`;
await telegram("deleteWebhook");
say(`     Telegram ochiladi. START (Boshlash) tugmasini bosing.\n     Ochilmasa: ${door}`);
spawn("open", [door], { stdio: "ignore" }).on("error", () => {});
let owner, next = 0;
for (const end = Date.now() + 600_000; !owner && Date.now() < end;) {
  const got = await telegram("getUpdates", { offset: next, timeout: 25, allowed_updates: ["message"] });
  if (!got.ok) { await wait(2000); continue; }
  for (const u of got.result) {
    next = u.update_id + 1;
    if (u.message?.text === `/start ${code}` && u.message.chat.type === "private") owner = u.message.chat;
  }
}
if (!owner) stop("10 daqiqa ichida START bosilmadi. Qaytadan ishga tushiring.");
say(`     ✓ ${[owner.first_name, owner.last_name].filter(Boolean).join(" ")}`);

say("\n3/4  Cloudflare (birinchi marta bir-ikki daqiqa ketadi)");
const run = (args, more = {}) => spawnSync("npx", [...wrangler, ...args], { cwd: here, stdio: "inherit", ...more });
const who = run(["whoami", "--json"], { stdio: ["ignore", "pipe", "ignore"], encoding: "utf8" });
if (who.error) stop("npx topilmadi, Node.js kerak.");
let isIn = false;
try { isIn = JSON.parse(who.stdout).loggedIn === true; } catch {}
if (!isIn) {
  say("     Brauzer ochiladi: hisobingizga kiring (yoʻq boʻlsa, bepul oching) va Allow bosing.");
  // wrangler gives up after two minutes, which is too short for somebody who opens an account first.
  while (run(["login"]).status !== 0) await ask("     Hali kirilmadi. Hisob tayyor boʻlgach, Enter bosing, sahifa yana ochiladi: ");
}
const notes = mkdtempSync(join(tmpdir(), "chinni-bot-")), file = join(notes, "out.json");
if (run(["deploy"], { env: { ...process.env, WRANGLER_OUTPUT_FILE_PATH: file } }).status !== 0) stop("Cloudflarega joylab boʻlmadi. Yuqoridagi yozuvni menga koʻrsating.");
let address;
try { address = /https:\/\/[\w.-]+\.workers\.dev/.exec(readFileSync(file, "utf8"))?.[0]; } catch {}
rmSync(notes, { recursive: true, force: true });
address ??= /https:\/\/[\w.-]+\.workers\.dev/.exec(await ask("     Yuqorida chiqqan https://….workers.dev manzilini qoʻying: "))?.[0];
if (!address) stop("Manzil topilmadi.");
const hook = randomBytes(32).toString("base64url");
const keys = JSON.stringify({ BOT_TOKEN: token, BOT_NAME: bot, OWNER: String(owner.id), HOOK_SECRET: hook });
if (run(["secret", "bulk"], { input: keys, stdio: ["pipe", "inherit", "inherit"] }).status !== 0) stop("Kalitni Cloudflarega qoʻyib boʻlmadi.");

say("\n4/4  Sinov");
const set = await telegram("setWebhook", { url: `${address}/telegram`, secret_token: hook, allowed_updates: ["message"], drop_pending_updates: true });
if (!set.ok) stop(`Telegram manzilni qabul qilmadi: ${set.description}`);
let ok = false;
// A new address takes a little while to come up.
for (let i = 0; i < 12 && !ok; i++) {
  if (i) await wait(5000);
  ok = await fetch(`${address}/fikr`, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ text: "#chinni Sinov\n\nBot işlayapti. Fikrlar şu yerga keladi." }) }).then((r) => r.ok, () => false);
}
if (!ok) stop(`Bot joylandi, lekin sinov xabari oʻtmadi. Manzil: ${address}`);
say(`     ✓ Telegramga sinov xabari keldi\n\nTayyor. Shu manzilni Claudega yuboring:\n\n  ${address}\n\nU maxfiy emas, ilovada ochiq turadi. Ichida ismingiz yoki pochtangiz koʻrinsa, ayting, almashtiramiz.\n`);
