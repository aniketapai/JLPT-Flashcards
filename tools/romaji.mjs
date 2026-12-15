// Romaji with a space between words: 座ってください -> suwatte kudasai, 豚骨ラーメン -> tonkotsu raamen.
// data/romaji-spaces.txt has the splits that no rule can find.
import { readFileSync } from 'node:fs';
await import('../js/kana.js');
const { kanaToRomaji } = globalThis.Kana;

const listed = new Map(); // reading -> the same reading with spaces
for (const l of readFileSync(new URL('../data/romaji-spaces.txt', import.meta.url), 'utf8').split(/\r?\n/)) {
  if (l.trim() && !l.startsWith('#')) listed.set(l.replace(/\s/g, ''), l.trim());
}
const used = new Set();

// helper verbs after a て-form; でき... is "can", not で + き
const TE = /([てで])(ください|下さい|い(?:ます|ました|ません|ましょう|る|た|て|ない|なかった|なさい|ただ)|いき(?:ます|ました)|しま(?:い|う|っ)|くれ|くだ|おき(?:ます|ました)|おいて|おく|み(?:ます|ました|ましょう|て|たい|る|た)|もら|あげ|ほし)/;
const TE_KI = /(て)(き(?:ます|ました|て|た)|くる)/;
const SURU = /^([一-鿿々]{2,}|[ァ-ヺー]{2,}|ドキドキ|びっくり|がっかり|さっぱり|のんびり|はっきり|しっかり|ゆっくり|お願い|雨宿り|居眠り|買い物|朝寝坊)((?:し(?:ます|ました|ません|ましょう|て|た|な|よう|そう)|する|すれば|さ(?:れ|せ)|でき|いたし).*)$/;
// し belongs to the verb here: 目指す, 見直す
const NOT_SURU = /^(目指|見直|見逃|見渡|手放|取消|引越|見出|話|直)/;

const ENDINGS = [['ません', 'でした'], ['ない', 'です'], ['なければ', 'なりません'], ['なければ', 'ならない']];

/** [surface, kana] -> the kana with spaces, by rule. */
function byRule(w, r) {
  for (const [a, b] of ENDINGS) if (w.endsWith(a + b) && r.endsWith(a + b)) return byRule(w.slice(0, -b.length), r.slice(0, -b.length)) + ' ' + b;
  const s = w.match(SURU);
  if (s && !NOT_SURU.test(w) && r.endsWith(s[2])) return r.slice(0, -s[2].length) + ' ' + byRule(s[2], s[2]);
  for (const re of [TE, TE_KI]) {
    // the て must be written out in the word and have a verb in front of it
    const m = w.match(re);
    if (!m || (m.index === 0 && !/^して/.test(w))) continue;
    const tail = w.slice(m.index + 1);
    if (r.endsWith(m[1] + tail)) return r.slice(0, -tail.length) + ' ' + byRule(tail, tail);
  }
  return r;
}

export function spacedKana(w, r) {
  const k = listed.get(r);
  if (k) { used.add(r); return k; }
  return byRule(w, r);
}
export const isListed = (r) => listed.has(r);
/** [particles]: read a lone は as wa. Not for 歯 or 葉, which are a whole word on their own. */
export function toRomaji(spaced, particles = spaced.includes(' ')) {
  return spaced.split(/[ ・]/).map((p) => kanaToRomaji(p, particles)).join(' ').replace(/、\s*/g, ', ').replace(/[～〜]/g, '~');
}
export const romajiOf = (w, r) => { const s = spacedKana(w, r); return toRomaji(s, s.includes(' ') || w === r); };
/** Lines of the list that matched nothing: a typo, or a word that is gone. */
export const unusedSpaces = () => [...listed.keys()].filter((k) => !used.has(k));
