// Oʻrnatish oynasining surati: node docs/dmg/make.mjs → Resources/dmg.tiff (oddiy va Retina oʻlchami bitta faylda).
// node docs/dmg/make.mjs korinish.png: belgilari bilan, Finder ochmasdan koʻrish uchun.
// Kerak: Playwright (PLAYWRIGHT=node_modules yoʻli), Chromium (CHROME=yoʻli). Kub chizgichi saytniki: SITE=papka boʻlsa gh-pages ning shu nusxasidan, aks holda saytdan.
import { createRequire } from 'module';
import { execFileSync } from 'child_process';
import fs from 'fs'; import os from 'os'; import path from 'path';

const here = import.meta.dirname, repo = path.join(here, '../..'), look = process.argv[2];
const { chromium } = createRequire(path.join(process.env.PLAYWRIGHT ?? path.join(repo, 'node_modules'), '/'))('playwright');
const run = (...a) => execFileSync(a[0], a.slice(1), { stdio: ['ignore', 'ignore', 'inherit'] });
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'cubeam-dmg-'));
const folder = '/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/ApplicationsFolderIcon.icns';
const browser = await chromium.launch({ executablePath: process.env.CHROME, headless: false, args: ['--headless=new', '--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist', '--force-color-profile=srgb'] });
try {
  for (const scale of look ? [2] : [1, 2]) {
    const page = await browser.newPage({ viewport: { width: 680, height: 388 }, deviceScaleFactor: scale });
    page.on('pageerror', e => { throw e; });
    await page.route('http://dmg.local/**', async route => {
      const name = new URL(route.request().url()).pathname, file = path.join(tmp, name);
      if (name === '/site/cube.js') return route.fulfill({ contentType: 'text/javascript', body: process.env.SITE ? fs.readFileSync(path.join(process.env.SITE, 'cube.js')) : await (await fetch('https://albatrospromotions.github.io/chinni/cube.js')).text() });
      if (name.endsWith('.png')) run('sips', '-s', 'format', 'png', '-Z', '256', name === '/app.png' ? path.join(repo, 'Resources/icon.png') : folder, '--out', file);
      return route.fulfill({ path: name.endsWith('.png') ? file : path.join(here, 'art.html') });
    });
    await page.goto(`http://dmg.local/${look ? '?finder=1' : ''}`); await page.waitForFunction(() => window.ready);
    const shot = path.join(tmp, `${scale}.png`);
    await page.screenshot({ path: look ? path.resolve(look) : shot });
    if (look) continue;
    // Avval rang profili: u oʻlchamni 72 ga qaytarib yuboradi, 144 boʻlmasa Finder Retina rasmini ikki baravar katta koʻrsatadi.
    run('sips', '--embedProfile', '/System/Library/ColorSync/Profiles/sRGB Profile.icc', shot); run('sips', '-s', 'dpiWidth', `${72 * scale}`, '-s', 'dpiHeight', `${72 * scale}`, shot);
  }
  if (!look) { run('tiffutil', '-cathidpicheck', path.join(tmp, '1.png'), path.join(tmp, '2.png'), '-out', path.join(tmp, 'two.tiff')); run('tiffutil', '-lzw', path.join(tmp, 'two.tiff'), '-out', path.join(repo, 'Resources/dmg.tiff')); }
} finally { await browser.close(); fs.rmSync(tmp, { recursive: true }); }
