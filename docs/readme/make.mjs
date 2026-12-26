// README rasmlarini uch tilda yigʻadi: node docs/readme/make.mjs [nom…]. Oʻzbekchasi docs/img da, ruschasi docs/img/ru da (nomi ru/agentlar), inglizchasi docs/img/en da.
// Kerak: Playwright (PLAYWRIGHT=node_modules yoʻli), Chromium (CHROME=yoʻli), img2webp va cwebp (brew install webp).
// Kub, disk tarixi, panel rasmlari va gaplar saytning body.js, cube.js, month.js, words.txt va img/ idan olinadi (SITE=papka boʻlsa, gh-pages ning shu nusxasidan). screens/window-* ilovaning
// oʻzidan namuna maʼlumot bilan olingan: sandboxʼda CHINNI_WALK=agents:results CHINNI_LIST=all CHINNI_TIMES=60. Yangi boʻlim: art.html dagi TILES ga yozuv, bu yerda ROWS ga nomi, README ga <picture>.
import { createRequire } from 'module';
import { execFile } from 'child_process';
import { promisify } from 'util';
import fs from 'fs'; import os from 'os'; import path from 'path';

const here = import.meta.dirname, repo = path.join(here, '../..'), out = path.join(repo, 'docs/img');
const { chromium } = createRequire(path.join(process.env.PLAYWRIGHT ?? path.join(repo, 'node_modules'), '/'))('playwright');
const run = promisify(execFile);

const ROWS = { fayllar: ['junk', 'large'], ilovalar: ['apps', 'map'], tarix: ['history'], qidiruv: ['search', 'assistant'], agentlar: ['agents'], muzlatgich: ['developer', 'freezer'], menyu: ['menu'] };
const jobs = {};
for (const lang of ['uz', 'ru', 'en']) {
const at = lang === 'uz' ? '' : `${lang}/`;
for (const phone of [false, true]) {
  const p = phone ? '-telefon' : '';
  for (const dark of [false, true]) {
    const d = dark ? '-tun' : '';
    for (const [name, args] of Object.entries(ROWS)) jobs[`${at}${name}${d}${p}`] = { lang, kind: 'row', args, dark, phone, q: 84 };
    jobs[`${at}oyna${d}${p}`] = { lang, kind: 'window', args: [`/screens/${at}window-${dark ? 'dark' : 'light'}.webp`], dark, phone, q: 84 };
    jobs[`${at}muqova${d}${p}`] = { lang, kind: 'hero', dark, phone, film: true };
    jobs[`${at}muqova${d}${p}-tinch`] = { lang, kind: 'hero', dark, phone, q: 84 };
  }
}
for (const dark of [false, true]) {
  const d = dark ? '-tun' : '';
  jobs[`${at}tugma-yuklash${d}`] = { lang, kind: 'button', args: ['download', 140], dark, q: 90 };
  jobs[`${at}tugma-sayt${d}`] = { lang, kind: 'button', args: ['site', 134], dark, q: 90 };
}
}

// Kub ortiqcha nuri bilan turadi, boʻlaklar bittalab yopiladi, disk tushadi, toza turadi, nuri qaytadi. [holat, millisekund, sifat]
const film = [[{ sum: 32.5 }, 1900, 82]];
const go = (step, frames, from, to) => { for (let i = 0; i < frames; i++) film.push([{ step: i ? undefined : step, seconds: 0.05, sum: from === undefined ? undefined : from + (to - from) * (i + 1) / frames }, 50, 66]); };
go('junk', 9, 32.5, 26.3); go('agents', 9, 26.3, 12.4); go('developer', 9, 12.4, 0); go('disk', 16);
film.push([{ seconds: 1.5, sum: 'done' }, 3400, 82]); go('back', 22, 0, 32.5);

const only = process.argv.slice(2), todo = Object.entries(jobs).filter(([n]) => !only.length || only.includes(n));
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'chinni-readme-'));
const browser = await chromium.launch({ executablePath: process.env.CHROME, headless: false, args: ['--headless=new', '--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] });
const page = await browser.newPage({ viewport: { width: 1000, height: 1000 }, deviceScaleFactor: 2 });
page.on('pageerror', e => { console.error(e.message); process.exitCode = 1; });
await page.route('http://readme.local/**', route => {
  const p = new URL(route.request().url()).pathname;
  const file = p.startsWith('/screens/') ? path.join(here, p) : path.join(here, 'art.html');
  route.fulfill({ path: file });
});
if (process.env.SITE) await page.route('https://albatrospromotions.github.io/chinni/**', route => route.fulfill({ path: path.join(process.env.SITE, new URL(route.request().url()).pathname.replace(/^\/chinni\//, '')), headers: { 'access-control-allow-origin': '*' } }));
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
