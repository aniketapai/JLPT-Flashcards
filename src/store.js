import { reactive, ref, watch } from 'vue';
import deck from '../data/deck.json';
import { speak, sentenceText } from './lib/text.js';
import { toHiragana, kanaToRomaji } from './lib/kana.js';
import { loaded as saved, save } from './db.js';

export const CARDS = deck.cards;
export const LEVELS = deck.levels.map((l) => l.lv); // easiest first: [5, 4, 3]
export const byId = new Map(CARDS.map((c) => [c.id, c]));

// Kanji cards. They get word / kana / romaji fields too, so lists and pickers can show any card the same way:
// word = the kanji, kana = its on and kun readings, key = the easiest vocabulary word that uses it.
const kunClean = (s) => s.replace(/[～〜]/g, '').replace(/・/g, '');
export const KANJI = deck.kanji.map((k) => {
  const readings = [toHiragana(k.on.replace(/[～〜]/g, '')), kunClean(k.kun)].filter(Boolean).join('、');
  return {
    ...k, word: k.k, kana: readings, romaji: kanaToRomaji(readings).replace(/、\s*/g, ', '), pos: 'kanji',
    key: k.vocab[0] ?? null,
  };
});
for (const k of KANJI) byId.set(k.id, k);
export const isKanjiCard = (c) => c?.type === 'kanji';

export const MODES = [['words', 'Words'], ['kanji', 'Kanji']];
const pools = {
  words: Object.fromEntries(LEVELS.map((lv) => [lv, CARDS.filter((c) => c.lv === lv)])),
  kanji: Object.fromEntries(LEVELS.map((lv) => [lv, KANJI.filter((c) => c.lv === lv)])),
};
export const levelSize = (lv, mode = 'words') => pools[mode][lv]?.length ?? 0;
/** Card ids of level [lv] (words or kanji), numbers [from]..[to] (1-based, inclusive). */
export const levelIds = (lv, from, to, mode = 'words') => (pools[mode][lv] || []).slice(from - 1, to).map((c) => c.id);
export const cardLabel = (c) => `N${c.lv}${isKanjiCard(c) ? ' kanji' : ''} #${c.no}`;
/** The vocabulary cards a kanji card is studied through (easiest first). */
export const kanjiWords = (k) => k.vocab.map((id) => byId.get(id)).filter(Boolean);

// ---------- persistence: see db.js (N3 card ids are unchanged from the N3-only page, so its progress still fits) ----------

export const settings = reactive({
  lv: 3, mode: 'words', dir: 'jp', from: 1, to: 20, shuffle: false, filter: 'all', furi: true, rom: true,
  sentKanji: true, // underline the kanji in example sentences by kanji level too (the card's word always is)
  ranges: {}, // range key (lv, or 'k' + lv for kanji) -> { from, to } remembered while another one is shown
  deck: null, // null = the level's range; otherwise a collection id
  ...saved.settings,
});
if (!LEVELS.includes(settings.lv)) settings.lv = 3;
if (!pools[settings.mode]) settings.mode = 'words';
export const stats = reactive(saved.stats || {}); // id -> { g, b, last }
export const collections = reactive(Array.isArray(saved.collections) ? saved.collections : []); // { id, name, ids, created }
export const state = reactive({
  session: saved.session || null, // { queue, dirs, total, good, bad, missed, seen, label }
  flipped: false,
  view: ['study', 'dict', 'cols'].includes(saved.view) ? saved.view : 'study',
  openCollection: saved.openCollection || null, // id of the collection shown in the Collections tab
});
export const history = ref([]); // snapshots for undo (session only, not persisted)
export const toast = reactive({ msg: '', show: false, action: null });

watch([settings, stats, collections, () => state.session, () => state.view, () => state.openCollection], () => {
  save({ settings, stats, collections, session: state.session, view: state.view, openCollection: state.openCollection });
}, { deep: true });

/** 'new' (never graded), 'good' (last graded Good) or 'bad' (last graded Bad). */
export const cardStatus = (id) => { const s = id != null && stats[id]; return !s ? 'new' : s.last === 'b' ? 'bad' : 'good'; };
export const STATUS_TEXT = { new: 'Not studied yet', good: 'Studied · last marked Good', bad: 'Studied · last marked Bad' };

// ---------- level / range / settings ----------
export const levelN = () => levelSize(settings.lv, settings.mode);
const rangeKey = (mode, lv) => (mode === 'kanji' ? 'k' + lv : String(lv));

export function setRange(from, to, which) {
  const N = levelN();
  from = Math.max(1, Math.min(N, Math.round(+from || 1)));
  to = Math.max(1, Math.min(N, Math.round(+to || 1)));
  if (from > to) { if (which === 'to') from = to; else to = from; }
  settings.from = from;
  settings.to = to;
}

/** Switch to level [lv] and/or mode ('words' | 'kanji'); each combination keeps its own range. */
export function setLevel(lv, mode = settings.mode) {
  if (!LEVELS.includes(lv) || !pools[mode]) return;
  if (lv === settings.lv && mode === settings.mode && !settings.deck) return;
  settings.ranges[rangeKey(settings.mode, settings.lv)] = { from: settings.from, to: settings.to };
  settings.lv = lv;
  settings.mode = mode;
  const r = settings.ranges[rangeKey(mode, lv)] || { from: 1, to: 20 };
  setRange(r.from, r.to);
  settings.deck = null;
  startSession();
}
export const setMode = (mode) => setLevel(settings.lv, mode);

const pickDir = () => (settings.dir === 'mix' ? (Math.random() < 0.5 ? 'jp' : 'en') : settings.dir);

export function setDir(d) {
  settings.dir = d;
  const s = state.session;
  if (s) {
    s.dirs = {};
    for (const id of s.queue) s.dirs[id] = pickDir();
  }
}

export function toggle(k) { settings[k] = !settings[k]; }

export function setDeck(collectionId) {
  settings.deck = collectionId && collectionById(collectionId) ? collectionId : null;
  startSession();
}

/** What "Start" drills, in words. */
export function deckLabel() {
  const c = settings.deck && collectionById(settings.deck);
  return c ? c.name : `N${settings.lv}${settings.mode === 'kanji' ? ' kanji' : ''} #${settings.from}–${settings.to}`;
}

// ---------- session ----------
function shuffle(a) {
  for (let i = a.length - 1; i > 0; i--) { const j = (Math.random() * (i + 1)) | 0; [a[i], a[j]] = [a[j], a[i]]; }
  return a;
}

/** Card ids that "Start" would put in a session with the current deck + filter. */
export function candidateIds() {
  const c = settings.deck && collectionById(settings.deck);
  const base = c
    ? c.ids.filter((id) => byId.has(id))
    : levelIds(settings.lv, settings.from, settings.to, settings.mode);
  return base.filter((id) => {
    const s = stats[id];
    if (settings.filter === 'missed') return s && s.last === 'b';
    if (settings.filter === 'new') return !s;
    return true;
  });
}

export function startSession(ids, label) {
  if (!Array.isArray(ids)) { ids = candidateIds(); label = deckLabel(); }
  if (settings.shuffle) ids = shuffle([...ids]);
  const dirs = {};
  ids.forEach((id) => (dirs[id] = pickDir()));
  state.session = { queue: ids, dirs, total: ids.length, good: 0, bad: 0, missed: [], seen: 0, label: label || deckLabel() };
  history.value = [];
  state.flipped = false;
}

export function flip() {
  if (!state.session || !state.session.queue.length) return;
  state.flipped = !state.flipped;
}

export function grade(ok) {
  const s = state.session;
  if (!s || !s.queue.length) return;
  // Good moves straight on, even unflipped; Bad on an unflipped card flips it first so you see the answer
  if (!ok && !state.flipped) return flip();
  const head = s.queue[0];
  history.value.push(JSON.stringify({ s, id: head, st: stats[head] ?? null }));
  if (history.value.length > 300) history.value.shift();
  const id = s.queue.shift();
  if (!stats[id]) stats[id] = { g: 0, b: 0 };
  const st = stats[id];
  s.seen++;
  if (ok) { s.good++; st.g++; st.last = 'g'; }
  else {
    s.bad++; st.b++; st.last = 'b';
    if (!s.missed.includes(id)) s.missed.push(id);
    // comes back after a few cards (or at the end if the queue is short)
    const pos = Math.min(s.queue.length, 4 + ((Math.random() * 4) | 0));
    s.queue.splice(pos, 0, id);
  }
  state.flipped = false;
}

export function undo() {
  if (!history.value.length) return;
  const h = JSON.parse(history.value.pop());
  state.session = h.s;
  if (h.st) stats[h.id] = h.st; else delete stats[h.id];
  state.flipped = false;
  flash('Undone');
}

export function practiceMissed() {
  const s = state.session;
  if (s && s.missed.length) startSession([...s.missed], `${s.label || deckLabel()} · missed`);
}

export function studyCard(id) {
  const c = byId.get(id);
  if (!c) return;
  state.view = 'study';
  startSession([id], cardLabel(c));
}

export const currentCard = () => {
  const s = state.session;
  return s && s.queue.length ? byId.get(s.queue[0]) : null;
};

export function speakCurrent(sentence) {
  let c = currentCard();
  if (isKanjiCard(c)) c = byId.get(c.key); // kanji are learnt through their word: say the word
  if (c) speak(sentence && c.ex ? sentenceText(c.ex) : c.word);
}

export function showView(v) { state.view = v; }

let flashT;
export function flash(msg, action = null) {
  toast.msg = msg;
  toast.action = action; // { label, fn }
  toast.show = true;
  clearTimeout(flashT);
  flashT = setTimeout(() => { toast.show = false; toast.action = null; }, action ? 5000 : 900);
}

// ---------- collections ----------
export const collectionById = (id) => collections.find((c) => c.id === id) || null;
export const inAnyCollection = (cardId) => collections.some((c) => c.ids.includes(cardId));

export function createCollection(name, ids = []) {
  const c = { id: Date.now().toString(36) + Math.random().toString(36).slice(2, 6), name: name.trim(), ids: [...new Set(ids)], created: Date.now() };
  collections.unshift(c);
  return collectionById(c.id); // the reactive copy
}

export function renameCollection(c, name) { if (name.trim()) c.name = name.trim(); }

export function deleteCollection(c) {
  const at = collections.indexOf(c);
  if (at < 0) return;
  collections.splice(at, 1);
  const wasDeck = settings.deck === c.id;
  if (wasDeck) settings.deck = null;
  if (state.openCollection === c.id) state.openCollection = null;
  flash(`Deleted “${c.name}”`, {
    label: 'Undo',
    fn: () => {
      collections.splice(Math.min(at, collections.length), 0, c);
      if (wasDeck) settings.deck = c.id;
    },
  });
}

export function setInCollection(c, cardId, on) {
  const i = c.ids.indexOf(cardId);
  if (on && i < 0) c.ids.push(cardId);
  else if (!on && i >= 0) c.ids.splice(i, 1);
}

export function addToCollection(c, ids) {
  let n = 0;
  for (const id of ids) if (byId.has(id) && !c.ids.includes(id)) { c.ids.push(id); n++; }
  return n;
}

export function removeFromCollection(c, cardId) {
  const at = c.ids.indexOf(cardId);
  if (at < 0) return;
  c.ids.splice(at, 1);
  const w = byId.get(cardId);
  flash(`Removed ${w ? w.word : 'word'}`, { label: 'Undo', fn: () => { if (!c.ids.includes(cardId)) c.ids.splice(at, 0, cardId); } });
}

export function moveInCollection(c, from, to) {
  if (from === to || from < 0 || to < 0 || from >= c.ids.length || to >= c.ids.length) return;
  const [id] = c.ids.splice(from, 1);
  c.ids.splice(to, 0, id);
}

/** Make [c] the study deck, start a session over it and go to Study. */
export function practiceCollection(c, filter = 'all') {
  settings.deck = c.id;
  settings.filter = filter;
  state.view = 'study';
  startSession();
}

/** How many of [ids] were last graded good / bad, or never studied. */
export function tally(ids) {
  let good = 0, bad = 0, fresh = 0;
  for (const id of ids) {
    const s = stats[id];
    if (!s) fresh++;
    else if (s.last === 'b') bad++;
    else good++;
  }
  return { good, bad, fresh };
}

// ---------- collection picker / name prompt (rendered once in App.vue) ----------
export const ui = reactive({
  pickerCard: null, // card whose collections are being edited
  ask: null, // { title, value, resolve }
});
export const openPicker = (card) => { if (card) ui.pickerCard = card; };
export const askName = (title = 'New collection', value = '') =>
  new Promise((resolve) => { ui.ask = { title, value, resolve }; });

// ---------- init ----------
if (settings.deck && !collectionById(settings.deck)) settings.deck = null;
if (state.openCollection && !collectionById(state.openCollection)) state.openCollection = null;
// a saved session may hold ids from an older deck
if (state.session && !(Array.isArray(state.session.queue) && state.session.queue.every((id) => byId.has(id)))) state.session = null;
setRange(settings.from, settings.to);
if (!state.session) startSession();
