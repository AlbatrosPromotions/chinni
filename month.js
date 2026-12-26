// Disk tarixi uchun namuna: bir oy, kim qaysi kuni qancha joy olgani.
import { tr } from './words.js';

const { max } = Math;
export const DAYS = 30, AHEAD = 9;

/** Kim: nomi, papkasi. Tartibi rangini beradi: eng kattasi xonadan eng uzoq moviy. */
export const OWNERS = {
  xcode:     ['Xcode', '~/Library/Developer/Xcode'],
  films:     ['Movies', '~/Movies'],
  worktrees: [tr('Loyiha nusxalari'), tr('~/Projects/dokon/.claude/worktrees')],
  photos:    [tr('Fotolar'), '~/Pictures/Photos Library'],
  docker:    ['Docker', '~/Library/Containers/com.docker.docker'],
  loads:     ['Downloads', '~/Downloads'],
  figma:     ['Figma', '~/Library/Application Support/Figma'],
  rest:      [tr('macOS va mayda narsalar'), ''],
};
export const inkOfOwner = who => Object.keys(OWNERS).indexOf(who);

/** Necha kun oldin, kim, necha GB. Minus: boʻshagan joy. */
const STORY = {
  29: { rest: .6 }, 28: { docker: 1.2, rest: .3 }, 26: { photos: 3.8, docker: .9 }, 24: { xcode: 2.1, photos: 1 }, 22: { worktrees: 5.2, docker: 1.4, rest: .6 }, 21: { docker: .8 },
  20: { films: 2.6, rest: .4 }, 18: { xcode: 6.9, worktrees: 1.6, rest: .5 }, 16: { photos: 1.4 }, 15: { loads: 3.1, docker: 1.1 }, 13: { docker: 2.2, worktrees: 1.2 },
  12: { xcode: 1.1, worktrees: -5.6, docker: -2 }, 10: { films: 4.4, photos: 1.9, docker: .8 }, 9: { figma: .7 }, 8: { docker: 1, worktrees: .6 }, 6: { photos: 2.4, loads: .6 },
  5: { films: -4.1, rest: .4 }, 4: { worktrees: 3.3, xcode: 1.8 }, 3: { xcode: 14.2, docker: 1.3, rest: .7 }, 2: { loads: 2, photos: 1.2, xcode: -1 }, 1: { films: 6.1, worktrees: 1, rest: .5 }, 0: { docker: .9, rest: .2 },
};
const sum = (day, way) => Object.values(day).reduce((n, v) => n + max(0, v * way), 0);
export const month = Array.from({ length: DAYS }, (_, i) => { const back = DAYS - 1 - i, all = STORY[back] ?? {}; return { back, all, added: sum(all, 1), removed: sum(all, -1) }; });
export const peak = month.reduce((a, b) => b.added > a.added ? b : a);
/** Tanlangan kun yoki butun oy: kim qancha qoʻshgani, kattasi birinchi. */
export function rows(days) {
  const out = new Map();
  for (const { all } of days) for (const [who, gb] of Object.entries(all)) { const r = out.get(who) ?? { who, added: 0, removed: 0 }; if (gb > 0) r.added += gb; else r.removed -= gb; out.set(who, r); }
  return [...out.values()].sort((a, b) => b.added - a.added || b.removed - a.removed);
}
