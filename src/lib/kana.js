// js/kana.js is a classic script (also used by tools/build-deck.mjs) that defines globalThis.Kana.
import '../../js/kana.js';

export const { kanaToRomaji, romajiToHiragana, toHiragana, hasKanji, isKana } = globalThis.Kana;
