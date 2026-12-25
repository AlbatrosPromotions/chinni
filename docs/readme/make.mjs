// README rasmlarini uch tilda yigʻadi: node docs/readme/make.mjs [nom…]. Oʻzbekchasi docs/img da, ruschasi docs/img/ru da (nomi ru/agentlar), inglizchasi docs/img/en da.
// Kerak: Playwright (PLAYWRIGHT=node_modules yoʻli), Chromium (CHROME=yoʻli), img2webp va cwebp (brew install webp).
// Lagan, disk xaritasi, mato va qirov saytdagi plate.js, map.js, ribbon.js, frost.js, naqsh.js va words.js dan olinadi (SITE=papka boʻlsa, gh-pages ning shu nusxasidan). screens/ dagilar
// ilovaning oʻzidan namuna maʼlumot bilan olingan: --bar CHINNI_BAR=home CHINNI_BAR_DEMO=busy va sandboxʼda CHINNI_WALK=home:clean. Yangi boʻlim: art.html dagi TILES ga yozuv, bu yerda ROWS ga nomi, README ga <picture>.
import { createRequire } from 'module';
import { execFile } from 'child_process';
import { promisify } from 'util';
import fs from 'fs'; import os from 'os'; import path from 'path';

const here = import.meta.dirname, repo = path.join(here, '../..'), out = path.join(repo, 'docs/img');
const { chromium } = createRequire(path.join(process.env.PLAYWRIGHT ?? path.join(repo, 'node_modules'), '/'))('playwright');
const run = promisify(execFile);

const ROWS = { agentlar: ['agents'], dasturchi: ['developer', 'junk'], xarita: ['map'], tarix: ['history'], muzlatgich: ['freezer', 'assistant'], menyu: ['menu'], nusxalar: ['large', 'copies'], ilovalar: ['apps', 'search'], lagan: ['alive'] };
const jobs = {};
for (const lang of ['uz', 'ru', 'en']) {
const at = lang === 'uz' ? '' : `${lang}/`;
for (const phone of [false, true]) {
  const p = phone ? '-telefon' : '';
  for (const [name, args] of Object.entries(ROWS)) jobs[`${at}${name}${p}`] = { lang, kind: 'row', args, phone, q: 84 };
  for (const dark of [false, true]) {
    const d = dark ? '-tun' : '';
    jobs[`${at}muqova${d}${p}`] = { lang, kind: 'hero', dark, phone, film: true };
    jobs[`${at}muqova${d}${p}-tinch`] = { lang, kind: 'hero', dark, phone, pose: { dust: 0.62, sweep: 0.66, grown: 1 }, q: 84 };
  }
}
for (const dark of [false, true]) {
  const d = dark ? '-tun' : '';
  jobs[`${at}tugma-yuklash${d}`] = { lang, kind: 'button', args: ['download', 140], dark, q: 90 };
  jobs[`${at}tugma-sayt${d}`] = { lang, kind: 'button', args: ['site', 134], dark, q: 90 };
  jobs[`${at}oyna${d}`] = { lang, kind: 'window', args: [`/screens/${at}window-${dark ? 'dark' : 'light'}.webp`], dark, q: 84 };
}
}

// Chang turadi, supuriladi, yaltirab gullaydi, toza turadi, chang qaytib gullar yumiladi. [holat, millisekund, sifat]: supurilish chetida past sifat zinapoya boʻlib koʻrinadi
const smooth = t => t * t * (3 - 2 * t), DUST = 0.62;
const film = [[{ dust: DUST }, 1500, 80]];
for (let i = 1; i < 56; i++) film.push([{ dust: DUST, sweep: smooth(i / 56) }, 40, 80]);
for (let i = 0; i < 40; i++) film.push([{ dust: 0, gleam: Math.min(1, i / 26), grown: smooth(i / 40) }, 46, 60]);
film.push([{ dust: 0, grown: 1 }, 5200, 80]);
for (let i = 1; i < 18; i++) film.push([{ dust: DUST * smooth(i / 18), grown: 1 - smooth(i / 18) }, 80, 50]);

const only = process.argv.slice(2), todo = Object.entries(jobs).filter(([n]) => !only.length || only.includes(n));
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'chinni-readme-'));
const browser = await chromium.launch({ executablePath: process.env.CHROME, headless: false, args: ['--headless=new', '--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] });
const page = await browser.newPage({ viewport: { width: 1000, height: 1000 }, deviceScaleFactor: 2 });
page.on('pageerror', e => { console.error(e.message); process.exitCode = 1; });
await page.route('http://readme.local/**', route => {
  const p = new URL(route.request().url()).pathname;
  const file = p.startsWith('/fonts/') ? path.join(repo, 'Resources', 'Fonts', path.basename(p)) : p.startsWith('/screens/') ? path.join(here, p) : path.join(here, 'art.html');
  route.fulfill({ path: file });
});
if (process.env.SITE) await page.route('https://albatrospromotions.github.io/chinni/**', route => route.fulfill({ path: path.join(process.env.SITE, path.basename(new URL(route.request().url()).pathname)), headers: { 'access-control-allow-origin': '*' } }));
let lang;

for (const [name, job] of todo) {
  if (job.lang !== lang) { lang = job.lang; await page.goto(`http://readme.local/?lang=${lang}`); await page.waitForFunction(() => window.ready); fs.mkdirSync(path.dirname(path.join(out, `${name}.webp`)), { recursive: true }); }
  await page.evaluate(j => window.show(j), { ...job, args: job.args ?? [] });
  const box = await page.locator('#art').boundingBox(), clip = { x: box.x, y: box.y, width: Math.round(box.width), height: Math.round(box.height) };
  const shot = file => page.screenshot({ path: file, clip, omitBackground: true });
  const target = path.join(out, `${name}.webp`);
  if (job.film) {
    const args = ['-loop', '0', '-min_size', '-lossy', '-m', '4'];
    for (const [i, [pose, ms, q]] of film.entries()) {
      const f = path.join(tmp, `${path.basename(name)}-${i}.png`);
      await page.evaluate(p => window.pose(p), pose); await shot(f);
      args.push('-q', String(q), '-d', String(ms), f);
    }
    await run('img2webp', [...args, '-o', target], { maxBuffer: 1e8 });
  } else {
    if (job.pose) await page.evaluate(p => window.pose(p), job.pose);
    const f = path.join(tmp, `${path.basename(name)}.png`);
    await shot(f); await run('cwebp', ['-quiet', '-q', String(job.q), '-m', '6', '-alpha_q', '100', f, '-o', target]);
  }
  console.log(name, `${clip.width}×${clip.height}`, Math.round(fs.statSync(target).size / 1024) + ' KB');
}
await browser.close();
fs.rmSync(tmp, { recursive: true });
