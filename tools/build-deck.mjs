// Build data/deck.json (+ data/deck.js for legacy.html) from the Anki .apkg decks and the authored example files.
// Usage: node tools/build-deck.mjs
//
// Levels and their sources are listed in LEVELS below. Example files live in data/examples/<level>/*.txt,
// one card per line, tab separated:
//   <card no> \t <English translation> \t <tokens>
// tokens are separated by "|", each token is  surface=reading=meaning  or  surface=meaning
// (reading omitted when the surface is already kana) or just  surface  (punctuation).
// Prefix the token that is the card's word with "*".
// Check a level's examples against its word list with tools/check-examples.mjs.
//
// Card ids are global and stable: N3 keeps 1..1893 (so saved progress carries over), N4 is 40000 + no,
// N5 is 50000 + no. Kanji cards are 100000 + level * 10000 + no (N5 kanji #1 = 150001).
//
// Kanji are studied through words: each kanji card lists the vocabulary cards that use it (easiest level
// first) and the example words from the kanji deck. A kanji that sits in two kanji decks counts as the
// easier level.
//
// The Menu deck (words for reading Japanese menus, ids 60000 + id) comes from data/menu/, see build-menu.mjs.
import { readFileSync, writeFileSync, mkdirSync, readdirSync, existsSync, rmSync } from 'node:fs';
import { inflateRawSync } from 'node:zlib';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { DatabaseSync } from 'node:sqlite';
await import('../js/kana.js');
const { kanaToRomaji } = globalThis.Kana;
const { romajiOf, unusedSpaces } = await import('./romaji.mjs');
const { readMenu, MENU_LV } = await import('./build-menu.mjs');

const root = join(dirname(fileURLToPath(import.meta.url)), '..');

const LEVELS = [
  { lv: 5, key: 'n5', name: 'JLPT N5', apkg: 'Pass_JLPT_N5_Vocabulary.apkg', idBase: 50000 },
  { lv: 4, key: 'n4', name: 'JLPT N4', apkg: 'Pass_JLPT_N4_Vocabulary (1).apkg', idBase: 40000 },
  {
    lv: 3, key: 'n3', name: 'JLPT N3', apkg: 'Pass_JLPT_N3_Vocabulary.apkg', idBase: 0,
    // Typos in the source deck's kana field (card number -> corrected kana)
    kanaFix: { 1790: 'ごうかくしゃ', 1811: 'ゴールをきめる', 1890: 'でんきじどうしゃ' },
  },
];

const KANJI = [
  { lv: 5, apkg: 'Pass_JLPT_N5_Kanji.apkg' },
  { lv: 4, apkg: 'Pass_JLPT_N4_Kanji.apkg' },
  { lv: 3, apkg: 'Pass_JLPT_N3_Kanji.apkg' },
];

// --- minimal zip reader (central directory) ---
function unzip(buf) {
  let eocd = buf.length - 22;
  while (eocd >= 0 && buf.readUInt32LE(eocd) !== 0x06054b50) eocd--;
  const count = buf.readUInt16LE(eocd + 10);
  let p = buf.readUInt32LE(eocd + 16);
  const files = {};
  for (let i = 0; i < count; i++) {
    const method = buf.readUInt16LE(p + 10);
    const csize = buf.readUInt32LE(p + 20);
    const nlen = buf.readUInt16LE(p + 28), elen = buf.readUInt16LE(p + 30), clen = buf.readUInt16LE(p + 32);
    const local = buf.readUInt32LE(p + 42);
    const name = buf.toString('utf8', p + 46, p + 46 + nlen);
    const start = local + 30 + buf.readUInt16LE(local + 26) + buf.readUInt16LE(local + 28);
    const data = buf.subarray(start, start + csize);
    files[name] = method === 8 ? inflateRawSync(data) : Buffer.from(data);
    p += 46 + nlen + elen + clen;
  }
  return files;
}

function readNotes(apkgPath, raw = false) {
  const files = unzip(readFileSync(apkgPath));
  const dbBuf = files['collection.anki21'] || files['collection.anki2'];
  if (!dbBuf) throw new Error(`No collection.anki2 in ${apkgPath}`);
  const tmp = join(tmpdir(), `deck-${process.pid}.anki2`);
  writeFileSync(tmp, dbBuf);
  const db = new DatabaseSync(tmp, { readOnly: true });
  const rows = db.prepare('select n.flds from notes n join cards c on c.nid = n.id order by c.due, n.id').all();
  db.close();
  rmSync(tmp, { force: true });
  return rows.map((r) => r.flds.split('\x1f').map(raw ? (x) => x : clean));
}

const clean = (s) => s.replace(/<[^>]+>/g, '').replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').trim();
const romaji = (kana) => kanaToRomaji(kana).replace(/、\s*/g, ', ').replace(/[～〜]/g, '~');
// "止める（とめる）" / "空く (あく)" -> "止める"; "そうです。" -> "そうです"
const cleanWord = (w) => w.replace(/\s*[（(][^）)]*[）)]\s*$/, '').replace(/。$/, '');

function readExamples(key) {
  const examples = {};
  const exDir = join(root, 'data', 'examples', key);
  if (!existsSync(exDir)) return examples;
  for (const f of readdirSync(exDir).filter((f) => f.endsWith('.txt')).sort()) {
    for (const [ln, line] of readFileSync(join(exDir, f), 'utf8').split(/\r?\n/).entries()) {
      if (!line.trim() || line.startsWith('#')) continue;
      const [no, en, toks] = line.split('\t');
      if (!toks) { console.warn(`${key}/${f}:${ln + 1} malformed`); continue; }
      const tokens = toks.split('|').map((t) => {
        const target = t.startsWith('*');
        const parts = (target ? t.slice(1) : t).split('=');
        const [w, a, b] = parts;
        const tok = parts.length === 3 ? { w, r: a, m: b } : parts.length === 2 ? { w, r: w, m: a } : { w, r: w, m: '' };
        tok.rm = tok.m ? romajiOf(tok.w, tok.r) : tok.r;
        if (target) tok.t = 1;
        return tok;
      });
      examples[+no] = { en: en.trim(), tokens };
    }
  }
  return examples;
}

const all = [];
const levels = [];
for (const L of LEVELS) {
  const notes = readNotes(join(root, L.apkg))
    // the N4 package carries its field names as a first note
    .filter((f) => !(f[0] === 'kanji' && f[2] === 'kana'));
  const examples = readExamples(L.key);
  const cards = notes.map((f, i) => {
    const no = i + 1;
    const [kanji, , kanaRaw, pos, english, ex1, , ex1en] = f;
    const kana = L.kanaFix?.[no] || kanaRaw;
    return {
      id: L.idBase + no,
      lv: L.lv,
      no,
      word: cleanWord(kanji),
      kana,
      romaji: romajiOf(cleanWord(kanji), kana.replace(/。$/, '')),
      pos,
      en: english,
      ex: examples[no] || null,
      src: ex1 ? { ja: ex1, en: ex1en } : null,
    };
  });
  const missing = cards.filter((c) => !c.ex).length;
  console.log(`${L.name}: ${cards.length} cards; ${cards.length - missing} with examples, ${missing} without.`);
  levels.push({ lv: L.lv, name: L.name, count: cards.length });
  all.push(...cards);
}

const menu = readMenu();
levels.push({ lv: MENU_LV, name: 'Menu', count: menu.cards.length, sections: menu.sections });
all.push(...menu.cards);
console.log(`Menu: ${menu.cards.length} cards in ${menu.sections.length} sections.`);

for (const k of unusedSpaces()) console.warn(`data/romaji-spaces.txt: nothing is read ${k}`);

// --- kanji ---
const kanji = [];
const kanjiLevel = {};
const isKanji = (ch) => /[一-鿿]/.test(ch);
for (const K of KANJI) {
  const notes = readNotes(join(root, K.apkg), true).filter((f) => f[0] !== 'kanji');
  notes.forEach((f, i) => {
    const [k, on, kun, meaning, examples] = f;
    const no = i + 1;
    if (!(k in kanjiLevel)) kanjiLevel[k] = K.lv;
    // the kanji deck's own example words: "両替 (りょうがえ) money exchange" or "一つ[ひとつ] one", one per <br>
    const deckEx = [];
    for (const line of examples.split(/<br\s*\/?>/i)) {
      const m = clean(line).match(/^(.+?)\s*[[(（]([^\])）]+)[\])）]\s*(.*)$/);
      if (m) deckEx.push({ w: m[1].trim(), r: m[2].trim(), m: m[3].trim() });
    }
    const inDeckEx = new Set(deckEx.map((e) => e.w));
    // vocabulary cards that use this kanji. The first one is the card's key word: easiest level first, then
    // words the kanji deck itself lists, then short words (two characters), then deck order.
    const shortness = (w) => Math.abs([...w.replace(/[～〜]/g, '')].length - 2);
    const vocab = all.filter((c) => c.word.includes(k))
      .sort((a, b) => b.lv - a.lv || inDeckEx.has(b.word) - inDeckEx.has(a.word) || shortness(a.word) - shortness(b.word) || a.no - b.no)
      .map((c) => c.id);
    const words = new Set(vocab.map((id) => all.find((c) => c.id === id).word));
    const ex = deckEx.filter((e) => !words.has(e.w)).map((e) => ({ ...e, rm: romaji(e.r) }));
    kanji.push({
      id: 100000 + K.lv * 10000 + no, type: 'kanji', lv: K.lv, no, k,
      on: clean(on), kun: clean(kun), en: clean(meaning), vocab, ex,
    });
  });
  console.log(`JLPT N${K.lv} kanji: ${notes.length}`);
}
const other = new Set();
for (const c of all) for (const ch of c.word) if (isKanji(ch) && !kanjiLevel[ch]) other.add(ch);
console.log(`${other.size} kanji in the vocabulary are in none of the kanji decks (shown as N2+).`);

mkdirSync(join(root, 'data'), { recursive: true });
writeFileSync(join(root, 'data', 'deck.json'), JSON.stringify({ name: 'JLPT Vocabulary', levels, cards: all, kanji, kanjiLevel }));
// legacy.html only knows the N3 deck
const n3 = all.filter((c) => c.lv === 3);
writeFileSync(join(root, 'data', 'deck.js'), `window.DECK = ${JSON.stringify({ name: 'JLPT N3 Vocabulary', cards: n3 })};\n`);
console.log(`${all.length} cards written to data/deck.json.`);
