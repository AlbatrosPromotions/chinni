// How the bot looks in Telegram: its name, picture and what it says about itself. `setup.mjs` puts it on.
// English is for everybody whose language is not here, as in `worker.js`.
export const NAME = "Cubeam";
export const ABOUT = {
  "": {
    // Up to 512 letters: seen in an empty chat, above START.
    description: "Cubeam is a free cleanup app for the Mac.\n\nFound a problem, or have an idea or a question? Write it here, screenshots are welcome. The author of Cubeam reads everything, and the answer comes to this chat.",
    // Up to 120 letters: seen on the bot's page and beside its link.
    short: "Problems, ideas and questions about Cubeam. The author of the app reads them all.",
  },
  uz: {
    description: "Cubeam: Macʼni tozalaydigan tekin ilova.\n\nXato topdingizmi, taklif yoki savolingiz bormi? Şu yerga yozing, ekran rasmini ham yuborsa böladi. Hammasini Cubeam muallifi özi öqiydi, javob ham şu yerga keladi.",
    short: "Cubeam haqida xato, taklif va savollar. Hammasini ilova muallifi özi öqiydi.",
  },
  ru: {
    description: "Cubeam: бесплатная программа для очистки Mac.\n\nНашли ошибку, есть идея или вопрос? Напишите сюда, можно прислать и снимок экрана. Всё читает сам автор Cubeam, ответ придёт в этот чат.",
    short: "Ошибки, идеи и вопросы о Cubeam. Всё читает сам автор программы.",
  },
};

/** Puts the looks on through `call(method, body)`. Returns what Telegram refused. */
export async function dress(call, picture) {
  const refused = [], put = async (method, body) => { const r = await call(method, body); if (!r.ok) refused.push(`${method}: ${r.description}`); };
  await put("setMyName", { name: NAME });
  for (const [language_code, a] of Object.entries(ABOUT)) {
    await put("setMyDescription", { description: a.description, language_code });
    await put("setMyShortDescription", { short_description: a.short, language_code });
  }
  const form = new FormData();
  form.set("photo", JSON.stringify({ type: "static", photo: "attach://picture" }));
  form.set("picture", new Blob([picture], { type: "image/jpeg" }), "cubeam.jpg");
  await put("setMyProfilePhoto", form);
  return refused;
}
