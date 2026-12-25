import { openStage } from './plate.js';
import { DiskPlate, sample, gigabytes, share as part, canOpen } from './map.js';

const root = document.documentElement, $ = (s, at = document) => at.querySelector(s), $$ = (s, at = document) => [...at.querySelectorAll(s)];
const media = q => matchMedia(q);
const still = media('(prefers-reduced-motion: reduce)'), night = media('(prefers-color-scheme: dark)'), touch = media('(pointer: coarse)').matches;
const stage = openStage();
if (stage) root.classList.add('live');

// MARK: Kun va tun

function theme() {
  const dark = root.dataset.theme ? root.dataset.theme === 'dark' : night.matches;
  root.classList.toggle('dark-room', dark);
  if (stage) { stage.dark = dark; stage.still = still.matches; stage.redraw(); }
}
night.addEventListener('change', theme); still.addEventListener('change', theme);
new MutationObserver(theme).observe(root, { attributeFilter: ['data-theme'] });
theme();

// MARK: Yuklab olish. Telefonda ilova ochilmaydi, shuning uchun havolani Macʼga yuborish taklif qilinadi.

const isMac = /Mac/.test(navigator.platform) && !navigator.maxTouchPoints;
const notes = text => $$('[data-note]').forEach(n => { n.textContent = text; });
if (!isMac && touch) {
  $$('[data-download]').forEach(a => { a.hidden = true; });
  $$('[data-share]').forEach(b => { b.hidden = false; b.addEventListener('click', share); });
  notes('Çinni Macʼda işlaydi. Havolani özingizga yuborib, Macʼda oçing.');
} else if (!isMac) notes('Faqat Mac uçun: macOS 15 va undan yangi');

async function share() {
  const url = location.origin + location.pathname;
  try { await navigator.share({ title: 'Çinni', url }); return; } catch (e) { if (e.name === 'AbortError') return; }
  try { await navigator.clipboard.writeText(url); notes('Havola nusxalandi. Uni Macʼda oçing.'); } catch { notes(`Macʼda şu manzilni oçing: ${url}`); }
}

// MARK: Laganlar

const plates = new Map();
if (stage) for (const c of $$('[data-plate]')) plates.set(c, stage.add(c, { style: c.dataset.plate, dark: 'dark' in c.dataset ? true : null, wipe: !!c.closest('.dish') }));
const plateIn = at => plates.get($('canvas', at));

$$('[data-download]').forEach(a => a.addEventListener('click', () => {
  plateIn($('#dish'))?.sweepClean(0, 1.6);
  if (isMac) notes('Yuklanmoqda. Zipni oçib, Çinniʼni Applications papkasiga olib öting.');
}));

// Koʻzga koʻringan lagan pointer yoki siljishga qarab ozgina ogʻadi, siri yaltiraydi.
if (stage) {
  if (touch) {
    let asked = false;
    addEventListener('scroll', () => {
      if (asked) return;
      asked = true;
      requestAnimationFrame(() => {
        asked = false;
        for (const p of stage.plates) if (p.visible) { const b = p.canvas.getBoundingClientRect(); p.lean(0.03, ((b.top + b.height / 2) / innerHeight - 0.5) * 0.2); }
      });
    }, { passive: true });
  } else {
    addEventListener('pointermove', e => { for (const p of stage.plates) if (p.visible) p.lean((e.clientX / innerWidth - 0.5) * 0.16, (0.5 - e.clientY / innerHeight) * 0.16); }, { passive: true });
  }
}

// MARK: Bosh lagan artiladi

const hero = plateIn($('#dish')), hint = $('[data-hint]');
if (hero) {
  const box = $('#dish .plate');
  let from = null, touched = false, done = false;
  hint.textContent = touch ? 'Barmoğingiz bilan artib köring' : 'Siçqonça bilan artib köring';
  const at = (x, y) => { const b = box.getBoundingClientRect(); return [(x - b.left) / b.width * 2 - 1, 1 - (y - b.top) / b.height * 2]; };
  const rub = (x, y, width) => {
    const to = at(x, y);
    if (from && Math.hypot(to[0] - from[0], to[1] - from[1]) < 0.015) return;
    touched = true;
    if (from && !done && hero.wipe(from, to, width) > 0.66) { done = true; hero.sweepClean(0, 1.3); }
    from = to;
  };
  hero.onclean = () => { done = true; hint.textContent = 'Çinnidek toza'; };
  box.addEventListener('pointermove', e => { if (e.pointerType !== 'touch') rub(e.clientX, e.clientY, 0.21); });
  box.addEventListener('pointerleave', () => { from = null; });
  // Yuqoriga-pastga siljitish sahifaniki boʻlib qoladi, yonga surish artadi.
  box.addEventListener('touchstart', e => { from = at(e.touches[0].clientX, e.touches[0].clientY); }, { passive: true });
  box.addEventListener('touchmove', e => rub(e.touches[0].clientX, e.touches[0].clientY, 0.30), { passive: true });
  box.addEventListener('touchend', () => { from = null; });

  // Birinchi iz oʻzi tushadi: tagida naqsh borligi koʻrinadi.
  const path = t => [-0.80 + 1.36 * t, 0.30 + 0.34 * Math.sin(t * 3.0) - 0.42 * t];
  if (still.matches) { for (let i = 0; i < 40; i++) hero.wipe(path(i / 40), path((i + 1) / 40), 0.25); }
  else setTimeout(() => {
    let start = 0, last = path(0);
    const go = now => {
      if (touched) return;
      start ||= now;
      const t = Math.min(1, (now - start) / 1150), k = t < 0.5 ? 2 * t * t : 1 - (2 - 2 * t) ** 2 / 2, p = path(k);
      if (Math.hypot(p[0] - last[0], p[1] - last[1]) > 0.01) { hero.wipe(last, p, 0.25); last = p; }
      if (t < 1) requestAnimationFrame(go);
    };
    requestAnimationFrame(go);
  }, 900);
}

// MARK: Boʻlimlar. Keng ekranda bitta lagan agʻdarilib turadi, telefonda har birining oʻzi bor.

const pin = plateIn($('.pin')), disk = new DiskPlate(sample()), steps = $$('article[data-step]');
let current = 'worktrees', cleaned = false;
if (stage) {
  const small = plateIn($('[data-step=map]'));
  pin.scene = small.scene = disk;
  const watch = new IntersectionObserver(seen => {
    for (const e of seen) if (e.isIntersecting) { const p = plates.get(e.target); p.sweepClean(0.15); if (p === small) disk.unfold(stage.still); watch.unobserve(e.target); }
  }, { threshold: 0.6 });
  const middle = new IntersectionObserver(seen => {
    for (const e of seen) if (e.isIntersecting) {
      const step = current = e.target.dataset.step;
      pin.autoSweep = step === 'worktrees' && !cleaned ? null : { delay: 0.3 };
      pin.turnTo(step);
      $('.pin').classList.toggle('touch', step === 'map');
    }
  }, { rootMargin: '-50% 0px -50% 0px' });
  steps.forEach(s => { middle.observe(s); watch.observe($('canvas', s)); });
  watch.observe($('.last canvas'));
}

// Namuna roʻyxat: belgilanadi, tozalanadi, joyiga qaytadi.
{
  const demo = $('#demo'), rows = $$('.row:enabled', demo), sum = $('[data-sum]', demo), count = $('[data-count]', demo), clean = $('[data-clean]', demo);
  const gb = mb => `${(mb / 1000).toFixed(1).replace('.', ',')} GB`;
  const picked = () => rows.filter(r => r.getAttribute('aria-pressed') === 'true');
  const total = () => gb(picked().reduce((n, r) => n + +r.dataset.mb, 0));
  const show = () => {
    const n = picked().length;
    sum.textContent = n ? `${total()} tanlandi` : 'Heç narsa tanlanmagan';
    count.textContent = n ? `${n} ta, avval Savatga köçadi` : 'Belgilab köring';
    clean.disabled = !n;
  };
  rows.forEach(r => r.addEventListener('click', () => {
    if (cleaned) return;
    r.setAttribute('aria-pressed', r.getAttribute('aria-pressed') !== 'true');
    show();
  }));
  clean.addEventListener('click', () => {
    cleaned = !cleaned;
    if (cleaned) {
      sum.textContent = `${total()} Savatga köçirildi`; count.textContent = 'Joy Savatdan öçirilgaç böşaydi';
      picked().forEach(r => r.classList.add('gone'));
      clean.textContent = 'Qaytariş';
      if (current === 'worktrees') pin?.sweepClean();
    } else {
      rows.forEach(r => r.classList.remove('gone'));
      clean.textContent = 'Tozalaş';
      show();
      if (current === 'worktrees') pin?.soil();
    }
  });
}

// MARK: Disk xaritasi: roʻyxat va lagan bir narsani koʻrsatadi, ikkalasidan ham ichiga kirsa boʻladi

{
  const box = $('#folders'), rows = $('[data-rows]', box), crumbs = $('[data-crumbs]', box), LONGEST = 7;
  const make = (tag, props, ...children) => { const e = Object.assign(document.createElement(tag), props); e.append(...children); return e; };
  const size = n => { const [v, unit] = gigabytes(n); return `${String(v).replace('.', ',')} ${unit}`; };
  const repaint = () => { if (stage) { for (const p of stage.plates) if (p.scene === disk) p.dirty = true; stage.wake(); } };
  const light = id => { if (disk.light(id)) { for (const r of rows.children) r.classList.toggle('lit', +r.dataset.id === id); repaint(); } };
  const row = (node, whole) => {
    const opens = canOpen(node), r = make(opens ? 'button' : 'div', { className: `folder${opens ? ' opens' : ''}` },
      make('i', {}), make('span', { textContent: node.name }), make('small', { textContent: part(node.size, whole) }), make('em', { textContent: size(node.size) }));
    r.dataset.id = node.id;
    r.firstChild.style.setProperty('--tile', disk.color(node).map(v => Math.round(v * 255)).join(' '));
    if (opens) { r.type = 'button'; r.addEventListener('click', () => { disk.open(node, still.matches); rows.firstChild.focus({ preventScroll: true }); }); }
    r.addEventListener('pointerenter', e => { if (e.pointerType !== 'touch') light(node.id); });
    r.addEventListener('pointerleave', () => light(null));
    return r;
  };
  const show = () => {
    const { focus, path } = disk, all = focus.children, shown = all.length > LONGEST ? all.slice(0, LONGEST - 1) : all, rest = all.slice(shown.length);
    rows.replaceChildren(...shown.map(n => row(n, focus.size)));
    if (rest.length) rows.append(row({ id: -1, name: `Yana ${rest.length} ta`, children: [], size: rest.reduce((n, c) => n + c.size, 0) }, focus.size));
    [...rows.children].forEach((r, i) => { r.style.animationDelay = `${i * 0.025}s`; });
    crumbs.replaceChildren(...path.map((n, i) => {
      const b = make('button', { type: 'button', textContent: n.name, disabled: i === path.length - 1 });
      b.addEventListener('click', () => { disk.back(i + 1, still.matches); rows.firstChild.focus({ preventScroll: true }); });
      return b;
    }));
    repaint();
  };
  disk.onchange = show;
  show();
  for (const plate of stage ? [$('.pin .plate'), $('[data-step=map] > .plate')] : []) {
    const find = e => { const b = plate.getBoundingClientRect(); return disk.at((e.clientX - b.left) / b.width * 2 - 1, (e.clientY - b.top) / b.height * 2 - 1); };
    const isBack = hit => hit === 'heart' && disk.path.length > 1;
    plate.addEventListener('pointermove', e => {
      if (e.pointerType === 'touch') return;
      const hit = find(e);
      light(hit?.id ?? null);
      plate.classList.toggle('opens', isBack(hit) || !!hit?.node && !hit.isTail && canOpen(hit.node));
    });
    plate.addEventListener('pointerleave', () => light(null));
    plate.addEventListener('click', e => { const hit = find(e); if (isBack(hit)) disk.back(undefined, still.matches); else if (hit?.node && !hit.isTail) disk.open(hit.node, still.matches); });
  }
}

// MARK: Bir xil fayllar: qaysi nusxa qolishini tanlash

{
  const copies = $$('#same button');
  copies.forEach(b => b.addEventListener('click', () => copies.forEach(c => {
    c.setAttribute('aria-pressed', c === b);
    $('small', c).textContent = c === b ? 'joyida qoladi' : 'şunisi qolsin';
  })));
}

// MARK: Menyu qatoridagi panel: katak oʻz sahifasiga yoyiladi, ilovadagidek

{
  const box = $('#popover'), tip = $('[data-tip]'), W = 376, H = 676;
  // Bosiladigan joylar: nomi, qaysi sahifa, chap, tepa, eni, boʻyi.
  const SPOTS = [['Loyihalarni köriş', 'work', 22, 142, 111, 26], ['Disk', 'disk', 0, 200, 188, 97], ['Xotira', 'memory', 188, 200, 188, 97], ['Protsessor', 'processor', 0, 297, 188, 97], ['Batareya', 'battery', 188, 297, 188, 97],
    ['Tarmoq', 'network', 0, 394, 188, 97], ['Loyihalar', 'work', 188, 394, 188, 97], ['Uxlatmayotganlar', 'awake', 0, 498, 376, 31], ['Oçiq portlar', 'work', 0, 529, 376, 31], ['Ulangan qurilmalar', 'gadgets', 0, 560, 376, 31]];
  const TOLD = {
    disk: 'Disk: 78 GB böş. Kuniga örtaça 4,1 GB qöşilyapti, şunday ketsa 2 haftada töladi.', memory: 'Xotira: 13,6 GB band. Pastda eng köp olgan ilovalar.', processor: 'Protsessor: 92% band, çip harorati 78 daraja. Pastda eng köp işlatayotgan ilovalar.',
    battery: 'Batareya: 73%, yana 5 soat 12 daqiqa. Siğimi yangisiga nisbatan 91%.', network: 'Tarmoq: tezlik, Wi-Fi himoyasi va internet tezligini ölçaş tugmasi.', work: 'Loyihalar: har biri qança xotira olgani va oçiq portlar. 5173-port 3 kundan beri bekor, uni töxtatiş tugmasi bor.',
    awake: 'Uxlatmayotganlar: Macʼni 1 yoki 4 soat uxlatmay turiş mumkin.', gadgets: 'Ulangan qurilmalar: AirPods, siçqonça va taşqi disk.',
  };
  const src = page => `img/panel/${page}-${root.classList.contains('dark-room') ? 'dark' : 'light'}.webp`;
  const at = (e, [x, y, w, h]) => Object.assign(e.style, { left: `${x / W * 100}%`, top: `${y / H * 100}%`, width: `${w / W * 100}%`, height: `${h / H * 100}%` });
  const button = (name, rect, act) => { const b = Object.assign(document.createElement('button'), { type: 'button', onclick: act }); b.setAttribute('aria-label', name); at(b, rect); return b; };
  const home = $('img', box);
  let sheet = null;
  const spots = SPOTS.map(([name, page, ...rect]) => {
    const inset = rect[2] < 150 ? rect : rect[3] > 60 ? [rect[0] + 5, rect[1] + 5, rect[2] - 10, rect[3] - 10] : [rect[0] + 10, rect[1], rect[2] - 20, rect[3]];
    const b = button(name, inset, () => open(page, rect, b));
    if (rect[2] < 150) b.style.borderRadius = '13px';
    return b;
  });
  box.append(...spots);
  const cut = ([x, y, w, h], round) => { const k = box.clientWidth / W; return `inset(${y * k}px ${(W - x - w) * k}px ${(H - y - h) * k}px ${x * k}px round ${round}px)`; };
  const unfold = (rect, back) => sheet.animate([{ clipPath: cut(rect, 10), opacity: 0 }, { opacity: 1, offset: .35 }, { clipPath: cut([0, 0, W, H], 20), opacity: 1 }],
    { duration: still.matches ? 0 : 420, easing: 'cubic-bezier(.3, .9, .3, 1)', fill: 'both', direction: back ? 'reverse' : 'normal' });
  function open(page, rect, from) {
    if (sheet) return;
    tip.style.opacity = 0;
    sheet = Object.assign(document.createElement('div'), { className: 'sheet' });
    const img = Object.assign(new Image(W, H), { src: src(page), alt: TOLD[page] });
    img.dataset.page = page;
    const close = button('Orqaga', [6, 8, 40, 40], async () => { close.disabled = true; await unfold(rect, true).finished; sheet.remove(); sheet = null; spots.forEach(s => { s.inert = false; }); from.focus({ preventScroll: true }); });
    sheet.append(img, close);
    sheet.addEventListener('keydown', e => { if (e.key === 'Escape') close.click(); });
    box.append(sheet);
    spots.forEach(s => { s.inert = true; });
    img.decode().catch(() => {}).then(() => { unfold(rect); close.focus({ preventScroll: true }); });
  }
  const dress = () => { home.src = src('home'); const i = sheet && $('img', sheet); if (i) i.src = src(i.dataset.page); };
  new MutationObserver(dress).observe(root, { attributeFilter: ['class'] });
  dress();
  // Sahifalar panel koʻringanda yuklab qoʻyiladi, bosganda kutdirmaydi.
  const near = new IntersectionObserver(seen => { if (seen.some(e => e.isIntersecting)) { near.disconnect(); for (const page of new Set(SPOTS.map(s => s[1]))) new Image().src = src(page); } }, { rootMargin: '300px' });
  near.observe(box);
}

// MARK: Qidiruv: gap yoziladi, keyin boʻlaklarga ajraladi

{
  const ask = $('#ask'), line = $('[data-line]', ask), chips = $('[data-chips]', ask), tries = $$('.try button', ask);
  let timer = 0;
  const say = b => {
    clearInterval(timer);
    tries.forEach(t => t.setAttribute('aria-pressed', t === b));
    const text = [...b.textContent], parts = () => chips.replaceChildren(...b.dataset.parts.split('|').map(p => Object.assign(document.createElement('li'), { textContent: p })));
    if (still.matches) { line.textContent = b.textContent; parts(); return; }
    let n = 0;
    line.textContent = ''; chips.replaceChildren(); ask.classList.add('typing');
    timer = setInterval(() => {
      line.textContent = text.slice(0, ++n).join('');
      if (n >= text.length) { clearInterval(timer); ask.classList.remove('typing'); parts(); }
    }, 42);
  };
  // Tanlangan gap tepada yozilgani uchun roʻyxatdan tushadi, fokus qoʻshnisiga oʻtadi.
  tries.forEach(b => b.addEventListener('click', () => { say(b); tries.find(t => t !== b).focus({ preventScroll: true }); }));
  if (!still.matches) {
    const once = new IntersectionObserver(seen => { if (seen.some(e => e.isIntersecting)) { once.disconnect(); say(tries[0]); } }, { threshold: 0.7 });
    once.observe(ask);
  }
}
