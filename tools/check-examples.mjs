// Sanity checks for data/examples/<level>/*.txt against the deck word list.
// Usage: node tools/check-examples.mjs <level> <words.tsv>   (tsv: no, word, kana, ...)
import { readFileSync, readdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const [level, tsv] = process.argv.slice(2);
const words = {};
for (const l of readFileSync(tsv, 'utf8').split(/\r?\n/)) { const [no, w, k] = l.split('\t'); if (no) words[+no] = { w, k }; }
const kanji = /[\u4e00-\u9fff々]/;
const dir = join(root, 'data', 'examples', level);
const seen = new Set();
let bad = 0;
const warn = (f, n, m) => { bad++; console.log(`${f}:${n} ${m}`); };
for (const f of readdirSync(dir).filter((f) => f.endsWith('.txt')).sort()) {
  readFileSync(join(dir, f), 'utf8').split(/\r?\n/).forEach((line, i) => {
    if (!line.trim() || line.startsWith('#')) return;
    const cols = line.split('\t');
    if (cols.length !== 3) return warn(f, i + 1, 'needs 3 columns');
    const no = +cols[0];
    if (seen.has(no)) warn(f, i + 1, `duplicate ${no}`);
    seen.add(no);
    const toks = cols[2].split('|');
    const tg = toks.filter((t) => t.startsWith('*'));
    if (tg.length !== 1) warn(f, i + 1, `${no}: ${tg.length} targets`);
    for (const t of toks) {
      const p = t.replace(/^\*/, '').split('=');
      if (p.length > 3 || p.some((x) => x === '' && p.length > 1)) warn(f, i + 1, `${no}: bad token "${t}"`);
      if (kanji.test(p[0]) && (p.length !== 3 || kanji.test(p[1]))) warn(f, i + 1, `${no}: kanji token w/o reading "${t}"`);
      if (p.length === 1 && !/^[\s、。！？!?,.「」『』（）()・…〜~ー]+$/.test(p[0])) warn(f, i + 1, `${no}: token w/o meaning "${t}"`);
    }
    const w = words[no];
    if (!w) return warn(f, i + 1, `${no}: no such card`);
    if (tg[0]) {
      const p = tg[0].slice(1).split('=');
      const sw = p[0], sr = p.length === 3 ? p[1] : p[0];
      const core = w.w.replace(/[～〜]/g, '').replace(/[（(].*$/, '').trim();
      const head = [...core].find((c) => kanji.test(c)) || core.slice(0, 2);
      const kcore = w.k.split('、')[0].replace(/[～〜]/g, '').slice(0, 1);
      if (!sw.includes(head) && !sr.includes(kcore) && !sw.includes(core.slice(0, 1)))
        warn(f, i + 1, `${no}: target "${sw}" doesn't look like ${w.w}`);
    }
  });
}
const missing = Object.keys(words).filter((n) => !seen.has(+n));
console.log(`${level}: ${seen.size} lines, ${missing.length} cards without example, ${bad} problems`);
if (missing.length && missing.length < 40) console.log('missing:', missing.join(' '));
