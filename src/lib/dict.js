import { CARDS, KANJI, MENU } from '../store.js';
import { toHiragana, romajiToHiragana } from './kana.js';
import { isPunct } from './text.js';

// One entry per word|reading. Deck words come first (N5, then N4, then N3, so a word that appears in two
// levels points at the easier card) and the menu words; words that only appear inside example sentences follow.
function buildDict() {
  const map = new Map();
  for (const c of CARDS) {
    const k = c.word + '|' + c.kana;
    const e = map.get(k);
    if (e) { e.cards.push(c.id); if (!e.lvs.includes(c.lv)) e.lvs.push(c.lv); continue; }
    map.set(k, { w: c.word, r: c.kana, rm: c.romaji, m: c.en, pos: c.pos, card: c.id, cards: [c.id], lvs: [c.lv], refs: [] });
  }
  for (const c of CARDS) {
    if (!c.ex) continue;
    for (const t of c.ex.tokens) {
      if (isPunct(t) || !t.m) continue;
      const k = t.w + '|' + t.r;
      let e = map.get(k);
      if (!e && c.lv === MENU) continue; // prices and the like
      if (!e) map.set(k, (e = { w: t.w, r: t.r, rm: t.rm, m: t.m, cards: [], lvs: [], refs: [] }));
      if (!e.card && !e.lvs.includes(c.lv)) e.lvs.push(c.lv); // sentence words: the levels they turn up in
      if (!e.refs.includes(c.id)) e.refs.push(c.id);
    }
  }
  // kanji cards (a kanji in two decks has one entry pointing at the easier card)
  for (const k of KANJI) {
    const key = 'kanji|' + k.k;
    const e = map.get(key);
    if (e) { e.cards.push(k.id); if (!e.lvs.includes(k.lv)) e.lvs.push(k.lv); continue; }
    map.set(key, { w: k.k, r: k.kana, rm: k.romaji, m: k.en, pos: 'kanji', kanji: true, card: k.id, cards: [k.id], lvs: [k.lv], refs: [] });
  }
  const list = [...map.values()];
  for (const e of list) {
    // words with two readings (く、きゅう) match on either
    e.hrs = toHiragana(e.r).replace(/[～〜]/g, '').split(/、\s*/);
    e.rms = e.rm.replace(/['\s~-]/g, '').split(',');
    e.mLow = e.m.toLowerCase();
    e.wFlat = e.w.replace(/[～〜]/g, '');
  }
  return list;
}

export const DICT = buildDict();
export const MAX_RESULTS = 200;

/**
 * Search by kanji, kana, romaji or English.
 * opts.lv: only entries from that level; opts.cardsOnly: only deck words (no kanji); opts.limit.
 */
export function search(qRaw, { lv = null, cardsOnly = false, limit = MAX_RESULTS } = {}) {
  const pool = DICT.filter((e) => (!cardsOnly || (e.card && !e.kanji)) && (lv === null || e.lvs.includes(lv)));
  const q = qRaw.trim().toLowerCase();
  if (!q) return pool.filter((e) => e.card).slice(0, limit);
  const latin = /^[a-z\s'\-āīūēōâîûêô]+$/.test(q);
  const hira = latin ? romajiToHiragana(q.replace(/\s+/g, '')) : toHiragana(q);
  const qFlat = q.replace(/['\s-]/g, '');
  const scored = [];
  for (const e of pool) {
    let s = 0;
    if (e.w === q || e.wFlat === q || e.hrs.includes(hira)) s = 100;
    else if (latin && e.rms.includes(qFlat)) s = 95;
    else if (e.wFlat.startsWith(q) || e.hrs.some((h) => h.startsWith(hira))) s = 70;
    else if (latin && e.rms.some((r) => r.startsWith(qFlat))) s = 65;
    else if (e.w.includes(q) || (hira.length > 1 && e.hrs.some((h) => h.includes(hira)))) s = 40;
    if (latin) {
      const words = e.mLow.split(/[;,()\s/|]+/);
      if (words.includes(q) || e.mLow.split(/\s*[;|]\s*/).includes(q)) s = Math.max(s, 90);
      else if (q.length > 2 && e.mLow.includes(q)) s = Math.max(s, 30);
    }
    if (s) scored.push([s + (e.card ? 5 : 0) - (e.kanji ? 3 : 0) - e.w.length * 0.1, e]);
  }
  return scored.sort((a, b) => b[0] - a[0]).slice(0, limit).map((x) => x[1]);
}
