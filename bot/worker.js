// Carries feedback from the app to its author in Telegram, and the author's answers back. Runs on Cloudflare Workers.
// It keeps nothing: who to answer is read from the message being answered. It logs nothing either.
// Secrets: BOT_TOKEN, BOT_NAME, OWNER (the author's chat) and HOOK_SECRET. `setup.mjs` puts them in.

const MOST = 2600; // the app's own limit and the lines it adds
const FIRST_LINE = /^#chinni [^\n#·]{1,40}$/;
const PERSON = / · #u(\d{1,16})$/;
const CAPTIONED = ["photo", "video", "animation", "document", "audio", "voice"];

export default {
  async fetch(request, env) {
    if (!env.BOT_TOKEN || !env.OWNER || !env.HOOK_SECRET) return say(503);
    const path = new URL(request.url).pathname;
    if (request.method !== "POST") return say(404);
    if (path === "/fikr") return fromApp(request, env);
    if (path === "/telegram") return fromTelegram(request, env);
    return say(404);
  },
};

// MARK: From the app

async function fromApp(request, env) {
  if (Number(request.headers.get("content-length") ?? 0) > 20_000) return say(413);
  const who = request.headers.get("cf-connecting-ip") ?? "?";
  // Counted by Cloudflare for a minute and then forgotten.
  for (const [limit, key] of [[env.PER_PERSON, who], [env.ALTOGETHER, "all"]]) {
    if (limit && !(await limit.limit({ key })).success) return say(429);
  }
  let text;
  try { text = (await request.json()).text; } catch { return say(400); }
  if (typeof text !== "string" || text.length > MOST) return say(400);
  text = text.trim();
  // The first line is where the author's answers look for a person, so nobody else may write it freely.
  const [first, ...rest] = text.split("\n");
  if (!FIRST_LINE.test(first) || !rest.join("").trim()) return say(400);

  const sent = await call(env, "sendMessage", { chat_id: env.OWNER, text, link_preview_options: { is_disabled: true } });
  if (!sent.ok) return say(502);
  const id = sent.result.message_id;
  return Response.json({ reply: `https://t.me/${env.BOT_NAME}?start=${id}_${await seal(env, id)}` });
}

// MARK: From Telegram

async function fromTelegram(request, env) {
  if (!(await same(request.headers.get("x-telegram-bot-api-secret-token") ?? "", env.HOOK_SECRET))) return say(403);
  const m = (await request.json()).message;
  if (!m || m.chat?.type !== "private" || !m.from) return say(200);
  const done = String(m.chat.id) === String(env.OWNER) ? await answer(m, env) : await pass(m, env);
  // Telegram brings the message again after an error on the way.
  return say(done ? 200 : 500);
}

/** A friend's message goes to the author, with a line that says who wrote it. */
async function pass(m, env) {
  const t = words(m.from.language_code), header = `${name(m.from)} · #u${m.from.id}`;
  const start = /^\/start(?:\s+(\d+)_([\w-]+))?/.exec(m.text ?? "");
  if (start) {
    const [, id, mark] = start;
    // Whoever holds the link the app was given wrote that feedback.
    const isAuthor = id && (await same(mark, await seal(env, id)));
    if (isAuthor) {
      const told = await call(env, "sendMessage", {
        chat_id: env.OWNER, text: `${header}\n\nŞu fikrni yozgan odam. Javob beriş uçun şu xabarga javob yozing.`,
        reply_parameters: { message_id: Number(id), allow_sending_without_reply: true },
      });
      if (lost(told)) return false;
    }
    await call(env, "sendMessage", { chat_id: m.chat.id, text: isAuthor ? t.linked : t.hello });
    return true;
  }

  let sent;
  const caption = m.caption ? `${header}\n\n${m.caption}` : header;
  if (m.text && header.length + m.text.length < 4000) {
    sent = await call(env, "sendMessage", { chat_id: env.OWNER, text: `${header}\n\n${m.text}`, link_preview_options: { is_disabled: true } });
  } else {
    const fits = CAPTIONED.some((k) => m[k]) && caption.length <= 1000;
    sent = await call(env, "copyMessage", { chat_id: env.OWNER, from_chat_id: m.chat.id, message_id: m.message_id, ...(fits && { caption }) });
    // A sticker has no room for a name, so the name follows it.
    if (sent.ok && !fits) {
      sent = await call(env, "sendMessage", { chat_id: env.OWNER, text: header, reply_parameters: { message_id: sent.result.message_id, allow_sending_without_reply: true } });
    }
  }
  if (lost(sent)) return false;
  if (sent.ok) await thumb(m, env); else await call(env, "sendMessage", { chat_id: m.chat.id, text: t.failed });
  return true;
}

/** The author's answer goes to the person named in the message that is being answered. */
async function answer(m, env) {
  const tell = (text) => call(env, "sendMessage", { chat_id: env.OWNER, text, reply_parameters: { message_id: m.message_id, allow_sending_without_reply: true } });
  if (m.text?.startsWith("/start")) { await tell("Hammasi tayyor. Fikrlar şu yerga keladi. Javob beriş uçun odamning xabariga javob yozing."); return true; }
  const to = m.reply_to_message;
  if (!to) { await tell("Kimga javob berişni bilişim uçun uning xabariga javob qilib yozing."); return true; }
  const person = to.from?.is_bot && PERSON.exec((to.text ?? to.caption ?? "").split("\n")[0])?.[1];
  if (!person) { await tell("Bu xabarni yozgan odam Telegramda körinmagan. U Cubeamʼda «Telegramda davom etiş» tugmasini bossa, şu yerda çiqadi va javob bera olasiz."); return true; }
  const sent = await call(env, "copyMessage", { chat_id: person, from_chat_id: m.chat.id, message_id: m.message_id });
  if (lost(sent)) return false;
  if (sent.ok) await thumb(m, env); else await tell(sent.error_code === 403 ? "Yetib bormadi: bu odam botni töxtatib qöygan." : "Yetib bormadi. Boşqa körinişda yuborib köring.");
  return true;
}

// MARK: Small things

const WORDS = {
  uz: {
    hello: "Assalomu alaykum! Cubeam haqida fikringiz, savolingiz yoki ekran rasmi bölsa, şu yerga yuboring.",
    linked: "Assalomu alaykum! Fikringiz yetib bordi. Javob şu yerga keladi. Qöşimça gapingiz yoki ekran rasmi bölsa, yuboravering.",
    failed: "Bu xabarni yetkazib bölmadi. Matn yoki rasm qilib yuborib köring.",
  },
  ru: {
    hello: "Здравствуйте! Если есть мысли или вопросы о Cubeam либо снимок экрана, отправьте их сюда.",
    linked: "Здравствуйте! Ваш отзыв дошёл. Ответ придёт сюда. Если хотите что-то добавить или показать снимок экрана, отправляйте.",
    failed: "Не получилось передать это сообщение. Попробуйте отправить текстом или картинкой.",
  },
  en: {
    hello: "Hello! If you have thoughts or questions about Cubeam, or a screenshot, send them here.",
    linked: "Hello! Your feedback has arrived. The answer will come here. If you want to add something or show a screenshot, go ahead.",
    failed: "This message could not be passed on. Try sending it as text or a picture.",
  },
};
const words = (code) => WORDS[(code ?? "").slice(0, 2)] ?? WORDS.en;

/** The name as the person wrote it, without the signs that the line around it is read by. */
function name(from) {
  const full = [from.first_name, from.last_name].filter(Boolean).join(" ").replace(/[\s#·]+/g, " ").trim().slice(0, 60) || "?";
  return from.username ? `${full} (@${from.username})` : full;
}

const thumb = (m, env) => call(env, "setMessageReaction", { chat_id: m.chat.id, message_id: m.message_id, reaction: [{ type: "emoji", emoji: "👍" }] });

async function call(env, method, body) {
  try {
    const r = await fetch(`${env.TELEGRAM ?? "https://api.telegram.org"}/bot${env.BOT_TOKEN}/${method}`, {
      method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body),
    });
    return await r.json();
  } catch { return { ok: false, error_code: 0 }; }
}
/** Worth another try, unlike a refusal. */
const lost = (r) => !r.ok && (r.error_code === 0 || r.error_code === 429 || r.error_code >= 500);

const bytes = (s) => new TextEncoder().encode(s);
async function sign(key, text) {
  const k = await crypto.subtle.importKey("raw", bytes(key), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", k, bytes(text)));
}
/** Proves that a link came from here, so that nobody can claim a message by guessing its number. */
async function seal(env, id) {
  return btoa(String.fromCharCode(...(await sign(env.HOOK_SECRET, `fikr ${id}`)).slice(0, 15))).replaceAll("+", "-").replaceAll("/", "_");
}
/** Takes equally long whether the first letter differs or the last. */
async function same(a, b) {
  const [x, y] = await Promise.all([sign("same", a), sign("same", b)]);
  return x.reduce((d, v, i) => d | (v ^ y[i]), 0) === 0;
}
const say = (status) => new Response(null, { status });
