import { Cube, Days, Stage, inkOf } from './body.js';
import { SIGNS } from './cube.js';
import { canOpen, said, sample, share as part } from './disk.js';
import { AHEAD, DAYS, OWNERS, inkOfOwner, month, peak, rows as owners } from './month.js';
import { lang, size, tr } from './words.js';

const root = document.documentElement, $ = (s, at = document) => at.querySelector(s), $$ = (s, at = document) => [...at.querySelectorAll(s)];
const media = q => matchMedia(q), make = (tag, props, ...children) => { const e = Object.assign(document.createElement(tag), props); e.append(...children); return e; };
const still = media('(prefers-reduced-motion: reduce)'), night = media('(prefers-color-scheme: dark)'), touch = media('(pointer: coarse)').matches;
/** Sahna kerak boʻlganda bir marta boshlanadi. */
const once = (at, threshold, act, rootMargin = '0px') => { const o = new IntersectionObserver(seen => { if (seen.some(e => e.isIntersecting)) { o.disconnect(); act(); } }, { threshold, rootMargin }); o.observe(at); };
const themed = [], picture = name => new URL(`img/${name}`, import.meta.url).href, pressed = e => e.getAttribute('aria-pressed') === 'true';

let stage = null;
try { stage = new Stage(touch); root.classList.add('live'); stage.onlost = () => root.classList.remove('live'); } catch (e) { console.warn('Kub çizilmadi:', e.message); }

// MARK: Kun va tun

function theme() {
  const dark = root.dataset.theme ? root.dataset.theme === 'dark' : night.matches;
  root.classList.toggle('dark-room', dark);
  stage?.theme(dark, still.matches);
  themed.forEach(f => f(dark));
}
night.addEventListener('change', theme); still.addEventListener('change', theme);
new MutationObserver(theme).observe(root, { attributeFilter: ['data-theme'] });

// MARK: Yuklab olish. Telefonda ilova ochilmaydi, shuning uchun havolani Macʼga yuborish taklif qilinadi.

const isMac = /Mac/.test(navigator.platform) && !navigator.maxTouchPoints;
const notes = text => $$('[data-note]').forEach(n => { n.textContent = text; });
if (!isMac && touch) {
  $$('[data-download]').forEach(a => { a.hidden = true; });
  $$('[data-share]').forEach(b => { b.hidden = false; b.addEventListener('click', share); });
  notes(tr('Cubeam M çipli Macʼda işlaydi (M1 va undan keyingi). Havolani özingizga yuborib, Macʼda oçing.'));
} else if (!isMac) notes(tr('Faqat M çipli Mac uçun (M1 va undan keyingi), macOS 15 va undan yangi'));

async function share() {
  const url = location.origin + location.pathname;
  try { await navigator.share({ title: 'Cubeam', url }); return; } catch (e) { if (e.name === 'AbortError') return; }
  try { await navigator.clipboard.writeText(url); notes(tr('Havola nusxalandi. Uni Macʼda oçing.')); } catch { notes(tr('Macʼda şu manzilni oçing: %@', url)); }
}

// MARK: Kublar. Namuna Mac: ilovaning sinov nusxasidagi sonlar

const STRIPS = { junk: [{ gb: 5.8 }, { gb: 0.36, age: 0.4 }], agents: [{ gb: 8.1 }, { gb: 2.9, age: 0.3 }, { gb: 2.9, age: 0.6 }], large: [{ gb: 38.3 }], developer: [{ gb: 8, age: 0.1 }, { gb: 4.4, age: 0.3 }] };
const APPS = [1, .7, .5, .45, .4, .3, .28, .2, .2, .15, .1, .1, .08, .05, .05, .03, .02, .01].map(share => ({ share, on: false }));
const whole = () => ({ strips: { ...STRIPS }, holding: new Set(['junk', 'agents', 'large', 'developer']), apps: APPS, full: 0.92, waiting: 32.5, ticked: 0, isFree: false, looking: [] });
const calm = () => ({ strips: {}, holding: new Set(), apps: APPS, full: 0.92, waiting: 0, ticked: 0, isFree: false, looking: [] });

const cubes = new Map();
if (stage) for (const c of $$('[data-cube]')) {
  const cube = stage.add(new Cube(c, { tall: { home: innerWidth < 700 ? 5.6 : 4.9, last: 4 }[c.dataset.cube] ?? 4.7, facts: c.dataset.cube === 'last' ? { ...calm(), full: 0.62 } : whole() }));
  cube.whole.full = cube.whole.facts.full;
  if (c.dataset.cube === 'last') cube.dark = true;
  cubes.set(c, cube);
}
const cubeIn = at => cubes.get($('canvas', at));
/** Rasm ustidagi koʻrsatkich qaysi boʻlakda turganini aytadi. */
const watch = (cube, on, press) => {
  const c = cube.canvas, find = e => { const b = c.getBoundingClientRect(); return cube.part(e.clientX - b.left, e.clientY - b.top); };
  c.addEventListener('pointermove', e => { if (e.pointerType === 'touch') return; const spot = find(e); c.style.cursor = spot === null || spot === undefined ? '' : 'pointer'; on(spot ?? null); });
  c.addEventListener('pointerleave', () => on(null));
  c.addEventListener('click', e => { const spot = find(e); if (spot !== null && spot !== undefined) press(spot); });
};
// Kub koʻrsatkichga yoki siljishga qarab ozgina buriladi.
if (stage && touch) {
  let asked = false;
  addEventListener('scroll', () => {
    if (asked) return;
    asked = true;
    requestAnimationFrame(() => { asked = false; for (const c of cubes.values()) if (c.visible) { const b = c.canvas.getBoundingClientRect(); c.point(((b.top + b.height / 2) / innerHeight - 0.5) * -1.6, 0); } });
  }, { passive: true });
} else if (stage) addEventListener('pointermove', e => { for (const c of cubes.values()) if (c.visible) { const b = c.canvas.getBoundingClientRect(); c.point(Math.max(-1, Math.min(1, (e.clientX - b.left - b.width / 2) / innerWidth * 2)), Math.max(-1, Math.min(1, (b.top + b.height / 2 - e.clientY) / innerHeight * 2))); } }, { passive: true });

// MARK: Bosh kub: nomlari yonida turadi, tozalab koʻrsa boʻladi

{
  const box = $('#kub'), cube = cubeIn(box), names = $$('.names li', box), figure = $('[data-figure]', box), button = $('[data-try]', box), told = Object.fromEntries(names.map(n => [n.dataset.part, $('small', n)]));
  const first = Object.fromEntries(Object.entries(told).map(([p, e]) => [p, e.textContent])), WAITS = tr('%@ ortiqça', size(32.5));
  if (cube) {
    // Nom boʻlakning yonida, chiziqsiz: chapdagilari chapga, oʻngdagilari oʻngga qarab.
    const lay = cube.onsize = () => {
      const at = cube.labels(), far = Math.min(26, cube.w * 0.035);
      for (const li of names) { const p = li.dataset.part, [x, y] = at[p], side = { junk: -1, large: -1, agents: 1, developer: 1 }[p] ?? 0; li.className = side < 0 ? 'left' : side > 0 ? 'right' : p; Object.assign(li.style, { left: `${x + side * far}px`, top: `${y + (p === 'ice' ? -far * 1.6 : p === 'apps' ? far * 1.4 : 0)}px` }); }
    };
    lay();
    const light = p => { cube.light(p); names.forEach(n => n.classList.toggle('lit', n.dataset.part === p)); };
    names.forEach(n => { n.addEventListener('pointerenter', e => { if (e.pointerType !== 'touch') light(n.dataset.part); }); n.addEventListener('pointerleave', () => light(null)); });
    watch(cube, light, p => $(`[data-part=${p}] a`, box).click());
  }
  let run = 0, cleaned = false;
  const count = (from, to, ms, say) => { const mine = run, start = performance.now(), go = now => { if (mine !== run) return; const t = Math.min(1, (now - start) / ms), n = from + (to - from) * (1 - (1 - t) ** 3); say(n); if (t < 1) requestAnimationFrame(go); }; if (still.matches) say(to); else requestAnimationFrame(go); };
  const wait = ms => new Promise(r => setTimeout(r, still.matches ? 0 : ms));
  async function clean() {
    if (cleaned) return;
    cleaned = true; const mine = ++run;
    button.disabled = true;
    count(32.5, 0, 1700, n => { figure.textContent = tr('%@ ortiqça', size(n.toFixed(1))); });
    const facts = whole();
    for (const p of ['junk', 'agents', 'developer']) {
      facts.strips = { ...facts.strips, [p]: [] }; facts.holding = new Set(facts.holding); facts.holding.delete(p);
      cube?.set({ ...facts }); told[p].textContent = tr('toza');
      await wait(480); if (mine !== run) return;
    }
    cube?.set({ ...facts, waiting: 0, isFree: true, full: 0.889 });
    await wait(420); if (mine !== run) return;
    figure.textContent = tr('%@ böşadi', size(32.5)); told.disk.textContent = tr('%@ böş', size(110.5));
    button.textContent = tr('Qaytariş'); button.disabled = false;
  }
  function back() {
    run++; cleaned = false; cube?.set(whole());
    for (const p in told) told[p].textContent = first[p];
    figure.textContent = WAITS; button.textContent = tr('Tozalab köring');
  }
  button.addEventListener('click', () => cleaned ? back() : clean());
  $$('[data-download]').forEach(a => a.addEventListener('click', () => { clean(); if (isMac) notes(tr('Yuklanmoqda. Faylni oçib, Cubeamʼni Applications papkasiga olib öting.')); }));
}

// MARK: Boʻlimlar. Keng ekranda bitta kub yopilib-ochilib turadi, telefonda har birining oʻzi bor

for (const e of $$('[data-sign] svg')) e.innerHTML = `<path d="${SIGNS[e.parentNode.dataset.sign]}"/>`;
const FROM = { junk: 'junk', large: 'large', apps: 'apps', map: 'disk', agents: 'agents', developer: 'developer', freezer: 'ice' };
/** Boʻlimda kub nimani koʻrsatadi: ichi (`inside`) va butun kubning oʻzi (`whole`). */
const scenes = {}, current = new Map(), seen = new Set();
const pinOf = step => cubeIn($(`#${step}`).closest('.does')), smallOf = step => cubeIn($(`#${step}`));
const shown = step => stage ? [smallOf(step), ...(current.get(pinOf(step)) === step ? [pinOf(step)] : [])] : [];
const put = (cube, step, deeper) => { const s = scenes[step]; if (!s) return; cube.set(s.whole ?? whole()); cube.show(s.inside ?? null, deeper); if (!s.inside) cube.light(s.lit ?? null); };
const refresh = (step, deeper) => { for (const c of shown(step)) if (c !== smallOf(step) || seen.has(step)) put(c, step, deeper); };
const light = (step, spot) => { for (const c of shown(step)) c.light(spot); };

// Namuna roʻyxat: belgilanadi, Savatga ketadi, joyiga qaytadi. Kubda har qator bitta boʻlak, belgisi ham bir xil.
for (const demo of $$('.demo:not(#ice)')) {
  const step = demo.closest('article').id, rows = $$('.row', demo), sum = $('[data-sum]', demo), note = $('[data-count]', demo), clean = $('[data-clean]', demo), parts = [...rows].sort((a, b) => b.dataset.mb - a.dataset.mb);
  let cleaned = false;
  const picked = () => rows.filter(pressed), total = () => { const mb = picked().reduce((n, r) => n + +r.dataset.mb, 0); return mb >= 1000 ? size(+(mb / 1000).toFixed(1)) : size(mb, 'MB'); };
  const show = () => {
    const n = picked().length;
    if (cleaned) { sum.textContent = tr('%@ Savatga köçirildi', total()); note.textContent = tr('Joy Savatdan öçirilgaç böşaydi'); } else { sum.textContent = n ? tr('%@ tanlandi', total()) : tr('Heç narsa tanlanmagan'); note.textContent = n ? tr('%@ ta, avval Savatga köçadi', n) : tr('Belgilab köring'); }
    clean.disabled = !n; clean.textContent = cleaned ? tr('Qaytariş') : tr('Savatga');
    rows.forEach(r => r.classList.toggle('gone', cleaned && pressed(r)));
    const left = parts.map(r => cleaned && pressed(r) ? 0 : r.dataset.mb / 1000);
    scenes[step] = { inside: { from: FROM[step], parts: parts.map((r, i) => ({ sign: r.dataset.sign, gb: left[i], on: pressed(r) })), hasRest: rows.length > 2, isWhole: !left.some(Boolean) } };
    refresh(step);
  };
  const flip = r => { if (cleaned) return; r.setAttribute('aria-pressed', !pressed(r)); show(); };
  const hover = i => { light(step, i); rows.forEach(r => r.classList.toggle('lit', r === parts[i])); };
  rows.forEach(r => { r.addEventListener('click', () => flip(r)); r.addEventListener('pointerenter', e => { if (e.pointerType !== 'touch') hover(parts.indexOf(r)); }); r.addEventListener('pointerleave', () => hover(null)); });
  clean.addEventListener('click', () => { cleaned = !cleaned; show(); });
  scenes[step] = null; show();
  Object.assign(demo, { hover, press: i => { if (parts[i]) flip(parts[i]); } });
}

// MARK: Disk xaritasi: papka kubning bir qavati, ikkalasidan ham ichiga kirsa boʻladi

const map = (() => {
  const box = $('#folders'), rows = $('[data-rows]', box), crumbs = $('[data-crumbs]', box), LONGEST = 7, path = [sample()];
  let all = [];
  const hover = id => { light('map', id); for (const r of rows.children) r.classList.toggle('lit', r.dataset.id === String(id)); };
  const open = node => { path.push(node); show(true); rows.firstChild.focus({ preventScroll: true }); };
  const row = (node, whole) => {
    const opens = canOpen(node), r = make(opens ? 'button' : 'div', { className: `folder${opens ? ' opens' : ''}${node.kind === 'free' ? ' free' : ''}` }, make('i', {}), make('span', { textContent: node.name }), make('small', { textContent: part(node.size, whole) }), make('em', { textContent: said(node.size) }));
    r.dataset.id = node.id; r.firstChild.style.setProperty('--h', `${Math.max(3, Math.round(18 * Math.sqrt(node.size / whole)))}px`);
    if (opens) { r.type = 'button'; r.addEventListener('click', () => open(node)); }
    r.addEventListener('pointerenter', e => { if (e.pointerType !== 'touch') hover(node.id); });
    r.addEventListener('pointerleave', () => hover(null));
    return r;
  };
  const show = deeper => {
    const focus = path.at(-1), list = [...focus.children].sort((a, b) => (b.kind === 'free') - (a.kind === 'free') || b.size - a.size), some = list.length > LONGEST ? list.slice(0, LONGEST - 1) : list, rest = list.slice(some.length);
    all = rest.length ? [...some, { id: -1, name: tr('Yana %@ ta', rest.length), children: [], size: rest.reduce((n, c) => n + c.size, 0) }] : some;
    rows.replaceChildren(...all.map(n => row(n, focus.size)));
    [...rows.children].forEach((r, i) => { r.style.animationDelay = `${i * 0.025}s`; });
    crumbs.replaceChildren(...path.map((n, i) => { const b = make('button', { type: 'button', textContent: n.name, disabled: i === path.length - 1 }); b.addEventListener('click', () => { path.length = i + 1; show(false); rows.firstChild.focus({ preventScroll: true }); }); return b; }));
    // Qavatlar roʻyxat tartibida, tepadan pastga.
    scenes.map = { inside: { from: 'disk', parts: [], key: focus.id, layers: [...all].reverse().map(n => ({ id: n.id, share: n.size / focus.size, free: n.kind === 'free' })) } };
    refresh('map', deeper);
  };
  show();
  return { hover, press: id => { const n = all.find(n => n.id === id); if (n && canOpen(n)) open(n); } };
})();

// MARK: Muzlatgich: loyiha muz ustuniga oʻtadi va qaytadi

{
  const rows = $$('#ice .row'), GB = [1.9, 1.2], SIGN = ['month', 'clock'];
  const told = [{ whole: tr('Joyiga qaytdi: ~/Projects'), frozen: tr('1,9 GB edi, muzda 640 MB') }, { whole: tr('1,2 GB, 7 oydan beri tegilmagan'), frozen: tr('1,2 GB edi, muzda 410 MB') }];
  const show = () => {
    const ice = rows.map(r => r.dataset.is === 'frozen');
    rows.forEach((r, i) => { $('svg', r).innerHTML = `<path d="${SIGNS[ice[i] ? 'flake' : SIGN[i]]}"/>`; $('small', r).textContent = told[i][r.dataset.is]; const b = $('button', r); b.textContent = ice[i] ? tr('Qaytariş') : tr('Muzlatiş'); b.setAttribute('aria-label', `${b.textContent}: ${$('b', r).textContent}`); });
    scenes.freezer = { inside: { from: 'ice', ice: true, hasIce: ice.some(Boolean), hasRest: true, parts: GB.map((gb, i) => ({ sign: SIGN[i], gb: ice[i] ? 0 : gb })) } };
    refresh('freezer');
  };
  const flip = r => { r.dataset.is = r.dataset.is === 'frozen' ? 'whole' : 'frozen'; show(); };
  rows.forEach(r => $('button', r).addEventListener('click', () => flip(r)));
  Object.assign($('#ice'), { hover: i => { light('freezer', i); rows.forEach((r, n) => r.classList.toggle('lit', n === i)); }, press: i => { if (rows[i]) flip(rows[i]); } });
  show();
}

// MARK: Qidiruv: gap yoziladi, kub ichidan qidiradi, topgan boʻlagi oldinga chiqadi

{
  const ask = $('#ask'), line = $('[data-line]', ask), chips = $('[data-chips]', ask), tries = $$('.try button', ask), PLACES = ['junk', 'agents', 'disk', 'large', 'developer', 'apps'];
  let timer = 0;
  const found = of => { scenes.search = { whole: { ...calm(), strips: STRIPS[of] ? { [of]: STRIPS[of] } : {}, holding: new Set([of]), apps: of === 'apps' ? APPS.map((a, i) => ({ ...a, on: i < 2 })) : APPS }, lit: of }; refresh('search'); };
  const say = b => {
    clearInterval(timer);
    tries.forEach(t => t.setAttribute('aria-pressed', t === b));
    const text = [...b.textContent], parts = () => { chips.replaceChildren(...b.dataset.parts.split('|').map(p => make('li', { textContent: p }))); found(b.dataset.of); };
    if (still.matches) { line.textContent = b.textContent; parts(); return; }
    let n = 0;
    line.textContent = ''; chips.replaceChildren(); ask.classList.add('typing');
    scenes.search = { whole: { ...calm(), looking: PLACES } }; refresh('search');
    timer = setInterval(() => { line.textContent = text.slice(0, ++n).join(''); if (n >= text.length + 14) { clearInterval(timer); ask.classList.remove('typing'); parts(); } }, 42);
  };
  // Tanlangan gap tepada yozilgani uchun roʻyxatdan tushadi, fokus qoʻshnisiga oʻtadi.
  tries.forEach(b => b.addEventListener('click', () => { say(b); tries.find(t => t !== b).focus({ preventScroll: true }); }));
  found('large');
  if (!still.matches) once(ask, 0.7, () => say(tries[0]));
}

// MARK: Yordamchi: savol, reja, maqsadga yetish

{
  const box = $('#plan'), line = $('[data-line]', box), answer = $('[data-answer]', box), asks = $$('[data-ask]');
  const FREE = 21.4, GOAL = 50, gb = v => size(v.toFixed(1));
  const PLANS = {
    room: { told: tr('Avval özi qayta yiğiladiganlarini olamiz. Eski videolarni ham körib çiqsangiz, 50 GB ga yetadi.'), goal: true, steps: [
      [tr('Qayta yiğiladigan vaqtinça fayllarni tozalaş'), tr('Ilovalar kerak bölsa ularni özi qayta yaratadi'), 14.6, true, 'developer'], [tr('Tugagan loyiha nusxalarini oliş'), tr('Ikki oydan beri tegilmagan, işi serverda turibdi'), 7.2, true, 'agents'],
      [tr('Eski katta videolarni köriş'), tr('Uzoq vaqt oçilmagan. Kerakli bölsa, taşqi diskka köçiring'), 11.3, false, 'large']] },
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
      b.addEventListener('click', () => { b.setAttribute('aria-pressed', !pressed(b)); count(); });
      return b;
    });
    const bar = make('i', {}), left = make('b', {}), foot = make('div', { className: 'goal' }, make('span', { className: 'meter' }, bar), make('p', { ariaLive: 'polite' }, make('span', { textContent: tr('Hozir %@ böş, maqsad %@', gb(FREE), size(GOAL)) }), left));
    const count = () => {
      const on = goal ? all.filter((_, i) => pressed(rows[i])) : [], picked = on.reduce((n, s) => n + s[2], 0), free = FREE + picked, met = free >= GOAL;
      // Belgilangan qadam nur sochadi, disk shuncha koʻtariladi.
      scenes.assistant = { whole: goal ? { ...calm(), strips: Object.fromEntries(all.map(s => [s[4], [{ gb: s[2], age: on.includes(s) ? 0 : 1 }]])), holding: new Set(on.map(s => s[4])), waiting: picked } : calm() };
      refresh('assistant');
      if (!goal) return;
      bar.style.setProperty('--part', Math.min(1, free / GOAL)); foot.classList.toggle('met', met);
      left.textContent = met ? tr('Maqsadga yetadi') : tr('Yana %@ kerak', gb(GOAL - free));
    };
    answer.replaceChildren(make('p', { className: 'told', textContent: told }), ...rows, ...(goal ? [foot] : []));
    [...answer.children].forEach((e, i) => { e.style.animationDelay = `${i * 0.09}s`; });
    if (still.matches) count(); else { bar.style.setProperty('--part', FREE / GOAL); setTimeout(count, 620); }
  };
  const say = b => {
    clearInterval(timer);
    asks.forEach(a => a.setAttribute('aria-pressed', a === b));
    const text = [...b.textContent];
    if (still.matches) { line.textContent = b.textContent; plan(b.dataset.ask); return; }
    let n = 0;
    line.textContent = ''; answer.replaceChildren(); box.classList.add('typing');
    scenes.assistant = { whole: { ...calm(), looking: ['disk', 'developer', 'agents', 'large'] } }; refresh('assistant');
    timer = setInterval(() => { line.textContent = text.slice(0, ++n).join(''); if (n >= text.length + 14) { clearInterval(timer); box.classList.remove('typing'); plan(b.dataset.ask); } }, 42);
  };
  asks.forEach(b => b.addEventListener('click', () => { say(b); asks.find(a => a !== b).focus({ preventScroll: true }); }));
  plan('room');
  if (!still.matches) once(box, 0.5, () => say(asks[0]));
}

// Sahifa siljiganda kub oʻsha boʻlimga oʻtadi.
if (stage) {
  const near = new IntersectionObserver(list => { for (const e of list) if (e.isIntersecting) { const step = e.target.id, pin = pinOf(step); if (current.get(pin) !== step) { current.set(pin, step); put(pin, step); } } }, { rootMargin: '-50% 0px -50% 0px' });
  for (const a of $$('article[data-step]')) {
    const step = a.id, act = step === 'map' ? map : step === 'freezer' ? $('#ice') : $('.demo', a);
    near.observe(a);
    if (!current.has(pinOf(step))) { current.set(pinOf(step), step); once(a.closest('.does'), 0, () => put(pinOf(step), current.get(pinOf(step))), '-30% 0px'); }
    once($('.cube', a), 0.5, () => { seen.add(step); put(smallOf(step), step); });
    if (act) watch(smallOf(step), act.hover, act.press);
  }
  const acts = { map, freezer: $('#ice') }, now = c => { const step = current.get(c); return acts[step] ?? $('.demo', $(`#${step}`)); };
  for (const pin of $$('.pin').map(cubeIn)) watch(pin, s => now(pin)?.hover?.(s), s => now(pin)?.press?.(s));
}

// MARK: Disk tarixi: ustunlar bir marta oʻsib chiqadi, kun ustida toʻxtasa oʻsha kun, egasi ustida toʻxtasa oʻsha rang qoladi

{
  const box = $('#days'), tag = $('[data-tag]'), dates = $('[data-dates]'), list = $('[data-owners]'), story = $('[data-story]');
  const MONTHS = ['yanvar', 'fevral', 'mart', 'aprel', 'may', 'iyun', 'iyul', 'avgust', 'sentabr', 'oktabr', 'noyabr', 'dekabr'], WEEK = ['yakşanba', 'duşanba', 'seşanba', 'çorşanba', 'payşanba', 'juma', 'şanba'];
  const ON = [tr('Yakşanba kuni'), tr('Duşanba kuni'), tr('Seşanba kuni'), tr('Çorşanba kuni'), tr('Payşanba kuni'), tr('Juma kuni'), tr('Şanba kuni')];
  const intl = (d, ask) => new Intl.DateTimeFormat(lang === 'ru' ? 'ru' : 'en-GB', ask).format(d);
  const day = back => { const d = new Date(); d.setDate(d.getDate() - back); return d; }, short = back => { const d = day(back); return lang === 'uz' ? `${d.getDate()}-${MONTHS[d.getMonth()]}` : intl(d, { day: 'numeric', month: 'long' }); }, week = back => lang === 'uz' ? WEEK[day(back).getDay()] : intl(day(back), { weekday: 'long' });
  const gb = v => size(v.toFixed(1)), name = back => back ? `${week(back)}, ${short(back)}` : tr('bugun, %@', short(0));
  const pile = (all, way) => Object.entries(all).filter(([, v]) => v * way > 0).map(([who, v]) => ({ ink: inkOfOwner(who), gb: Math.abs(v) })).sort((a, b) => b.gb - a.gb);
  let days = null, picked = null, held = null;
  if (stage) days = stage.add(new Days($('canvas', box), month.map(d => ({ came: pile(d.all, 1), went: pile(d.all, -1) })), AHEAD)); else box.hidden = true;
  const visible = () => month.slice(-days.days.length), index = d => visible().indexOf(d);

  const place = (e, x, y) => { const w = e.offsetWidth; e.style.transform = `translate(${Math.round(Math.min(Math.max(0, x - w / 2), box.clientWidth - w))}px, ${Math.round(y)}px)`; };
  const say = d => { tag.replaceChildren(name(d.back), ...(d.added >= 0.05 ? [make('b', { textContent: `+${gb(d.added)}` })] : []), ...(d.removed >= 0.05 ? [` −${gb(d.removed)}`] : [])); const i = index(d); place(tag, days.x(i), Math.max(0, days.top(i) - 44)); };
  const lit = who => { if (!days) return; if (who !== null) days.lit = inkOfOwner(who); else days.lit = null; days.dirty = true; stage.wake(); };
  const fill = () => {
    const all = owners(picked === null ? month : [visible()[picked]]).slice(0, 8), dark = root.classList.contains('dark-room');
    list.replaceChildren(...(all.length ? all.map(r => {
      const [title, where] = OWNERS[r.who], li = make('li', {}, make('i', {}), make('span', {}, make('b', { textContent: title }), make('small', { textContent: where || tr('Yangilanişlar va vaqtinçalik fayllar') })), make('em', { className: r.added ? '' : 'away', textContent: r.added ? `+${gb(r.added)}` : `−${gb(r.removed)}` }));
      li.firstChild.style.setProperty('--tile', inkOf(inkOfOwner(r.who), dark).map(v => Math.round(v * 255)).join(' '));
      li.addEventListener('pointerenter', e => { if (e.pointerType !== 'touch') lit(r.who); });
      li.addEventListener('pointerleave', () => lit(null));
      return li;
    }) : [make('li', { textContent: tr('Bu kuni sezilarli özgariş bölmagan') })]));
  };
  const show = i => {
    if (i === picked) return;
    picked = i; days.hover = i; stage.wake();
    const d = i === null ? peak : visible()[i];
    say(d); fill();
    box.setAttribute('aria-valuenow', DAYS - 1 - d.back); box.setAttribute('aria-valuetext', tag.textContent);
  };
  if (days) {
    const lay = days.onsize = () => {
      const last = days.days.length - 1, end = last + AHEAD; days.told = index(peak);
      const marks = visible().map((d, i) => [d.back, i]).filter(([back, i]) => day(back).getDay() === 1 && i > 0 && i < last - 2).map(([back, i]) => [make('span', { textContent: short(back) }), days.x(i)]);
      marks.push([make('span', { className: 'now', textContent: tr('bugun') }), days.x(last)], [make('span', { className: 'end', textContent: days.w < 520 ? tr('%@, töla', short(-AHEAD)) : tr('%@, disk töladi', short(-AHEAD)) }), days.x(end)]);
      dates.replaceChildren(...marks.map(m => m[0])); marks.forEach(([e, x]) => place(e, x, 0));
      // Bir-biriga tegadigan sana yozilmaydi: «bugun» va «töladi» muhimroq.
      let edge = Infinity; for (const [e] of [...marks].reverse()) { const r = e.getBoundingClientRect(); if (r.right > edge - 10) e.remove(); else edge = r.left; }
      if (picked !== null && picked > last) picked = null;
      say(picked === null ? peak : visible()[picked]);
    };
    lay();
    const at = e => days.column(e.clientX - box.getBoundingClientRect().left);
    box.addEventListener('pointermove', e => { if (e.pointerType !== 'touch' || e.buttons) show(at(e) ?? held); });
    box.addEventListener('pointerleave', () => show(held));
    box.addEventListener('click', e => { const i = at(e); held = i === held ? null : i; show(held); });
    box.addEventListener('keydown', e => {
      const move = { ArrowLeft: -1, ArrowRight: 1 }[e.key];
      if (move) { e.preventDefault(); held = Math.min(days.days.length - 1, Math.max(0, (held ?? index(peak)) + move)); show(held); } else if (e.key === 'Escape') { held = null; show(null); }
    });
    box.addEventListener('blur', () => { if (!touch) { held = null; show(null); } });
    once(box, 0.35, () => days.grow());
  }
  story.textContent = tr('%@ Xcode 14,2 GB qöşdi. Kuniga örtaça 2,5 GB qöşilyapti, şunday ketsa, disk %@ kundan keyin töladi.', ON[day(peak.back).getDay()], AHEAD).replace(/(\d) /g, '$1\u00a0');
  themed.push(fill);
}

// MARK: Menyu qatoridagi panel: ilovadan olingan rasmlar, kubning boʻlagi oʻz sahifasini ochadi

{
  const box = $('#popover'), tip = $('[data-tip]'), W = 400, H = 608, home = $('img', box);
  // Bosiladigan joylar: nomi, qaysi sahifa, chap, tepa, eni, boʻyi.
  const NOW = [236, 514, 100, 46], SPOTS = {
    mac: [[tr('Protsessor'), 'processor', 8, 190, 142, 104], [tr('Internet'), 'network', 250, 190, 144, 104], [tr('Xotira'), 'memory', 8, 297, 142, 98], [tr('Batareya'), 'battery', 250, 297, 144, 98], [tr('Disk'), 'disk', 147, 208, 106, 216], [tr('Oşa paytni köriş'), 'moment', 118, 512, 164, 50], [tr('Oşa paytni köriş'), 'moment', 296, 434, 46, 66]],
    processor: [[tr('Loyihalar'), 'projects', 264, 450, 132, 48], [tr('Oşa paytni köriş'), 'moment', 326, 98, 46, 142]],
  };
  const TOLD = {
    moment: tr('22 soniya oldin Mac 3 soniya qotgan edi. Protsessorni band qilganlar: Xcode 68%, Safari 9%, ekran xizmati 6%.'),
    disk: tr('Disk: 412 GB böş, şunday ketsa 3 oyda töladi. Ortiqça fayllar 16,4 GB, Savatda 12 GB.'), memory: tr('Xotira: 16 GB dan 8 GB böş, yetarli.'), processor: tr('Protsessor: 13% band. Grafikda Mac qotgan payt belgilangan, pastda hozir eng köp işlatayotgan ilovalar.'),
    battery: tr('Batareya: 73%. Siçqonça 41%, AirPods Pro 64%. Music Macʼni uxlatmayapti.'), network: tr('Internet: tezlik, lokal va taşqi IP, Wi-Fi, VPN va tezlikni ölçaş tugmasi.'), projects: tr('Loyihalar: har biri qança xotira olgani va oçiq portlar. 5173-port 3 kundan beri bekor, uni töxtatiş tugmasi bor.'),
  };
  const src = page => picture(`panel/${lang === 'uz' ? '' : `${lang}/`}${page}-${root.classList.contains('dark-room') ? 'dark' : 'light'}.webp`);
  const button = (name, [x, y, w, h], act) => { const b = make('button', { type: 'button', onclick: act }); b.setAttribute('aria-label', name); Object.assign(b.style, { left: `${x / W * 100}%`, top: `${y / H * 100}%`, width: `${w / W * 100}%`, height: `${h / H * 100}%` }); return b; };
  const doors = page => (SPOTS[page] ?? []).map(([name, to, ...rect]) => { const b = button(name, rect, () => open(to, rect, b)); return b; });
  const sheets = [];
  const under = () => sheets.at(-1) ?? box, quiet = (at, isQuiet) => [...at.children].forEach(c => { if (c.tagName === 'BUTTON') c.inert = isQuiet; });
  const slide = (sheet, [x, y, w, h], back) => { sheet.style.transformOrigin = `${(x + w / 2) / W * 100}% ${(y + h / 2) / H * 100}%`; return sheet.animate([{ opacity: 0, transform: 'scale(1.05)' }, { opacity: 1, transform: 'none' }], { duration: still.matches ? 0 : 280, easing: 'cubic-bezier(.3, .9, .3, 1)', fill: 'both', direction: back ? 'reverse' : 'normal' }); };
  function open(page, rect, from) {
    const below = under(), sheet = make('div', { className: 'sheet' }), img = Object.assign(new Image(W, H), { src: src(page), alt: TOLD[page] });
    img.dataset.page = page;
    tip.style.opacity = 0;
    const leave = async () => { quiet(sheet, true); await slide(sheet, rect, true).finished; sheet.remove(); sheets.pop(); quiet(below, false); from.focus({ preventScroll: true }); };
    const close = button(tr('Orqaga'), [4, 6, 128, 36], leave);
    sheet.append(img, close, ...doors(page), ...(page === 'moment' ? [button(tr('Hozirga qaytiş'), NOW, leave)] : []));
    sheet.addEventListener('keydown', e => { if (e.key === 'Escape') { e.stopPropagation(); leave(); } });
    quiet(below, true); box.append(sheet); sheets.push(sheet); sheet.style.opacity = 0;
    img.decode().catch(() => {}).then(() => { sheet.style.opacity = ''; slide(sheet, rect, false); close.focus({ preventScroll: true }); });
  }
  box.append(...doors('mac'));
  themed.push(() => { home.src = src('mac'); for (const i of $$('.sheet img', box)) i.src = src(i.dataset.page); });
  // Sahifalar panel koʻringanda yuklab qoʻyiladi, bosganda kutdirmaydi.
  once(box, 0, () => { for (const page of Object.keys(TOLD)) new Image().src = src(page); }, '300px');
}

theme();
