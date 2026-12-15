import { reactive, ref, watch } from 'vue';
import deck from '../data/deck.json';
import { speak, sentenceText } from './lib/text.js';
import { toHiragana, kanaToRomaji, hasKanji } from './lib/kana.js';
import { loaded as saved, save } from './db.js';

export const CARDS = deck.cards;
export const LEVELS = deck.levels.map((l) => l.lv); // easiest first: [5, 4, 3], then 0 = the Menu deck
export const MENU = 0; // words for reading Japanese menus: not a JLPT level, but used like one
export const lvName = (lv) => (lv === MENU ? 'Menu' : `N${lv}`);
/** Named parts of a level deck, { name, from, to } in card numbers (only the Menu deck has them). */
export const sectionsOf = (lv) => deck.levels.find((l) => l.lv === lv)?.sections ?? [];
export const byId = new Map(CARDS.map((c) => [c.id, c]));

// Kanji are not studied on their own, only looked up: the dictionary shows each one with its JLPT level.
// They get word / kana / romaji fields like a word card: word = the kanji, kana = its on and kun readings.
const kunClean = (s) => s.replace(/[～〜]/g, '').replace(/・/g, '');
export const KANJI = deck.kanji.map((k) => {
  const readings = [toHiragana(k.on.replace(/[～〜]/g, '')), kunClean(k.kun)].filter(Boolean).join('、');
  return { ...k, word: k.k, kana: readings, romaji: kanaToRomaji(readings).replace(/、\s*/g, ', '), pos: 'kanji' };
});
export const kanjiById = new Map(KANJI.map((k) => [k.id, k]));

// Two ways to study a word: its meaning (either direction), or the reading of its kanji (always from Japanese).
export const MODES = [['meaning', 'Meaning'], ['reading', 'Reading']];
/** Whether a word can be studied in [mode]: a word written in kana only has no kanji reading to practise. */
export const canStudy = (id, mode = settings.study) => {
  const c = byId.get(id);
  return !!c && (mode !== 'reading' || hasKanji(c.word) || (c.lv === MENU && c.kana !== c.word)); // あり〼 and 〆 need reading too
};

const pools = Object.fromEntries(LEVELS.map((lv) => [lv, CARDS.filter((c) => c.lv === lv)]));
export const levelSize = (lv) => pools[lv]?.length ?? 0;
/** Card ids of level [lv], numbers [from]..[to] (1-based, inclusive). */
export const levelIds = (lv, from, to) => (pools[lv] || []).slice(from - 1, to).map((c) => c.id);
export const cardLabel = (c) => `${lvName(c.lv)}${c.type === 'kanji' ? ' kanji' : ''} #${c.no}`;
/** The vocabulary cards that use a kanji (easiest first). */
export const kanjiWords = (k) => k.vocab.map((id) => byId.get(id)).filter(Boolean);

// ---------- persistence: see db.js (N3 card ids are unchanged from the N3-only page, so its progress still fits) ----------

export const settings = reactive({
  lv: 3, study: 'meaning', dir: 'jp', from: 1, to: 20, shuffle: false, filter: 'all', furi: true, rom: true,
  sentKanji: true, // underline the kanji in example sentences by kanji level too (the card's word always is)
  ranges: {}, // lv -> { from, to } remembered while another one is shown
  deck: null, // null = the level's range; otherwise a collection id
  ...saved.settings,
});
if (!LEVELS.includes(settings.lv)) settings.lv = 3;
if (!MODES.some(([m]) => m === settings.study)) settings.study = 'meaning';
delete settings.mode; // the old words / kanji switch
for (const k of Object.keys(settings.ranges)) if (k.startsWith('k')) delete settings.ranges[k];
// Meaning and reading are graded separately: knowing what a word means is not knowing how to read it.
export const stats = reactive(saved.stats || {}); // meaning: id -> { g, b, last }
export const readStats = reactive(saved.readStats || {}); // reading: same shape
const statsOf = (mode) => (mode === 'reading' ? readStats : stats);
export const collections = reactive(Array.isArray(saved.collections) ? saved.collections : []); // { id, name, kind, ids, created }
// kind = the study mode a collection is for: practising it asks for the meaning or the reading of its words
for (const c of collections) if (!MODES.some(([m]) => m === c.kind)) c.kind = 'meaning';
export const state = reactive({
  session: saved.session || null, // { queue, dirs, total, good, bad, missed, seen, label, src }
  parked: saved.parked || null, // { mode, session }: the other mode's session, picked up again on switching back
  flipped: false,
  view: ['study', 'dict', 'cols'].includes(saved.view) ? saved.view : 'study',
  openCollection: saved.openCollection || null, // id of the collection shown in the Collections tab
});
export const history = ref([]); // snapshots for undo (session only, not persisted)
export const toast = reactive({ msg: '', show: false, action: null });

watch([settings, stats, readStats, collections, () => state.session, () => state.parked, () => state.view, () => state.openCollection], () => {
  save({ settings, stats, readStats, collections, session: state.session, parked: state.parked, view: state.view, openCollection: state.openCollection });
}, { deep: true });

/** 'new' (never graded), 'good' (last graded Good) or 'bad' (last graded Bad), in the given study mode. */
export const cardStatus = (id, mode = settings.study) => { const s = id != null && statsOf(mode)[id]; return !s ? 'new' : s.last === 'b' ? 'bad' : 'good'; };
/** Meaning and reading together: a miss on either one counts. */
export const wordStatus = (id) => {
  const st = [cardStatus(id, 'meaning'), cardStatus(id, 'reading')];
  return st.includes('bad') ? 'bad' : st.includes('good') ? 'good' : 'new';
};
export const STATUS_TEXT = { new: 'Not studied yet', good: 'Studied · last marked Good', bad: 'Studied · last marked Bad' };

// ---------- level / range / settings ----------
export const levelN = () => levelSize(settings.lv);

export function setRange(from, to, which) {
  const N = levelN();
  from = Math.max(1, Math.min(N, Math.round(+from || 1)));
  to = Math.max(1, Math.min(N, Math.round(+to || 1)));
  if (from > to) { if (which === 'to') from = to; else to = from; }
  settings.from = from;
  settings.to = to;
}

/** Switch to level [lv]; each level keeps its own range. */
export function setLevel(lv) {
  if (!LEVELS.includes(lv) || (lv === settings.lv && !settings.deck)) return;
  settings.ranges[settings.lv] = { from: settings.from, to: settings.to };
  settings.lv = lv;
  const r = settings.ranges[lv] || { from: 1, to: 20 };
  setRange(r.from, r.to);
  settings.deck = null;
  startSession();
}

// change mode without starting anything; the session left behind is kept for later
function switchStudy(mode) {
  if (mode === settings.study) return;
  state.parked = { mode: settings.study, session: state.session };
  settings.study = mode;
}

/** Switch between studying meanings and readings of the level's words, resuming where that mode was left. */
export function setMode(mode) {
  if (mode === settings.study || !MODES.some(([m]) => m === mode)) return;
  const back = state.parked?.mode === mode ? state.parked.session : null;
  switchStudy(mode);
  settings.deck = null; // a collection belongs to one mode
  if (back?.queue.length && back.src === sourceKey()) {
    state.session = back;
    history.value = [];
    state.flipped = false;
  } else startSession();
}

const pickDir = () => (settings.study === 'reading' ? 'jp' : settings.dir === 'mix' ? (Math.random() < 0.5 ? 'jp' : 'en') : settings.dir);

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
  const c = collectionId && collectionById(collectionId);
  settings.deck = c ? c.id : null;
  if (c) switchStudy(c.kind);
  startSession();
}

/** What "Start" drills, in words. */
export function deckLabel() {
  const c = settings.deck && collectionById(settings.deck);
  return c ? c.name : `${lvName(settings.lv)} #${settings.from}–${settings.to}`;
}
// what "Start" drills, as a key: a parked session is only resumed while the same thing is selected
const sourceKey = () => `${settings.deck || `${settings.lv}:${settings.from}-${settings.to}`}|${settings.filter}`;

// ---------- session ----------
function shuffle(a) {
  for (let i = a.length - 1; i > 0; i--) { const j = (Math.random() * (i + 1)) | 0; [a[i], a[j]] = [a[j], a[i]]; }
  return a;
}

/** Card ids that "Start" would put in a session with the current deck + filter. */
export function candidateIds() {
  const c = settings.deck && collectionById(settings.deck);
  const base = c
    ? c.ids
    : levelIds(settings.lv, settings.from, settings.to);
  return base.filter((id) => {
    if (!canStudy(id)) return false;
    const s = statsOf(settings.study)[id];
    if (settings.filter === 'missed') return s && s.last === 'b';
    if (settings.filter === 'new') return !s;
    return true;
  });
}

export function startSession(ids, label) {
  let src = null;
  if (!Array.isArray(ids)) { ids = candidateIds(); label = deckLabel(); src = sourceKey(); }
  if (settings.shuffle) ids = shuffle([...ids]);
  const dirs = {};
  ids.forEach((id) => (dirs[id] = pickDir()));
  state.session = { queue: ids, dirs, total: ids.length, good: 0, bad: 0, missed: [], seen: 0, label: label || deckLabel(), src };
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
  const stats = statsOf(settings.study);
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
  const stats = statsOf(settings.study); // history is cleared when the mode changes
  if (h.st) stats[h.id] = h.st; else delete stats[h.id];
  state.flipped = false;
  flash('Undone');
}

export function practiceMissed() {
  const s = state.session;
  if (s && s.missed.length) startSession([...s.missed], `${s.label || deckLabel()} · missed`);
}

export function studyCard(id, mode = settings.study) {
  const c = byId.get(id);
  if (!c) return;
  state.view = 'study';
  switchStudy(canStudy(id, mode) ? mode : 'meaning');
  if (settings.study !== mode) { flash('Written in kana only: studying its meaning'); }
  startSession([id], cardLabel(c));
}

export const currentCard = () => {
  const s = state.session;
  return s && s.queue.length ? byId.get(s.queue[0]) : null;
};

export function speakCurrent(sentence) {
  const c = currentCard();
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

export function createCollection(name, ids = [], kind = settings.study) {
  const c = { id: Date.now().toString(36) + Math.random().toString(36).slice(2, 6), name: name.trim(), kind, ids: [...new Set(ids)], created: Date.now() };
  collections.unshift(c);
  return collectionById(c.id); // the reactive copy
}

/** The collection ☆ adds to in [mode]: the oldest one of that kind. */
export const quickCollection = (mode = settings.study) =>
  collections.filter((c) => c.kind === mode).sort((a, b) => (a.created || 0) - (b.created || 0))[0] || null;

/** Put the card being studied into the current mode's collection (made on first use), or take it out again. */
export function quickAdd(card) {
  if (!card) return;
  const c = quickCollection();
  if (c?.ids.includes(card.id)) { removeFromCollection(c, card.id); return; }
  const to = c || createCollection(settings.study === 'reading' ? 'Reading words' : 'Meaning words');
  to.ids.push(card.id);
  flash(`Added ${card.word} to “${to.name}”`, { label: 'Other…', fn: () => openPicker(card) });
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
      if (wasDeck && settings.study === c.kind) settings.deck = c.id;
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

/** Make [c] the study deck in the mode it is for, start a session over it and go to Study. */
export function practiceCollection(c, filter = 'all') {
  switchStudy(c.kind);
  settings.deck = c.id;
  settings.filter = filter;
  state.view = 'study';
  startSession();
}

/** How many of [ids] were last graded good / bad, or never studied, in [mode]. kana = not studied in it. */
export function tally(ids, mode = settings.study) {
  let good = 0, bad = 0, fresh = 0, kana = 0;
  for (const id of ids) {
    const s = statsOf(mode)[id];
    if (!canStudy(id, mode)) kana++;
    else if (!s) fresh++;
    else if (s.last === 'b') bad++;
    else good++;
  }
  return { good, bad, fresh, kana, total: good + bad + fresh };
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
// collections made when kanji had their own cards: each kanji becomes the word its card was studied through
for (const c of collections) {
  if (c.ids.some((id) => kanjiById.has(id))) {
    c.ids = [...new Set(c.ids.map((id) => (kanjiById.has(id) ? kanjiById.get(id).vocab[0] : id)).filter((id) => id != null))];
  }
}
if (settings.deck && collectionById(settings.deck)?.kind !== settings.study) settings.deck = null;
if (state.openCollection && !collectionById(state.openCollection)) state.openCollection = null;
// a saved session may hold ids from an older deck
const usable = (s) => !!s && [s.queue, s.missed].every((a) => Array.isArray(a) && a.every((id) => byId.has(id)));
if (!usable(state.session)) state.session = null;
if (!usable(state.parked?.session)) state.parked = null;
setRange(settings.from, settings.to);
if (state.session && state.session.src === undefined) state.session.src = state.session.label === deckLabel() ? sourceKey() : null;
if (!state.session) startSession();
