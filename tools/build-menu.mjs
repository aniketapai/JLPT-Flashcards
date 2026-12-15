// The Menu deck: words for reading Japanese menus. build-deck.mjs imports readMenu().
//
// data/menu/NN.txt: "# Section name", then one word per line, separated by "|":
//   id|word|kana|English|note
// Kana is left empty when the word is written in kana only; the note is optional.
// Ids are permanent, because progress is saved under them: never renumber. Give a new word the next free
// number, anywhere in the files. `node tools/build-menu.mjs --ids` fills in ids for lines that have none.
//
// data/menu/lines.txt: sample menu lines, "English<TAB>line". Without English one is made from the words.
//   A line is cut at "|" and at punctuation. Each piece is a word from this deck, a price (680円),
//   surface=reading=meaning (or surface=meaning for kana), or a glossary word declared with "@" at the top.
//   Every word gets the first line that contains it as its example.
//
// A compound is also split into the deck words it is made of (豚骨醤油 = 豚骨 + 醤油) when their readings add up.
import { readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
await import('../js/kana.js');
const { toHiragana } = globalThis.Kana;
const { spacedKana, toRomaji, romajiOf, isListed } = await import('./romaji.mjs');

const dir = join(dirname(fileURLToPath(import.meta.url)), '..', 'data', 'menu');
export const MENU_LV = 0;
export const MENU_ID = 60000;
const HAN = /[㐀-鿿豈-﫿々〆〼]/;
const KANA = /^[ぁ-ゖァ-ヺー・]+$/;
const PUNCT = /([\s、。！？!?,（）()・]+)/;

const files = () => readdirSync(dir).filter((f) => /^\d+\.txt$/.test(f)).sort();

// pieces that only turn up inside other words, or mean something plainer there (these win over the deck's own)
const PIECES = [
  ['丼', 'どん', 'rice bowl'], ['盛り', 'もり', 'platter; portion'], ['寿司', 'ずし', 'sushi'], ['天', 'てん', 'tempura'],
  ['玉', 'たま', 'egg'], ['串', 'くし', 'skewer'], ['串', 'ぐし', 'skewer'], ['酒', 'ざけ', 'sake'], ['酒', 'しゅ', 'alcohol'],
  ['茶', 'ちゃ', 'tea'], ['鍋', 'なべ', 'hotpot'], ['汁', 'じる', 'soup'], ['飯', 'めし', 'rice'], ['席', 'せき', 'seat'],
  ['料', 'りょう', 'charge'], ['割り', 'わり', 'mixed with'], ['焼酎', 'じょうちゅう', 'shochu'], ['ポン酢', 'ポンず', 'citrus soy sauce'],
  ['貝', 'がい', 'shellfish'], ['蟹', 'がに', 'crab'], ['鮪', 'まぐろ', 'tuna'], ['烏賊', 'いか', 'squid'], ['玉子', 'たまご', 'egg'],
  ['豆腐', 'どうふ', 'tofu'], ['刺し', 'さし', 'raw, sliced'], ['料理', 'りょうり', 'cuisine; dishes'], ['限定', 'げんてい', 'limited'],
  ['唐揚げ', 'からあげ', 'fried chicken-style'], ['の', 'の', 'of'], ['と', 'と', 'and'], ['ハイ', 'ハイ', 'highball-style, with shochu'],
  ['梅', 'うめ', 'plum'], ['蕎麦', 'そば', 'buckwheat'], ['芋', 'いも', 'potato'], ['漬け', 'づけ', 'pickled, marinated'],
  ['茶漬け', 'ちゃづけ', 'rice with tea or broth poured over'], ['牛', 'ぎゅう', 'beef'], ['醤油', 'じょうゆ', 'soy sauce'], ['味噌', 'みそ', 'miso'], ['だれ', 'だれ', 'sauce'], ['餅', 'もち', 'rice cake'],
];
// splits that add up but are not where the word comes from
const WHOLE = new Set([
  '牛乳', 'トロトロ', 'ジューシーご飯', 'パンケーキ', 'ウインナーコーヒー', '蟹味噌', '玉葱', '玉こんにゃく', '煮込み', '冷やおろし', '冷や汁',
  '味噌煮込みうどん', 'もつ煮込み', '牡丹海老', '温玉', '牡蠣の土手鍋', '牡蠣の土手焼き', 'お茶漬け', '〆鯖', 'ラム酒', '芋煮',
]);

function partsOf(c, pool) {
  if (WHOLE.has(c.word)) return null;
  const best = new Map();
  const walk = (i, j) => {
    if (i === c.word.length) return j === c.kana.length ? [] : null;
    const key = i + ',' + j;
    if (best.has(key)) return best.get(key);
    let found = null;
    for (const p of pool.get(c.word[i]) ?? []) {
      if (p.w === c.word || !c.word.startsWith(p.w, i) || !c.kana.startsWith(p.r, j)) continue;
      const rest = walk(i + p.w.length, j + p.r.length);
      if (rest && (!found || rest.length + 1 < found.length)) found = [p, ...rest];
    }
    best.set(key, found);
    return found;
  };
  const parts = walk(0, 0);
  return parts && parts.length > 1 ? parts : null;
}

// endings that stay attached to a short word: shioyaki, misoshiru, but horumon yaki
const BOUND = new Set(['丼', '肉', '酒', '茶', '貝', '蟹', '玉', '天', '串', '飯', '汁', '鍋', '煮', '焼き', '揚げ', '漬け', '盛り', '巻き', '蒸し', '割り', '餅', '席', '料', '込み', '葱', '芋', 'だれ', '和え']);

/** The reading of a menu word with spaces between the words it is made of. */
function spaceMenu(c, words) {
  const spaced = spacedKana(c.word, c.kana);
  if (isListed(c.kana) || !c.parts || c.kana.length <= 4) return spaced;
  let out = '', last = '';
  for (const p of c.parts) {
    const own = words.get(`${p.w}|${p.r}`);
    const s = own ? spaceMenu(own, words) : p.r;
    const voiced = /^[がざだばぱぐずづぶじぢびご]/.test(p.r) && !own; // rendaku: one word, as in nigirizushi
    out += (out && !(voiced || (BOUND.has(p.w) && last.length <= 3)) ? ' ' : '') + s;
    last = p.r;
  }
  return out;
}

function stampIds() {
  const rows = files().map((f) => [f, readFileSync(join(dir, f), 'utf8').split(/\r?\n/)]);
  let max = 0;
  for (const [, ls] of rows) for (const l of ls) max = Math.max(max, +(l.match(/^(\d+)\|/)?.[1] ?? 0));
  for (const [f, ls] of rows) {
    writeFileSync(join(dir, f), ls.map((l) => (!l.trim() || l.startsWith('#') || /^\d+\|/.test(l) ? l : `${++max}|${l}`)).join('\n'));
  }
  console.log(`Ids run up to ${max}.`);
}

/** 1280 -> せん にひゃく はちじゅう */
function readNumber(n) {
  const D = ['', 'いち', 'に', 'さん', 'よん', 'ご', 'ろく', 'なな', 'はち', 'きゅう'];
  const H = { 1: 'ひゃく', 3: 'さんびゃく', 6: 'ろっぴゃく', 8: 'はっぴゃく' };
  const T = { 1: 'せん', 3: 'さんぜん', 8: 'はっせん' };
  if (n < 1 || n > 9999) throw new Error(`cannot read ${n}`);
  const [t, h, j, o] = [(n / 1000) | 0, ((n / 100) | 0) % 10, ((n / 10) | 0) % 10, n % 10];
  return [t ? T[t] || D[t] + 'せん' : '', h ? H[h] || D[h] + 'ひゃく' : '', (j ? (j > 1 ? D[j] : '') + 'じゅう' : '') + D[o]].filter(Boolean).join(' ');
}

export function readMenu() {
  const problems = [];
  const cards = [], sections = [], ids = new Set(), words = new Map();
  for (const f of files()) {
    let sec = null;
    for (const [i, l] of readFileSync(join(dir, f), 'utf8').split(/\r?\n/).entries()) {
      if (!l.trim()) continue;
      const at = `${f}:${i + 1}`;
      if (l.startsWith('#')) { sections.push((sec = { name: l.slice(1).trim(), from: cards.length + 1, to: 0 })); continue; }
      const p = l.split('|');
      const [id, word, kanaRaw, en, note] = p;
      if (p.length < 4 || p.length > 5 || !+id || !word || !en) { problems.push(`${at} malformed: ${l}`); continue; }
      const kana = kanaRaw || word;
      if (!KANA.test(kana)) problems.push(`${at} reading is not kana: ${word} ${kana}`);
      if (ids.has(+id)) problems.push(`${at} id ${id} used twice`);
      ids.add(+id);
      // okurigana and kana inside the word must show up in the reading, in order
      const re = new RegExp('^' + toHiragana(word).replace(/[^ぁ-ゖー]+/g, '.+') + '$');
      if (!re.test(toHiragana(kana))) problems.push(`${at} reading does not fit: ${word} ${kana}`);
      const key = `${word}|${kana}`;
      if (words.has(key)) problems.push(`${at} duplicate: ${word}`);
      const c = {
        id: MENU_ID + +id, lv: MENU_LV, no: cards.length + 1, word, kana, romaji: '', // filled in below, once the parts are known
        pos: sec.name, en, ex: null, src: null, ...(note ? { note } : {}),
      };
      words.set(key, c);
      cards.push(c);
      sec.to = cards.length;
    }
  }

  const byWord = new Map();
  for (const c of cards) if (!byWord.has(c.word)) byWord.set(c.word, c);
  const explicit = (s) => {
    const p = s.split('=');
    return p.length === 3 ? { w: p[0], r: p[1], m: p[2] } : { w: p[0], r: p[0], m: p[1] };
  };
  const glossary = new Map();
  const short = (m) => m.replace(/\s*\([^)]*\)/g, '').split(/[;:]/)[0].trim();
  let lines = 0;
  for (const [i, l] of readFileSync(join(dir, 'lines.txt'), 'utf8').split(/\r?\n/).entries()) {
    if (!l.trim() || l.startsWith('#')) continue;
    if (l.startsWith('@')) { const g = explicit(l.slice(1)); glossary.set(g.w, g); continue; }
    const [enRaw, text] = l.split('\t');
    if (!text) { problems.push(`lines.txt:${i + 1} malformed`); continue; }
    const tokens = [];
    for (const piece of text.split('|')) {
      for (const s of piece.includes('=') ? piece.split(/^([\s、。！？（）・]+)|([\s、。！？（）・]+)$/) : piece.split(PUNCT)) {
        if (!s) continue;
        let t;
        if (s.includes('=')) t = explicit(s);
        else if (new RegExp(`^${PUNCT.source}$`).test(s)) t = { w: s.replace(/\s+/g, '　'), r: '', m: '' };
        else if (/^\d+円$/.test(s)) {
          const spaced = readNumber(parseInt(s, 10)) + ' えん';
          t = { w: s, r: spaced.replace(/ /g, ''), m: s.replace('円', ' yen'), rm: toRomaji(spaced) };
        }
        else if (byWord.has(s)) { const c = byWord.get(s); t = { w: s, r: c.kana, m: c.en, id: c.id }; }
        else if (glossary.has(s)) t = { ...glossary.get(s) };
        else { problems.push(`lines.txt:${i + 1} unknown word: ${s}`); continue; }
        if (t.m && HAN.test(t.r)) problems.push(`lines.txt:${i + 1} no reading: ${t.w}`);
        t.rm ??= t.id ? '' : romajiOf(t.w, t.r); // a deck word gets its card's romaji below
        tokens.push(t);
      }
    }
    lines++;
    const en = enRaw.trim() || tokens.filter((t) => t.m).map((t) => short(t.m)).join(' · ');
    for (const t of tokens) {
      const c = t.id && cards.find((x) => x.id === t.id);
      if (!c || c.ex) continue;
      c.ex = { en, tokens: tokens.map(({ id, ...x }) => (id === c.id ? { ...x, t: 1 } : x)) };
    }
  }
  const pool = new Map();
  const add = (p) => { if (!pool.has(p.w[0])) pool.set(p.w[0], []); pool.get(p.w[0]).push(p); };
  const own = new Set(PIECES.map(([w, r]) => `${w}|${r}`));
  for (const [w, r, m] of PIECES) add({ w, r, m });
  for (const c of cards) {
    if ((HAN.test(c.word) || c.word.length > 1) && !own.has(`${c.word}|${c.kana}`)) add({ w: c.word, r: c.kana, m: c.en.replace(/\s*\([^)]*\)/g, '') });
  }
  for (const c of cards) {
    const parts = partsOf(c, pool);
    if (parts) c.parts = parts;
  }
  const romaji = new Map();
  for (const c of cards) { c.romaji = toRomaji(spaceMenu(c, words)); romaji.set(`${c.word}|${c.kana}`, c.romaji); }
  for (const c of cards) {
    for (const t of c.ex?.tokens ?? []) t.rm ||= romaji.get(`${t.w}|${t.r}`) ?? '';
    if (c.parts) c.parts = c.parts.map((p) => ({ ...p, rm: romaji.get(`${p.w}|${p.r}`) ?? romajiOf(p.w, p.r) }));
  }

  if (problems.length) throw new Error(`Menu deck:\n  ${problems.join('\n  ')}`);
  return { cards, sections, lines };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  if (process.argv.includes('--ids')) stampIds();
  const { cards, sections, lines } = readMenu();
  console.log(`${cards.length} words, ${sections.length} sections, ${lines} lines, ${cards.filter((c) => c.ex).length} with an example,`,
    `${cards.filter((c) => HAN.test(c.word)).length} with kanji,`, `${cards.filter((c) => c.parts).length} split into parts`);
}
