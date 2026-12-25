import { openStage } from './plate.js';
import { DiskPlate, sample, said, share as part, canOpen } from './map.js';
import { RISHTON, another, nameOf, ownStyle, ringsOf } from './naqsh.js';
import { cardFrost } from './frost.js';
import { Ribbon, OWNERS, AHEAD, DAYS, month, peak, rows as owners } from './ribbon.js';
import { lang, size, tr } from './words.js';

const root = document.documentElement, $ = (s, at = document) => at.querySelector(s), $$ = (s, at = document) => [...at.querySelectorAll(s)];
const media = q => matchMedia(q), make = (tag, props, ...children) => { const e = Object.assign(document.createElement(tag), props); e.append(...children); return e; };
const still = media('(prefers-reduced-motion: reduce)'), night = media('(prefers-color-scheme: dark)'), touch = media('(pointer: coarse)').matches;
const stage = openStage();
if (stage) root.classList.add('live');
/** Sahna kerak boʻlganda bir marta boshlanadi. */
const once = (at, threshold, act, rootMargin = '0px') => { const o = new IntersectionObserver(seen => { if (seen.some(e => e.isIntersecting)) { o.disconnect(); act(); } }, { threshold, rootMargin }); o.observe(at); };
const themed = [], picture = name => new URL(`img/${name}`, import.meta.url).href;

// MARK: Kun va tun

function theme() {
  const dark = root.dataset.theme ? root.dataset.theme === 'dark' : night.matches;
  root.classList.toggle('dark-room', dark);
  if (stage) { stage.dark = dark; stage.still = still.matches; stage.redraw(); }
  themed.forEach(f => f(dark));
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
  notes(tr('Çinni M çipli Macʼda işlaydi (M1 va undan keyingi). Havolani özingizga yuborib, Macʼda oçing.'));
} else if (!isMac) notes(tr('Faqat M çipli Mac uçun (M1 va undan keyingi), macOS 15 va undan yangi'));

async function share() {
  const url = location.origin + location.pathname;
  try { await navigator.share({ title: 'Çinni', url }); return; } catch (e) { if (e.name === 'AbortError') return; }
  try { await navigator.clipboard.writeText(url); notes(tr('Havola nusxalandi. Uni Macʼda oçing.')); } catch { notes(tr('Macʼda şu manzilni oçing: %@', url)); }
}

// MARK: Laganlar

const plates = new Map();
if (stage) for (const c of $$('[data-plate]')) plates.set(c, stage.add(c, { style: c.dataset.plate, dark: 'dark' in c.dataset ? true : null, wipe: !!c.closest('.dish') }));
const plateIn = at => plates.get($('canvas', at));
// Lagan chizilmaydigan brauzerda oʻrniga surati turadi.
if (!stage) for (const c of $$('.vitrine canvas, .last canvas')) c.before(Object.assign(new Image(1100, 1100), { src: picture('gul.webp'), alt: '' }));

$$('[data-download]').forEach(a => a.addEventListener('click', () => {
  plateIn($('#dish'))?.sweepClean(0, 1.6);
  if (isMac) notes(tr('Yuklanmoqda. Zipni oçib, Çinniʼni Applications papkasiga olib öting.'));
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
  hint.textContent = touch ? tr('Barmoğingiz bilan artib köring') : tr('Siçqonça bilan artib köring');
  const at = (x, y) => { const b = box.getBoundingClientRect(); return [(x - b.left) / b.width * 2 - 1, 1 - (y - b.top) / b.height * 2]; };
  const rub = (x, y, width) => {
    const to = at(x, y);
    if (from && Math.hypot(to[0] - from[0], to[1] - from[1]) < 0.015) return;
    touched = true;
    if (from && !done) {
      const part = hero.wipe(from, to, width);
      hero.grow(0.3 + 0.7 * Math.min(1, part));
      if (part > 0.66) { done = true; hero.sweepClean(0, 1.3); }
    }
    from = to;
  };
  hero.grow(0.3, true);
  hero.onclean = () => { done = true; hero.grow(1); hint.textContent = tr('Çinnidek toza. Disk şunday tursa, naqşi gullaydi'); };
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

const disk = new DiskPlate(sample()), steps = $$('article[data-step]'), pinOf = at => plateIn($('.pin', at.closest('.does')));
const pinMap = $('.pin'), pin = plateIn(pinMap), smallOf = step => plateIn($(`article[data-step=${step}]`));
let current = 'junk';
/** Namuna roʻyxatli boʻlimlar: «Tozalash» bosilguncha lagani chang turadi. */
const waiting = new Set($$('.demo').map(d => d.closest('article').dataset.step));
/** Boʻlimning koʻrinib turgan lagani: keng ekranda umumiysi, telefonda oʻziniki. */
const plateOf = step => { const small = smallOf(step), wide = pinOf($(`article[data-step=${step}]`)); return small?.canvas.offsetParent ? small : current === step ? wide : null; };
if (stage) {
  const small = smallOf('map');
  pin.scene = small.scene = disk;
  const watch = new IntersectionObserver(seen => {
    for (const e of seen) if (e.isIntersecting) { const p = plates.get(e.target); p.sweepClean(0.15); if (p === small) disk.unfold(stage.still); watch.unobserve(e.target); }
  }, { threshold: 0.6 });
  const middle = new IntersectionObserver(seen => {
    for (const e of seen) if (e.isIntersecting) {
      const step = current = e.target.dataset.step, wide = pinOf(e.target);
      wide.autoSweep = waiting.has(step) ? null : { delay: 0.3 };
      if (wide.next === step && wide.autoSweep) wide.sweepClean(0.3); else wide.turnTo(step);
      pinMap.classList.toggle('touch', step === 'map');
    }
  }, { rootMargin: '-50% 0px -50% 0px' });
  steps.forEach(s => { middle.observe(s); watch.observe($('canvas', s)); });
  watch.observe($('.history canvas'));
  const last = plateIn($('.last'));
  last.grow(still.matches ? 1 : 0.48, true); last.onclean = () => last.grow(1);
  watch.observe($('.last canvas'));
  // Qolgan ikki xil lagan boʻsh vaqtda tayyorlanadi: siljitganda sahifa toʻxtab qolmaydi.
  const idle = window.requestIdleCallback ?? (f => setTimeout(f, 300));
  setTimeout(() => idle(() => { stage.warm('junk'); idle(() => stage.warm('freezer')); }), 2600);
}

// Namuna roʻyxat: belgilanadi, tozalanadi, joyiga qaytadi.
for (const demo of $$('.demo')) {
  let cleaned = false;
  const step = demo.closest('article').dataset.step, rows = $$('.row:enabled', demo), sum = $('[data-sum]', demo), count = $('[data-count]', demo), clean = $('[data-clean]', demo);
  const gb = mb => size((mb / 1000).toFixed(1)), tabs = $$('[data-tab]', demo);
  tabs.forEach(t => t.addEventListener('click', () => {
    tabs.forEach(o => o.setAttribute('aria-pressed', o === t));
    $$('[data-of]', demo).forEach(b => { b.hidden = b.dataset.of !== t.dataset.tab; });
  }));
  const picked = () => rows.filter(r => r.getAttribute('aria-pressed') === 'true');
  const total = () => gb(picked().reduce((n, r) => n + +r.dataset.mb, 0));
  const show = () => {
    const n = picked().length;
    sum.textContent = n ? tr('%@ tanlandi', total()) : tr('Heç narsa tanlanmagan');
    count.textContent = n ? tr('%@ ta, avval Savatga köçadi', n) : tr('Belgilab köring');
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
      waiting.delete(step);
      sum.textContent = tr('%@ Savatga köçirildi', total()); count.textContent = tr('Joy Savatdan öçirilgaç böşaydi');
      picked().forEach(r => r.classList.add('gone'));
      clean.textContent = tr('Qaytariş');
      plateOf(step)?.sweepClean();
    } else {
      waiting.add(step);
      rows.forEach(r => r.classList.remove('gone'));
      clean.textContent = tr('Tozalaş');
      show();
      plateOf(step)?.soil();
    }
  });
}

// MARK: Disk xaritasi: roʻyxat va lagan bir narsani koʻrsatadi, ikkalasidan ham ichiga kirsa boʻladi

{
  const box = $('#folders'), rows = $('[data-rows]', box), crumbs = $('[data-crumbs]', box), LONGEST = 7;
  const repaint = () => { if (stage) { for (const p of stage.plates) if (p.scene === disk) p.dirty = true; stage.wake(); } };
  const light = id => { if (disk.light(id)) { for (const r of rows.children) r.classList.toggle('lit', +r.dataset.id === id); repaint(); } };
  const row = (node, whole) => {
    const opens = canOpen(node), r = make(opens ? 'button' : 'div', { className: `folder${opens ? ' opens' : ''}` },
      make('i', {}), make('span', { textContent: node.name }), make('small', { textContent: part(node.size, whole) }), make('em', { textContent: said(node.size) }));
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
    if (rest.length) rows.append(row({ id: -1, name: tr('Yana %@ ta', rest.length), children: [], size: rest.reduce((n, c) => n + c.size, 0) }, focus.size));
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
    $('small', c).textContent = c === b ? tr('joyida qoladi') : tr('şunisi qolsin');
  })));
}

// MARK: Menyu qatoridagi panel: katak oʻz sahifasiga yoyiladi, ilovadagidek

{
  const box = $('#popover'), tip = $('[data-tip]'), W = 376, H = 738;
  // Bosiladigan joylar: nomi, qaysi sahifa, chap, tepa, eni, boʻyi. Grafik kartaning ustida turadi, shuning uchun undan keyin.
  // Ruscha sarlavha uzunroq, kartalar pastroqdan boshlanadi.
  const top = lang === 'ru' ? 180 : 172, tall = (548 - top) / 3;
  const card = (name, page, column, row) => [name, page, column * 188, top + row * tall, 188, tall], line = (name, page, row) => [name, page, 0, 555 + row * 33, 376, 33];
  const SPOTS = [[tr('Oşa paytni köriş'), 'moment', 22, { uz: 97, ru: 140, en: 123 }[lang], { uz: 121, ru: 166, en: 138 }[lang], 27],
    card(tr('Disk'), 'disk', 0, 0), card(tr('Xotira'), 'memory', 1, 0), card(tr('Protsessor'), 'processor', 0, 1), card(tr('Batareya'), 'battery', 1, 1), card(tr('Tarmoq'), 'network', 0, 2), card(tr('Loyihalar'), 'work', 1, 2),
    line(tr('Mac uxlaşiga xalaqit'), 'awake', 0), line(tr('Oçiq portlar'), 'work', 1), line(tr('Ulangan qurilmalar'), 'gadgets', 2),
    [tr('Oşa paytni köriş'), 'moment', 136, top + tall + 46, 34, 42]];
  // Sahifadan qaytish: strelka, oʻsha paytdan esa "Hozirga qaytiş".
  const BACK = { moment: [tr('Hozirga qaytiş'), { uz: [14, 135, 97, 24], ru: [14, 135, 153, 24], en: [14, 151, 92, 24] }[lang]] };
  const TOLD = {
    moment: tr('22 soniya oldin Mac 3 soniya qotgan edi. Protsessorni band qilganlar: Xcode 68%, Safari 9%, ekran xizmati 6%.'),
    disk: tr('Disk: 78 GB böş. Kuniga örtaça 4,1 GB qöşilyapti, şunday ketsa 2 haftada töladi.'), memory: tr('Xotira: 8 GB band, yetarli. Pastda eng köp olgan ilovalar.'), processor: tr('Protsessor: 13% band. Grafikda Mac qotgan payt belgilangan, pastda hozir eng köp işlatayotgan ilovalar.'),
    battery: tr('Batareya: 73%, yana 5 soat 12 daqiqa. Siğimi yangisiga nisbatan 91%.'), network: tr('Tarmoq: tezlik, Wi-Fi himoyasi va internet tezligini ölçaş tugmasi.'), work: tr('Loyihalar: har biri qança xotira olgani va oçiq portlar. 5173-port 3 kundan beri bekor, uni töxtatiş tugmasi bor.'),
    awake: tr('Mac uxlaşiga xalaqit: Music oçiq ekan, Mac özi uxlamaydi. Macʼni 1 yoki 4 soat uxlatmay turiş ham mumkin.'), gadgets: tr('Ulangan qurilmalar: AirPods, siçqonça va taşqi disk.'),
  };
  const src = page => picture(`panel/${lang === 'uz' ? '' : `${lang}/`}${page}-${root.classList.contains('dark-room') ? 'dark' : 'light'}.webp`);
  const at = (e, [x, y, w, h]) => Object.assign(e.style, { left: `${x / W * 100}%`, top: `${y / H * 100}%`, width: `${w / W * 100}%`, height: `${h / H * 100}%` });
  const button = (name, rect, act) => { const b = Object.assign(document.createElement('button'), { type: 'button', onclick: act }); b.setAttribute('aria-label', name); at(b, rect); return b; };
  const home = $('img', box);
  let sheet = null;
  const spots = SPOTS.map(([name, page, ...rect]) => {
    const inset = rect[2] < 180 ? rect : rect[3] > 60 ? [rect[0] + 5, rect[1] + 5, rect[2] - 10, rect[3] - 10] : [rect[0] + 10, rect[1], rect[2] - 20, rect[3]];
    const b = button(name, inset, () => open(page, rect, b));
    if (rect[2] < 180) b.style.borderRadius = '14px';
    return b;
  });
  box.append(...spots);
  const cut = ([x, y, w, h], round) => { const k = box.clientWidth / W; return `inset(${y * k}px ${(W - x - w) * k}px ${(H - y - h) * k}px ${x * k}px round ${round}px)`; };
  const unfold = (rect, back, page) => sheet.animate(page === 'moment' ? [{ opacity: 0 }, { opacity: 1 }] : [{ clipPath: cut(rect, 10), opacity: 0 }, { opacity: 1, offset: .35 }, { clipPath: cut([0, 0, W, H], 20), opacity: 1 }],
    { duration: still.matches ? 0 : page === 'moment' ? 240 : 420, easing: 'cubic-bezier(.3, .9, .3, 1)', fill: 'both', direction: back ? 'reverse' : 'normal' });
  function open(page, rect, from) {
    if (sheet) return;
    tip.style.opacity = 0;
    sheet = Object.assign(document.createElement('div'), { className: 'sheet' });
    const img = Object.assign(new Image(W, H), { src: src(page), alt: TOLD[page] });
    img.dataset.page = page;
    const [name, place] = BACK[page] ?? [tr('Orqaga'), [6, 8, 40, 40]];
    const close = button(name, place, async () => { close.disabled = true; await unfold(rect, true, page).finished; sheet.remove(); sheet = null; spots.forEach(s => { s.inert = false; }); from.focus({ preventScroll: true }); });
    sheet.append(img, close);
    sheet.addEventListener('keydown', e => { if (e.key === 'Escape') close.click(); });
    box.append(sheet);
    spots.forEach(s => { s.inert = true; });
    img.decode().catch(() => {}).then(() => { unfold(rect, false, page); close.focus({ preventScroll: true }); });
  }
  const dress = () => { home.src = src('home'); const i = sheet && $('img', sheet); if (i) i.src = src(i.dataset.page); };
  new MutationObserver(dress).observe(root, { attributeFilter: ['class'] });
  dress();
  // Sahifalar panel koʻringanda yuklab qoʻyiladi, bosganda kutdirmaydi.
  once(box, 0, () => { for (const page of new Set(SPOTS.map(s => s[1]))) new Image().src = src(page); }, '300px');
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
  if (!still.matches) once(ask, 0.7, () => say(tries[0]));
}

// MARK: Disk tarixi: mato bir marta toʻqiladi, kun ustida toʻxtasa oʻsha kun, egasi ustida toʻxtasa oʻsha rang qoladi

{
  const box = $('#cloth'), tag = $('[data-tag]'), dates = $('[data-dates]'), list = $('[data-owners]'), story = $('[data-story]');
  const MONTHS = ['yanvar', 'fevral', 'mart', 'aprel', 'may', 'iyun', 'iyul', 'avgust', 'sentabr', 'oktabr', 'noyabr', 'dekabr'], WEEK = ['yakşanba', 'duşanba', 'seşanba', 'çorşanba', 'payşanba', 'juma', 'şanba'];
  const ON = [tr('Yakşanba kuni'), tr('Duşanba kuni'), tr('Seşanba kuni'), tr('Çorşanba kuni'), tr('Payşanba kuni'), tr('Juma kuni'), tr('Şanba kuni')];
  const intl = (d, ask) => new Intl.DateTimeFormat(lang === 'ru' ? 'ru' : 'en-GB', ask).format(d);
  const day = back => { const d = new Date(); d.setDate(d.getDate() - back); return d; }, short = back => { const d = day(back); return lang === 'uz' ? `${d.getDate()}-${MONTHS[d.getMonth()]}` : intl(d, { day: 'numeric', month: 'long' }); }, week = back => lang === 'uz' ? WEEK[day(back).getDay()] : intl(day(back), { weekday: 'long' });
  const gb = v => size(v.toFixed(1)), name = back => back ? `${week(back)}, ${short(back)}` : tr('bugun, %@', short(0));
  let cloth = null, picked = null, held = null;
  try { cloth = new Ribbon($('canvas', box)); } catch (e) { box.hidden = true; console.warn('Mato çizilmadi:', e.message); }

  const place = (e, x) => { const w = e.offsetWidth; e.style.transform = `translate(${Math.round(Math.min(Math.max(20, x - w / 2), box.clientWidth - 20 - w))}px, ${e === tag ? 6 : 0}px)`; };
  const say = d => { tag.replaceChildren(name(d.back), ...(d.added || !d.removed ? [make('b', { textContent: `+${gb(d.added)}` })] : []), ...(d.removed ? [` −${gb(d.removed)}`] : [])); };
  const fill = () => {
    const all = owners(picked === null ? month : [cloth.shown[picked]]).slice(0, 8);
    list.replaceChildren(...(all.length ? all.map(r => {
      const [title, where, color] = OWNERS[r.who], li = make('li', {}, make('i', {}), make('span', {}, make('b', { textContent: title }), make('small', { textContent: where || tr('Yangilanişlar va vaqtinçalik fayllar') })), make('em', { className: r.added ? '' : 'away', textContent: r.added ? `+${gb(r.added)}` : `−${gb(r.removed)}` }));
      li.firstChild.style.setProperty('--tile', color.map(v => Math.round(v * 255)).join(' '));
      li.addEventListener('pointerenter', e => { if (e.pointerType !== 'touch') cloth?.show(r.who); });
      li.addEventListener('pointerleave', () => cloth?.show(null));
      return li;
    }) : [make('li', { textContent: tr('Bu kuni sezilarli özgariş bölmagan') })]));
  };
  const first = tr('%@ Xcode 14,2 GB qöşdi. Kuniga örtaça 2,5 GB qöşilyapti, şunday ketsa, disk %@ kundan keyin töladi.', ON[day(peak.back).getDay()], AHEAD).replace(/(\d) /g, '$1\u00a0');
  const show = i => {
    if (i === picked) return;
    picked = i;
    cloth.choose(i);
    const d = i === null ? peak : cloth.shown[i], at = cloth.shown.indexOf(d);
    say(d); place(tag, cloth.x(at)); fill();
    box.setAttribute('aria-valuenow', DAYS - 1 - d.back); box.setAttribute('aria-valuetext', tag.textContent);
  };
  if (cloth) {
    themed.push(dark => { cloth.dark = dark; cloth.still = still.matches; cloth.wake(); });
    cloth.dark = root.classList.contains('dark-room'); cloth.still = still.matches;
    const lay = cloth.onmeasure = () => {
      const last = cloth.days - 1;
      const marks = cloth.shown.map((d, i) => [d.back, i]).filter(([back, i]) => day(back).getDay() === 1 && i > 0 && i < last - 2).map(([back, i]) => [make('span', { textContent: short(back) }), cloth.x(i)]);
      marks.push([make('span', { className: 'now', textContent: tr('bugun') }), cloth.x(last)], [make('span', { className: 'end', textContent: cloth.width < 520 ? tr('%@, töla', short(-AHEAD)) : tr('%@, disk töladi', short(-AHEAD)) }), cloth.beam]);
      dates.replaceChildren(...marks.map(m => m[0])); marks.forEach(m => place(...m));
      // Bir-biriga tegadigan sana yozilmaydi: «bugun» va «töladi» muhimroq.
      let edge = Infinity; for (const [e] of [...marks].reverse()) { const r = e.getBoundingClientRect(); if (r.right > edge - 10) e.remove(); else edge = r.left; }
      place(tag, cloth.x(picked ?? cloth.shown.indexOf(peak)));
    };
    say(peak); lay();
    document.fonts?.ready.then(lay);
    const at = e => { const b = box.getBoundingClientRect(); return [e.clientX - b.left, e.clientY - b.top]; };
    box.addEventListener('pointermove', e => {
      const [x, y] = at(e);
      if (e.pointerType !== 'touch') cloth.pointer(x, y);
      if (e.pointerType !== 'touch' || e.buttons) show(cloth.column(x) ?? held);
    });
    box.addEventListener('pointerleave', () => { cloth.pointer(null); show(held); });
    box.addEventListener('click', e => { const i = cloth.column(at(e)[0]); held = i === held ? null : i; show(held); });
    box.addEventListener('keydown', e => {
      const move = { ArrowLeft: -1, ArrowRight: 1 }[e.key];
      if (move) { e.preventDefault(); held = Math.min(cloth.days - 1, Math.max(0, (held ?? cloth.shown.indexOf(peak)) + move)); show(held); } else if (e.key === 'Escape') { held = null; show(null); }
    });
    box.addEventListener('blur', () => { if (!touch) { held = null; show(null); } });
    once(box, 0.35, () => cloth.weave());
  }
  story.textContent = first;
  fill();
}

// MARK: Muzlatgich: loyiha siqiladi, solishtiriladi, muzlaydi. Bir bosishda erib qaytadi

{
  const W = 262, wait = ms => new Promise(r => setTimeout(r, still.matches ? 0 : ms));
  const ices = $$('#ice .block').map((block, n) => {
    const canvas = $('canvas', block), c = canvas.getContext('2d'), text = $('p', block), foot = $('div', block), small = $('small', foot), button = $('button', foot);
    const told = n ? { whole: [tr('1,2 GB, 7 oydan beri tegilmagan'), tr('muzda ~410 MB')], frozen: [tr('1,2 GB edi, muzda 410 MB'), tr('Muzda: bugun')] } : { whole: [tr('Joyiga qaytdi: ~/Projects'), tr('muzda ~640 MB')], frozen: [tr('1,9 GB edi, muzda 640 MB'), tr('3 oydan beri muzda')] };
    let needles = null, grown = block.dataset.is === 'frozen' ? 1 : 0, goal = grown, warm = 0, warmGoal = 0, at = [0, 0], frame = 0, last = 0, drops = 0;
    const draw = () => {
      const w = block.clientWidth, h = block.clientHeight, k = Math.min(devicePixelRatio || 1, 2);
      if (!w) return;
      if (canvas.width !== Math.round(w * k) || canvas.height !== Math.round(h * k)) { canvas.width = Math.round(w * k); canvas.height = Math.round(h * k); needles = null; }
      needles ??= cardFrost(w, h, 11 + n * 6);
      c.setTransform(k, 0, 0, k, 0, 0); c.globalCompositeOperation = 'source-over'; c.clearRect(0, 0, w, h);
      if (grown < 0.001) return;
      const dark = root.classList.contains('dark-room') ? 0.62 : 0.95, until = grown * 1.06;
      const paths = [new Path2D(), new Path2D(), new Path2D()], young = new Path2D();
      for (const [ax, ay, bx, by, birth, width] of needles) if (birth <= until) {
        const p = paths[width > 0.62 ? 0 : width > 0.36 ? 1 : 2];
        p.moveTo(ax, ay); p.lineTo(bx, by);
        if (grown < 0.98 && until - birth < 0.07) { young.moveTo(ax, ay); young.lineTo(bx, by); }
      }
      c.lineCap = 'round';
      [[1.5, 0.95], [1, 0.78], [0.7, 0.56]].forEach(([width, a], i) => { c.lineWidth = width; c.strokeStyle = `rgb(255 255 255 / ${a * dark})`; c.stroke(paths[i]); });
      c.lineWidth = 1.7; c.strokeStyle = '#fff'; c.stroke(young);
      // Chetida qalin, yozuv ustida siyrak, pointer isitgan joyda yoʻq.
      const g = c.createRadialGradient(w * 0.4, h * 0.42, 0, w * 0.4, h * 0.42, w * 0.66);
      g.addColorStop(0, 'rgb(0 0 0 / .16)'); g.addColorStop(0.45, 'rgb(0 0 0 / .30)'); g.addColorStop(1, '#000');
      c.globalCompositeOperation = 'destination-in'; c.fillStyle = g; c.fillRect(0, 0, w, h);
      if (warm > 0.01) {
        const r = 46 * (0.35 + 0.65 * warm), s = c.createRadialGradient(...at, 0, ...at, r);
        s.addColorStop(0, `rgb(0 0 0 / ${warm})`); s.addColorStop(0.5, `rgb(0 0 0 / ${warm * 0.85})`); s.addColorStop(1, 'transparent');
        c.globalCompositeOperation = 'destination-out'; c.fillStyle = s; c.fillRect(0, 0, w, h);
      }
      if (goal < grown && !still.matches) {
        c.globalCompositeOperation = 'source-over';
        for (let i = 0; i < 9; i++) {
          const rnd = v => { const f = Math.sin((i + 1) * v) * 43758.5; return f - Math.floor(f); }, x = (0.05 + 0.9 * rnd(12.9)) * w, size = 1.6 + 1.8 * rnd(78.2), t = (drops / (1.5 + 1.9 * rnd(37.7)) + rnd(4.1)) % 1, y = t ** 2.6 * (h + 14) - 4, tail = Math.min(16, t * t * 22);
          const l = c.createLinearGradient(0, y - tail, 0, y); l.addColorStop(0, 'rgb(255 255 255 / 0)'); l.addColorStop(1, 'rgb(255 255 255 / .6)');
          c.fillStyle = l; c.fillRect(x - size * 0.4, y - tail, size * 0.8, tail);
          c.fillStyle = 'rgb(255 255 255 / .9)'; c.beginPath(); c.ellipse(x, y, size, size * 1.25, 0, 0, 7); c.fill();
          c.fillStyle = 'rgb(128 179 219 / .75)'; c.beginPath(); c.ellipse(x, y + size * 0.3, size * 0.5, size * 0.7, 0, 0, 7); c.fill();
        }
      }
    };
    const tick = now => {
      const dt = Math.min(0.05, last ? (now - last) / 1000 : 1 / 60);
      last = now; drops += dt;
      grown = goal > grown ? Math.min(goal, grown + dt / 2) : Math.max(goal, grown - dt / 1.9);
      warm += (warmGoal - warm) * (1 - Math.exp(-dt * (warmGoal ? 5 : 2.2)));
      draw();
      frame = grown !== goal || Math.abs(warm - warmGoal) > 0.01 ? requestAnimationFrame(tick) : (last = 0);
    };
    const wake = () => { if (still.matches) { grown = goal; draw(); } else frame ||= requestAnimationFrame(tick); };
    const say = is => { [text.textContent, small.textContent] = told[is]; button.textContent = is === 'whole' ? tr('Muzlatiş') : tr('Qaytariş'); foot.replaceChildren(small, button); };
    const busy = async stages => {
      const words = make('small', {}), bar = make('i', {}), meter = make('span', { className: 'meter' }, bar), had = document.activeElement === button;
      foot.replaceChildren(make('div', { style: 'flex: 1; display: grid; gap: 8px' }, words, meter));
      let part = 0;
      for (const [title, to, ms] of stages) { words.textContent = title; await wait(30); bar.style.transitionDuration = `${ms}ms`; bar.style.setProperty('--part', part = to); await wait(ms); }
      return () => { if (had) button.focus({ preventScroll: true }); };
    };
    button.addEventListener('click', async () => {
      const freezes = block.dataset.is === 'whole', plate = plateOf('freezer');
      if (freezes) {
        const back = await busy([[tr('Siqilmoqda, asliga hali tegilmadi'), 0.6, 1500], [tr('Asli bilan soliştirilmoqda'), 1, 1100]]);
        block.dataset.is = 'frozen'; goal = 1; plate?.freeze(true);
        say('frozen'); back();
      } else {
        block.dataset.is = 'melting'; goal = 0; plate?.freeze(false); wake();
        const back = await busy([[tr('Eritilmoqda'), 1, 1900]]);
        block.dataset.is = 'whole'; say('whole'); back();
      }
      wake();
    });
    block.addEventListener('pointermove', e => { if (e.pointerType === 'touch' || still.matches || !grown) return; const b = block.getBoundingClientRect(); at = [e.clientX - b.left, e.clientY - b.top]; warmGoal = 1; wake(); });
    block.addEventListener('pointerleave', () => { warmGoal = 0; wake(); });
    new ResizeObserver(draw).observe(block);
    return draw;
  });
  themed.push(() => ices.forEach(draw => draw()));
}

// MARK: AI yordamchi: savol, reja, maqsadga yetish

{
  const box = $('#plan'), line = $('[data-line]', box), answer = $('[data-answer]', box), asks = $$('[data-ask]');
  const FREE = 21.4, GOAL = 50, gb = v => size(v.toFixed(1));
  const PLANS = {
    room: { told: tr('Avval özi qayta yiğiladiganlarini olamiz. Eski videolarni ham körib çiqsangiz, 50 GB ga yetadi.'), goal: true, steps: [
      [tr('Qayta yiğiladigan vaqtinça fayllarni tozalaş'), tr('Ilovalar kerak bölsa ularni özi qayta yaratadi'), 14.6, true], [tr('Tugagan loyiha nusxalarini oliş'), tr('Ikki oydan beri tegilmagan, işi serverda turibdi'), 7.2, true],
      [tr('Eski katta videolarni köriş'), tr('Uzoq vaqt oçilmagan. Kerakli bölsa, taşqi diskka köçiring'), 11.3, false]] },
    slow: { told: tr('Xotira toraygan, şuning uçun Mac uni diskka köçirib işlayapti. Bir ilovani yopib, unutilgan serverni töxtatsangiz, yengillaşadi.'), steps: [
      [tr('Eng köp xotira olgan ilovani yopiş'), tr('Safari oçiq sahifalarini keyin tiklaydi'), size(3.1), true], [tr('Unutilgan serverni töxtatiş'), tr('5173-portga uç kundan beri heç kim ulanmagan'), size(640, 'MB'), true],
      [tr('Kun oxirida Macʼni qayta yoqiş'), tr('Diskka köçirilgan xotira şunda butunlay böşaydi'), '', false]] },
  };
  let timer = 0;
  const plan = key => {
    const { told, goal, steps: all } = PLANS[key];
    const rows = all.map(([title, why, size, on]) => {
      const b = make('button', { type: 'button', className: 'row' }, make('i', { className: 'tick' }), make('span', {}, make('b', { textContent: title }), make('small', { textContent: why })), make('em', { textContent: typeof size === 'number' ? gb(size) : size }));
      b.setAttribute('aria-pressed', on);
      b.addEventListener('click', () => { b.setAttribute('aria-pressed', b.getAttribute('aria-pressed') !== 'true'); count(); });
      return b;
    });
    const bar = make('i', {}), left = make('b', {}), foot = make('div', { className: 'goal' }, make('span', { className: 'meter' }, bar), make('p', { ariaLive: 'polite' }, make('span', { textContent: tr('Hozir %@ böş, maqsad %@', gb(FREE), size(GOAL)) }), left));
    const count = () => {
      if (!goal) return;
      const free = rows.reduce((n, r, i) => n + (r.getAttribute('aria-pressed') === 'true' ? all[i][2] : 0), FREE), met = free >= GOAL;
      bar.style.setProperty('--part', Math.min(1, free / GOAL)); foot.classList.toggle('met', met);
      left.textContent = met ? tr('Maqsadga yetadi') : tr('Yana %@ kerak', gb(GOAL - free));
    };
    answer.replaceChildren(make('p', { className: 'told', textContent: told }), ...rows, ...(goal ? [foot] : []));
    [...answer.children].forEach((e, i) => { e.style.animationDelay = `${i * 0.09}s`; });
    if (still.matches) count(); else { bar.style.setProperty('--part', FREE / GOAL); left.textContent = ''; setTimeout(count, 620); }
  };
  const say = b => {
    clearInterval(timer);
    asks.forEach(a => a.setAttribute('aria-pressed', a === b));
    const text = [...b.textContent];
    if (still.matches) { line.textContent = b.textContent; plan(b.dataset.ask); return; }
    let n = 0;
    line.textContent = ''; answer.replaceChildren(); box.classList.add('typing');
    timer = setInterval(() => { line.textContent = text.slice(0, ++n).join(''); if (n >= text.length) { clearInterval(timer); setTimeout(() => { box.classList.remove('typing'); plan(b.dataset.ask); }, 380); } }, 42);
  };
  asks.forEach(b => b.addEventListener('click', () => { say(b); asks.find(a => a !== b).focus({ preventScroll: true }); }));
  plan('room');
  if (!still.matches) once(box, 0.5, () => say(asks[0]));
}

// MARK: Jonli lagan: qanday oʻsadi, halqalari nimani bildiradi, boshqa Macʼniki qanday

if (stage) {
  const plate = plateIn($('.vitrine')), dish = $('.vitrine .plate'), marks = $$('.grow button'), rings = $$('[data-rings] button'), title = $('[data-name]');
  const BLOOMS = [0.16, 0.30, 0.48, 0.70, 1], SPANS = [[0.708, 0.962], [0.500, 0.706], [0, 0.496]];
  let naqsh = RISHTON, stageNow = 0, timer = 0;
  const reach = i => {
    stageNow = i;
    marks.forEach((m, k) => { m.classList.toggle('on', k <= i); m.setAttribute('aria-pressed', k === i); });
    $('.grow').style.setProperty('--at', i);
    plate.grow(BLOOMS[i]);
  };
  const say = () => {
    title.textContent = nameOf(naqsh); ringsOf(naqsh).forEach(([name, meaning], i) => { $('b', rings[i]).textContent = name; $('small', rings[i]).textContent = meaning; });
  };
  marks.forEach((m, i) => m.addEventListener('click', () => { clearInterval(timer); reach(i); }));
  let held = null;
  const look = i => { plate.look(i === null ? null : SPANS[i]); rings.forEach((r, k) => { r.classList.toggle('lit', k === i); r.setAttribute('aria-pressed', k === held); }); };
  rings.forEach((r, i) => {
    r.addEventListener('pointerenter', e => { if (e.pointerType !== 'touch') look(i); });
    r.addEventListener('pointerleave', e => { if (e.pointerType !== 'touch') look(held); });
    r.addEventListener('click', () => { held = held === i ? null : i; look(held); });
  });
  dish.addEventListener('pointermove', e => {
    const b = dish.getBoundingClientRect(), x = (e.clientX - b.left) / b.width * 2 - 1, y = 1 - (e.clientY - b.top) / b.height * 2, r = Math.hypot(x, y);
    plate.stir(x, y);
    if (e.pointerType !== 'touch') rings.forEach((b, k) => b.classList.toggle('lit', k === held || r >= SPANS[k][0] && r <= SPANS[k][1]));
  });
  dish.addEventListener('pointerleave', () => look(held));
  plate.grow(BLOOMS[0], true);
  plate.onturn = () => { plate.sweep = 1; say(); plate.grow(BLOOMS[stageNow]); };
  $('[data-other]').addEventListener('click', () => { clearInterval(timer); held = null; look(null); naqsh = another(naqsh); plate.turnTo(ownStyle(naqsh), 0); if (stageNow < 3) reach(4); });
  say();
  reach(still.matches ? 4 : 0);
  // Birinchi koʻrganda oʻzi oʻsib beradi: kurtakdan zarhalgacha.
  once(dish, 0.6, () => { plate.sweepClean(0.1, 1.5); if (!still.matches) setTimeout(() => { timer = setInterval(() => { if (stageNow >= 4) clearInterval(timer); else reach(stageNow + 1); }, 1050); }, 1500); });
}
