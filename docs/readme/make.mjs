// README rasmlarini yigʻadi: node docs/readme/make.mjs [nom…]
// Kerak: Playwright (PLAYWRIGHT=node_modules yoʻli), Chromium (CHROME=yoʻli), img2webp va cwebp (brew install webp).
// Lagan va disk xaritasi saytdagi plate.js va map.js dan olinadi (SITE=papka boʻlsa, gh-pages ning shu nusxasidan). screens/ dagilar
// ilovaning oʻzidan namuna maʼlumot bilan olingan: --bar CHINNI_BAR=home CHINNI_BAR_DEMO=busy va sandboxʼda CHINNI_WALK=home:clean. Yangi boʻlim: art.html dagi TILES ga yozuv, bu yerda ROWS ga nomi, README ga <picture>.
import { createRequire } from 'module';
import { execFile } from 'child_process';
import { promisify } from 'util';
import fs from 'fs'; import os from 'os'; import path from 'path';

const here = import.meta.dirname, repo = path.join(here, '../..'), out = path.join(repo, 'docs/img');
const { chromium } = createRequire(path.join(process.env.PLAYWRIGHT ?? path.join(repo, 'node_modules'), '/'))('playwright');
const run = promisify(execFile);

const ROWS = { worktree: ['worktrees'], dasturchi: ['developer', 'junk'], xarita: ['map'], nusxalar: ['large', 'copies'], menyu: ['menu'], ilovalar: ['apps', 'search'] };
const jobs = {};
for (const phone of [false, true]) {
  const p = phone ? '-telefon' : '';
  for (const [name, args] of Object.entries(ROWS)) jobs[`${name}${p}`] = { kind: 'row', args, phone, q: 84 };
  for (const dark of [false, true]) {
    const d = dark ? '-tun' : '';
    jobs[`muqova${d}${p}`] = { kind: 'hero', dark, phone, film: true, q: 62 };
    jobs[`muqova${d}${p}-tinch`] = { kind: 'hero', dark, phone, pose: { dust: 0.62, sweep: 0.66 }, q: 84 };
  }
}
for (const dark of [false, true]) {
  const d = dark ? '-tun' : '';
  jobs[`tugma-yuklash${d}`] = { kind: 'button', args: ['Yuklab oliş', 140], dark, q: 90 };
  jobs[`tugma-sayt${d}`] = { kind: 'button', args: ['Saytni oçiş', 134, true], dark, q: 90 };
  jobs[`oyna${d}`] = { kind: 'window', args: [`/screens/window-${dark ? 'dark' : 'light'}.webp`], dark, q: 84 };
}

// Chang turadi, supuriladi, yaltiraydi, toza turadi, chang qaytadi. [holat, millisekund]
const smooth = t => t * t * (3 - 2 * t), DUST = 0.62;
const film = [[{ dust: DUST }, 1500]];
for (let i = 1; i < 56; i++) film.push([{ dust: DUST, sweep: smooth(i / 56) }, 40]);
for (let i = 0; i < 30; i++) film.push([{ dust: 0, gleam: i / 30 }, 40]);
film.push([{ dust: 0 }, 5200]);
for (let i = 1; i < 15; i++) film.push([{ dust: DUST * smooth(i / 15) }, 80]);

const only = process.argv.slice(2), todo = Object.entries(jobs).filter(([n]) => !only.length || only.includes(n));
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'chinni-readme-'));
const browser = await chromium.launch({ executablePath: process.env.CHROME, headless: false, args: ['--headless=new', '--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist'] });
const page = await browser.newPage({ viewport: { width: 1000, height: 1000 }, deviceScaleFactor: 2 });
page.on('pageerror', e => { console.error(e.message); process.exitCode = 1; });
await page.route('http://readme.local/**', route => {
  const p = new URL(route.request().url()).pathname;
  const file = p.startsWith('/fonts/') ? path.join(repo, 'Resources', 'Fonts', path.basename(p)) : p.startsWith('/screens/') ? path.join(here, 'screens', path.basename(p)) : path.join(here, 'art.html');
  route.fulfill({ path: file });
});
if (process.env.SITE) await page.route('https://albatrospromotions.github.io/chinni/**', route => route.fulfill({ path: path.join(process.env.SITE, path.basename(new URL(route.request().url()).pathname)), headers: { 'access-control-allow-origin': '*' } }));
await page.goto('http://readme.local/');
await page.waitForFunction(() => window.ready);

for (const [name, job] of todo) {
  await page.evaluate(j => window.show(j), { ...job, args: job.args ?? [] });
  const box = await page.locator('#art').boundingBox(), clip = { x: box.x, y: box.y, width: Math.round(box.width), height: Math.round(box.height) };
  const shot = file => page.screenshot({ path: file, clip, omitBackground: true });
  const target = path.join(out, `${name}.webp`);
  if (job.film) {
    const args = ['-loop', '0', '-min_size', '-lossy', '-q', String(job.q), '-m', '4'];
    for (const [i, [pose, ms]] of film.entries()) {
      const f = path.join(tmp, `${name}-${i}.png`);
      await page.evaluate(p => window.pose(p), pose); await shot(f);
      args.push('-d', String(ms), f);
    }
    await run('img2webp', [...args, '-o', target], { maxBuffer: 1e8 });
  } else {
    if (job.pose) await page.evaluate(p => window.pose(p), job.pose);
    const f = path.join(tmp, `${name}.png`);
    await shot(f); await run('cwebp', ['-quiet', '-q', String(job.q), '-m', '6', '-alpha_q', '100', f, '-o', target]);
  }
  console.log(name, `${clip.width}×${clip.height}`, Math.round(fs.statSync(target).size / 1024) + ' KB');
}
await browser.close();
fs.rmSync(tmp, { recursive: true });
