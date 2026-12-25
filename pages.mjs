// Sahifani rus va ingliz tillariga oʻgiradi: node pages.mjs
// Asosi index.html (oʻzbekcha) va words.txt. Natija: ru/index.html, en/index.html va page.js oʻqiydigan words.js. Ularni qoʻlda oʻzgartirma.
// words.txt: uch qator (oʻzbekcha, ruscha, inglizcha), oraligʻida boʻsh qator. Bir qator boʻlsa, hamma tilda shunday qoladi.
// %1 birinchi qiymat, {1:файл|файла|файлов} unga mos shakl. Hajmlar (2,4 GB) oʻzi oʻgiriladi.
import fs from 'fs';

const SITE = 'https://albatrospromotions.github.io/chinni/', MODULES = ['page.js', 'map.js', 'ribbon.js', 'naqsh.js'];
const words = new Map(), used = new Set(), missing = new Set();
for (const block of fs.readFileSync('words.txt', 'utf8').trim().split('\n\n')) {
  const [uz, ru = uz, en = uz, extra] = block.split('\n');
  if (extra !== undefined || words.has(uz)) throw new Error(`words.txt: ${uz}`);
  words.set(uz, { ru, en });
}
const size = (text, lang) => /^\d+(,\d+)? [KMG]B$/.test(text) && (lang === 'ru' ? text.replace('GB', 'ГБ').replace('MB', 'МБ').replace('KB', 'КБ') : text.replace(',', '.'));
// Son oʻlchovidan, tire va qisqa ruscha yordamchi soʻzlar yonidagidan ajralib, alohida qatorga tushmaydi.
const tidy = raw => { const text = raw.replace(/(\d) (?=[KMGКМГ][BБ])/g, '$1\u00a0'); return text.length < 24 ? text : text.replace(/ —/g, '\u00a0—').replace(/(?<=^|[\s«(\u00a0])([а-яё]{1,2}) (?=\S)/giu, '$1\u00a0'); };
const say = (text, lang) => {
  const key = text.trim().replace(/\s+/g, ' ');
  if (!key) return text;
  const word = size(key, lang) || words.get(key)?.[lang];
  used.add(key);
  if (!word) { missing.add(key); return text; }
  return text.replace(text.trim(), () => tidy(word));
};

const source = fs.readFileSync('index.html', 'utf8');
for (const lang of ['ru', 'en']) {
  let html = source.replace('<html lang="uz">', `<html lang="${lang}">`)
    // Yozuv teglar orasida va shu xossalarda.
    .replace(/>([^<>]+)</g, (all, text) => /\p{L}|\d/u.test(text) && !text.includes('classList') ? `>${say(text, lang)}<` : all)
    .replace(/ (alt|aria-label|content)="([^"]*\p{L}[^"]*)"/gu, (all, name, text) => / |ʼ|^\p{Lu}/u.test(text) && !/^(width=|summary_)|^\(/.test(text) ? ` ${name}="${say(text, lang)}"` : all)
    .replace(/ data-parts="([^"]+)"/g, (_, text) => ` data-parts="${text.split('|').map(t => say(t, lang)).join('|')}"`)
    .replace(/(rel="canonical" href|property="og:url" content)="[^"]+"/g, (_, name) => `${name}="${SITE}${lang}/"`)
    .replace('img/og.jpg', `img/og-${lang}.jpg`)
    .replace('content="uz_UZ"', `content="${{ ru: 'ru_RU', en: 'en_GB' }[lang]}"`)
    .replace('img/panel/', `img/panel/${lang}/`)
    // Tillar: qaysi biri ochiq, qolganlari qayerda.
    .replace(/<a ([^>]*)href="([^"]*)" data-lang="(\w+)"( aria-current="page")?/g, (_, rest, __, to) => `<a ${rest}href="${to === lang ? './' : to === 'uz' ? '../' : `../${to}/`}" data-lang="${to}"${to === lang ? ' aria-current="page"' : ''}`)
    .replace(/(src|href)="((?:img|fonts)\/|site\.css|page\.js)/g, (_, name, path) => `${name}="../${path}`);
  // Qidiruvda boshqa tildagi misol: ruscha sahifada oʻzbekchasi turadi.
  if (lang === 'ru') html = html.replace(/lang="ru">1 GB/, 'lang="uz">1 GB').replace('../fonts/RedHatText.woff2', '../fonts/GoogleSans.woff2').replace('../fonts/RedHatDisplay.woff2', '../fonts/Montserrat.woff2');
  fs.mkdirSync(lang, { recursive: true });
  fs.writeFileSync(`${lang}/index.html`, html);
}

// Skriptlardagi yozuvlar: tr('…') dagi har bir gap.
const spoken = new Set();
for (const file of MODULES) for (const [, text] of fs.readFileSync(file, 'utf8').matchAll(/\btr\('([^']+)'/g)) spoken.add(text);
for (const text of spoken) { used.add(text); if (!words.has(text)) missing.add(text); }
const table = [...spoken].filter(t => words.has(t) && (words.get(t).ru !== t || words.get(t).en !== t)).map(t => `  ${JSON.stringify(t)}: [${JSON.stringify(tidy(words.get(t).ru))}, ${JSON.stringify(tidy(words.get(t).en))}],`).join('\n');
fs.writeFileSync('words.js', `// pages.mjs yozadi, words.txt dan. Qoʻlda oʻzgartirma.
export const lang = ['ru', 'en'].includes(document.documentElement.lang) ? document.documentElement.lang : 'uz';
/** Lagandagi yozuvlar uchun, site.css dagi --text va --display bilan bir xil. */
export const FONTS = lang === 'ru' ? { text: '"Google Sans"', display: '"Montserrat"' } : { text: '"Red Hat Text"', display: '"Red Hat Display"' };
const WORDS = {
${table}
};
/** Oʻzbekchasi kalit: tr('Yana %@ ta', 3). */
export function tr(text, ...values) {
  if (lang === 'uz') { let i = 0; return text.replaceAll('%@', () => values[i++]); }
  const word = WORDS[text]?.[lang === 'ru' ? 0 : 1] ?? text;
  return word.replace(/\\{(\\d):([^}]+)\\}/g, (_, i, forms) => { const all = forms.split('|'), n = Math.abs(+values[i - 1]); return all[lang === 'en' ? +(n !== 1) : n % 10 === 1 && n % 100 !== 11 ? 0 : n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14) ? 1 : 2]; })
    .replace(/%(\\d)/g, (_, i) => values[i - 1]);
}
const UNITS = { GB: 'ГБ', MB: 'МБ', KB: 'КБ' };
/** 2.4, 'GB' → 2,4 GB, 2,4 ГБ yoki 2.4 GB. */
export const unit = name => lang === 'ru' ? UNITS[name] : name;
export const number = n => lang === 'en' ? String(n) : String(n).replace('.', ',');
export const size = (n, name = 'GB') => \`\${number(n)}\\u00a0\${unit(name)}\`;
`);

const idle = [...words.keys()].filter(k => !used.has(k));
if (missing.size) console.error('words.txt da yoʻq:\n  ' + [...missing].join('\n  '));
if (idle.length) console.error('Hech qayerda ishlatilmagan:\n  ' + idle.join('\n  '));
console.log(`${words.size} yozuv, skriptlarda ${spoken.size}`);
process.exitCode = missing.size || idle.length ? 1 : 0;
