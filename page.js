import { openStage } from './plate.js';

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

const pin = plateIn($('.pin')), steps = $$('article[data-step]');
let current = 'worktrees', cleaned = false;
if (stage) {
  const watch = new IntersectionObserver(seen => {
    for (const e of seen) if (e.isIntersecting) { plates.get(e.target).sweepClean(0.15); watch.unobserve(e.target); }
  }, { threshold: 0.6 });
  const middle = new IntersectionObserver(seen => {
    for (const e of seen) if (e.isIntersecting) {
      const step = current = e.target.dataset.step;
      pin.autoSweep = step === 'worktrees' && !cleaned ? null : { delay: 0.3 };
      pin.turnTo(step);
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
