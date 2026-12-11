// Kana <-> romaji helpers. Classic script: defines globalThis.Kana (browser + Node).
(function (g) {
const BASE = {
  あ: 'a', い: 'i', う: 'u', え: 'e', お: 'o',
  か: 'ka', き: 'ki', く: 'ku', け: 'ke', こ: 'ko', が: 'ga', ぎ: 'gi', ぐ: 'gu', げ: 'ge', ご: 'go',
  さ: 'sa', し: 'shi', す: 'su', せ: 'se', そ: 'so', ざ: 'za', じ: 'ji', ず: 'zu', ぜ: 'ze', ぞ: 'zo',
  た: 'ta', ち: 'chi', つ: 'tsu', て: 'te', と: 'to', だ: 'da', ぢ: 'ji', づ: 'zu', で: 'de', ど: 'do',
  な: 'na', に: 'ni', ぬ: 'nu', ね: 'ne', の: 'no',
  は: 'ha', ひ: 'hi', ふ: 'fu', へ: 'he', ほ: 'ho', ば: 'ba', び: 'bi', ぶ: 'bu', べ: 'be', ぼ: 'bo',
  ぱ: 'pa', ぴ: 'pi', ぷ: 'pu', ぺ: 'pe', ぽ: 'po',
  ま: 'ma', み: 'mi', む: 'mu', め: 'me', も: 'mo',
  や: 'ya', ゆ: 'yu', よ: 'yo',
  ら: 'ra', り: 'ri', る: 'ru', れ: 're', ろ: 'ro',
  わ: 'wa', ゐ: 'i', ゑ: 'e', を: 'o', ん: 'n', ゔ: 'vu',
  ぁ: 'a', ぃ: 'i', ぅ: 'u', ぇ: 'e', ぉ: 'o', ゃ: 'ya', ゅ: 'yu', ょ: 'yo', ゎ: 'wa',
};
const DIGRAPH = {
  きゃ: 'kya', きゅ: 'kyu', きょ: 'kyo', ぎゃ: 'gya', ぎゅ: 'gyu', ぎょ: 'gyo',
  しゃ: 'sha', しゅ: 'shu', しょ: 'sho', しぇ: 'she', じゃ: 'ja', じゅ: 'ju', じょ: 'jo', じぇ: 'je',
  ちゃ: 'cha', ちゅ: 'chu', ちょ: 'cho', ちぇ: 'che', ぢゃ: 'ja', ぢゅ: 'ju', ぢょ: 'jo',
  にゃ: 'nya', にゅ: 'nyu', にょ: 'nyo', ひゃ: 'hya', ひゅ: 'hyu', ひょ: 'hyo',
  びゃ: 'bya', びゅ: 'byu', びょ: 'byo', ぴゃ: 'pya', ぴゅ: 'pyu', ぴょ: 'pyo',
  みゃ: 'mya', みゅ: 'myu', みょ: 'myo', りゃ: 'rya', りゅ: 'ryu', りょ: 'ryo',
  ふぁ: 'fa', ふぃ: 'fi', ふぇ: 'fe', ふぉ: 'fo', てぃ: 'ti', でぃ: 'di', とぅ: 'tu', どぅ: 'du',
  うぃ: 'wi', うぇ: 'we', うぉ: 'wo', ゔぁ: 'va', ゔぃ: 'vi', ゔぇ: 've', ゔぉ: 'vo', いぇ: 'ye',
};

const toHiragana = (s) =>
  s.replace(/[ァ-ヶ]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0x60));

const PARTICLE = { は: 'wa', へ: 'e', を: 'o', では: 'dewa', には: 'niwa', とは: 'towa', へは: 'ewa', こんにちは: "konnichiwa", こんばんは: 'konbanwa' };

/** Convert kana to romaji. `particle` = treat a lone は/へ/を token as a particle. */
function kanaToRomaji(input, particle = false) {
  const s = toHiragana(input || '');
  if (particle && PARTICLE[s]) return PARTICLE[s];
  let out = '';
  for (let i = 0; i < s.length; i++) {
    const c = s[i], two = s.slice(i, i + 2);
    if (c === 'っ') {
      const next = DIGRAPH[s.slice(i + 1, i + 3)] || BASE[s[i + 1]];
      if (next && /^[a-z]/.test(next)) { out += next.startsWith('ch') ? 't' : next[0]; continue; }
      out += "'"; continue;
    }
    if (c === 'ー') { const m = out.match(/[aeiou]$/); out += m ? m[0] : '-'; continue; }
    if (DIGRAPH[two]) { out += DIGRAPH[two]; i++; continue; }
    if (c === 'ん' && /[あいうえおやゆよ]/.test(s[i + 1] || '')) { out += "n'"; continue; }
    out += BASE[c] ?? c;
  }
  return out;
}

// romaji -> hiragana (for searching). Accepts both Hepburn and kunrei spellings.
const R2K = {};
for (const [k, v] of Object.entries({ ...BASE, ...DIGRAPH })) if (!(v in R2K) && !/^[ぁぃぅぇぉゃゅょゎゐゑ]$/.test(k)) R2K[v] = k;
Object.assign(R2K, {
  si: 'し', ti: 'ち', tu: 'つ', hu: 'ふ', zi: 'じ', di: 'ぢ', du: 'づ', wo: 'を', o: 'お', e: 'え', ji: 'じ', zu: 'ず',
  sya: 'しゃ', syu: 'しゅ', syo: 'しょ', tya: 'ちゃ', tyu: 'ちゅ', tyo: 'ちょ', zya: 'じゃ', zyu: 'じゅ', zyo: 'じょ',
  jya: 'じゃ', jyu: 'じゅ', jyo: 'じょ', cya: 'ちゃ', cyu: 'ちゅ', cyo: 'ちょ', la: 'ら', li: 'り', lu: 'る', le: 'れ', lo: 'ろ',
  '-': 'ー', xtu: 'っ', ltu: 'っ', xya: 'ゃ', xyu: 'ゅ', xyo: 'ょ',
});
const LONG = { 'ā': 'aa', 'ī': 'ii', 'ū': 'uu', 'ē': 'ee', 'ō': 'ou', 'â': 'aa', 'î': 'ii', 'û': 'uu', 'ê': 'ee', 'ô': 'ou' };

function romajiToHiragana(input) {
  let s = input.toLowerCase().replace(/[āīūēōâîûêô]/g, (c) => LONG[c]);
  let out = '';
  let i = 0;
  while (i < s.length) {
    const c = s[i];
    if (!/[a-z'\-]/.test(c)) { out += c; i++; continue; }
    // sokuon: doubled consonant (not n)
    if (c === s[i + 1] && /[bcdfghjkmpqrstvwxyz]/.test(c)) { out += 'っ'; i++; continue; }
    if (c === 'n' && s[i + 1] === 'n' && !/[aeiouy]/.test(s[i + 2] || '')) { out += 'ん'; i += 2; continue; }
    if (c === 'n' && s[i + 1] === "'") { out += 'ん'; i += 2; continue; }
    if (c === 'n' && !/[aeiouy]/.test(s[i + 1] || '')) { out += 'ん'; i++; continue; }
    if (c === 't' && s[i + 1] === 'c' && s[i + 2] === 'h') { out += 'っ'; i++; continue; }
    let hit = false;
    for (let len = 3; len >= 1; len--) {
      const chunk = s.slice(i, i + len);
      if (R2K[chunk]) { out += R2K[chunk]; i += len; hit = true; break; }
    }
    if (hit) continue;
    if (c === 'n') { out += 'ん'; i++; continue; } // n before consonant / end
    out += c; i++;
  }
  return out;
}

const hasKanji = (s) => /[㐀-鿿豈-﫿々]/.test(s);
const isKana = (s) => /^[぀-ヿー・\s]+$/.test(s);

g.Kana = { kanaToRomaji, romajiToHiragana, toHiragana, hasKanji, isKana };
})(globalThis);
