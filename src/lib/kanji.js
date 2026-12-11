import deck from '../../data/deck.json';

// kanji -> 5 / 4 / 3 (the easiest kanji deck it is in); anything else is "N2+"
const LEVEL = deck.kanjiLevel;
const isKanji = (ch) => /[一-鿿]/.test(ch);

export const KANJI_COLORS = [
  [5, 'N5'], [4, 'N4'], [3, 'N3'], [0, 'N2+'],
];

/**
 * Splits text into runs for display: { t, lv } where lv is 5/4/3 for a kanji from that deck, 0 for a kanji
 * in none of them, and null for kana and everything else. 々 takes the level of the kanji before it.
 */
export function kanjiRuns(text) {
  const out = [];
  let prev = null;
  for (const ch of text || '') {
    let lv = null;
    if (isKanji(ch)) lv = LEVEL[ch] || 0;
    else if (ch === '々') lv = prev;
    prev = lv;
    const last = out[out.length - 1];
    if (last && last.lv === null && lv === null) last.t += ch;
    else out.push({ t: ch, lv });
  }
  return out;
}

export const kanjiLevelOf = (ch) => (isKanji(ch) ? LEVEL[ch] || 0 : null);
