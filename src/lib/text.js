import EasySpeech from 'easy-speech';

import { toHiragana, hasKanji } from './kana.js';

// Furigana for a word: keeps leading/trailing kana outside the <rt>. Returns null when no ruby is needed.
export function rubyParts(w, r) {
  if (!r || !hasKanji(w)) return null;
  const hw = toHiragana(w), hr = toHiragana(r);
  let a = 0, b = 0;
  while (a < w.length - 1 && !hasKanji(w[a]) && hw[a] === hr[a]) a++;
  while (b < w.length - a - 1 && !hasKanji(w[w.length - 1 - b]) && hw[hw.length - 1 - b] === hr[hr.length - 1 - b]) b++;
  return { pre: w.slice(0, a), core: w.slice(a, w.length - b), rt: r.slice(a, r.length - b), post: w.slice(w.length - b) };
}

export const isPunct = (t) => !t.m && /^[\s、。！？!?,.「」『』（）()・…〜~ー]+$/.test(t.w);

export const sentenceRomaji = (ex) =>
  ex.tokens.filter((t) => !isPunct(t)).map((t) => t.rm).join(' ').replace(/ ([.,])/g, '$1') +
  (/[。！？]$/.test(ex.tokens.at(-1)?.w) ? '.' : '');

export const sentenceText = (ex) => ex.tokens.map((t) => t.w).join('');

// ---------- speech (easy-speech wraps the browser voices and smooths over their loading quirks) ----------
let ready = null; // Promise<SpeechSynthesisVoice | null>, made on first use
let voice = null;

/** Best Japanese voice: neural ones (Edge "Natural", Google) first, then any ja-JP voice. */
function pickVoice(voices) {
  const ja = voices.filter((v) => /^ja([-_]|$)/i.test(v.lang));
  const score = (v) =>
    (/natural|neural|online/i.test(v.name) ? 4 : 0) + (/google/i.test(v.name) ? 3 : 0) +
    (/nanami|kyoko|haruka|ayumi/i.test(v.name) ? 1 : 0) + (v.localService ? 0 : 1);
  return ja.sort((a, b) => score(b) - score(a))[0] || null;
}

function init() {
  if (!ready) {
    ready = EasySpeech.init({ maxTimeout: 5000, interval: 250, quiet: true })
      .then(() => (voice = pickVoice(EasySpeech.voices())))
      .catch(() => null);
  }
  return ready;
}
if (typeof window !== 'undefined') init(); // start loading voices early so the first press is instant

/** Says [text] in Japanese. Resolves false when there is no speech support or no Japanese voice. */
export async function speak(text) {
  text = (text || '').replace(/[～〜~]/g, '').trim();
  if (!text) return false;
  const v = await init();
  if (!v) { window.dispatchEvent(new Event('speech-unavailable')); return false; }
  EasySpeech.cancel();
  EasySpeech.speak({ text, voice: v, rate: 0.9, pitch: 1, volume: 1 }).catch(() => {});
  return true;
}
