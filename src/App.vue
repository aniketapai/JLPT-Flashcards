<script setup>
import { onBeforeUnmount, onMounted, ref } from 'vue';
import StudyView from './components/StudyView.vue';
import DictView from './components/DictView.vue';
import CollectionsView from './components/CollectionsView.vue';
import CollectionPicker from './components/CollectionPicker.vue';
import NameDialog from './components/NameDialog.vue';
import {
  LEVELS, MENU, lvName, MODES, settings, state, toast, ui,
  setLevel, setMode, setRange, setDir, startSession, grade, undo, flip, toggle, practiceMissed, speakCurrent, showView, flash,
  currentCard, openPicker, quickAdd,
} from './store.js';

const help = ref(null);
const openHelp = () => help.value.showModal();

function onKey(e) {
  if (help.value.open || ui.pickerCard || ui.ask) return; // a dialog handles its own keys
  if (e.ctrlKey || e.metaKey || e.altKey) {
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'z' && state.view === 'study') { e.preventDefault(); undo(); }
    return;
  }
  const typing = /^(INPUT|SELECT|TEXTAREA)$/.test(e.target.tagName) && e.target.type !== 'checkbox' && e.target.type !== 'range';
  if (e.key === 'Escape') {
    if (typing) e.target.blur();
    if (state.view !== 'study') showView('study');
    return;
  }
  if (typing) return;
  if (e.key === '/') { e.preventDefault(); showView('dict'); return; }
  if (e.key === '?') { openHelp(); return; }
  if (e.key === 'c') { showView('cols'); return; }
  if (state.view !== 'study') return;
  const k = e.key.length === 1 ? e.key.toLowerCase() : e.key;
  const act = {
    ' ': flip, Enter: flip, ArrowUp: flip, ArrowDown: flip,
    ArrowRight: () => grade(true), 2: () => grade(true), l: () => grade(true),
    ArrowLeft: () => grade(false), 1: () => grade(false), h: () => grade(false),
    z: undo, Backspace: undo,
    p: () => speakCurrent(e.shiftKey),
    f: () => toggle('furi'), r: () => toggle('rom'),
    u: () => { toggle('sentKanji'); flash(settings.sentKanji ? 'Kanji colours in sentences on' : 'Kanji colours in sentences off'); },
    k: () => setMode(settings.study === 'reading' ? 'meaning' : 'reading'),
    b: () => (e.shiftKey ? openPicker : quickAdd)(currentCard()),
    d: () => {
      if (settings.study === 'reading') { flash('Reading is always JP → EN'); return; }
      const o = ['jp', 'en', 'mix'];
      setDir(o[(o.indexOf(settings.dir) + 1) % 3]);
      flash({ jp: 'JP → EN', en: 'EN → JP', mix: 'Mixed' }[settings.dir]);
    },
    n: () => startSession(), m: practiceMissed,
    '[': () => setRange(settings.from - 1, settings.to, 'from'), ']': () => setRange(settings.from + 1, settings.to, 'from'),
    '{': () => setRange(settings.from, settings.to - 1, 'to'), '}': () => setRange(settings.from, settings.to + 1, 'to'),
    5: () => setLevel(5), 4: () => setLevel(4), 3: () => setLevel(3), 0: () => setLevel(MENU),
  }[k];
  if (act) {
    e.preventDefault();
    if (document.activeElement?.tagName === 'BUTTON') document.activeElement.blur();
    act();
  }
}

function runToastAction() {
  const a = toast.action;
  toast.show = false;
  toast.action = null;
  a?.fn();
}

const noVoice = () => flash('No Japanese voice found in this browser');
onMounted(() => { document.addEventListener('keydown', onKey); window.addEventListener('speech-unavailable', noVoice); });
onBeforeUnmount(() => { document.removeEventListener('keydown', onKey); window.removeEventListener('speech-unavailable', noVoice); });
</script>

<template>
  <header class="top">
    <div class="brand">JLPT <span>Flashcards</span></div>
    <div class="seg lv" title="Deck (5 / 4 / 3, 0 = Menu)">
      <button v-for="lv in LEVELS" :key="lv" :disabled="state.view !== 'study'" :class="{ on: settings.lv === lv && !settings.deck }" @click="setLevel(lv)">{{ lvName(lv) }}</button>
    </div>
    <div class="seg lv" title="Study the meaning of words or the reading of their kanji (K)">
      <button v-for="[m, label] in MODES" :key="m" :disabled="state.view !== 'study'" :class="{ on: settings.study === m }" @click="setMode(m)">{{ label }}</button>
    </div>
    <nav class="tabs" role="tablist">
      <button class="tab" :class="{ active: state.view === 'study' }" role="tab" @click="showView('study')">Study</button>
      <button class="tab" :class="{ active: state.view === 'dict' }" role="tab" @click="showView('dict')">Dictionary <kbd>/</kbd></button>
      <button class="tab" :class="{ active: state.view === 'cols' }" role="tab" @click="showView('cols')">Collections <kbd>C</kbd></button>
    </nav>
    <button class="ghost icon" title="Keyboard shortcuts (?)" @click="openHelp">?</button>
  </header>

  <StudyView v-show="state.view === 'study'" />
  <DictView v-show="state.view === 'dict'" />
  <CollectionsView v-show="state.view === 'cols'" />

  <CollectionPicker />
  <NameDialog />

  <dialog ref="help" class="help">
    <h3>Keyboard</h3>
    <table><tbody>
      <tr><td><kbd>Space</kbd> <kbd>Enter</kbd></td><td>Flip card</td></tr>
      <tr><td><kbd>→</kbd> / <kbd>←</kbd></td><td>Good / Bad (also 2 / 1, L / H)</td></tr>
      <tr><td><kbd>Z</kbd></td><td>Undo</td></tr>
      <tr><td><kbd>P</kbd></td><td>Pronounce (Shift: sentence)</td></tr>
      <tr><td><kbd>F</kbd> <kbd>R</kbd> <kbd>U</kbd></td><td>Furigana · romaji · kanji colours</td></tr>
      <tr><td><kbd>K</kbd> <kbd>D</kbd></td><td>Meaning/Reading · direction</td></tr>
      <tr><td><kbd>B</kbd></td><td>Add to / remove from the Reading or Meaning collection (Shift: choose)</td></tr>
      <tr><td><kbd>N</kbd> <kbd>M</kbd></td><td>New session · practise missed</td></tr>
      <tr><td><kbd>5</kbd> <kbd>4</kbd> <kbd>3</kbd> <kbd>0</kbd></td><td>Level · Menu deck</td></tr>
      <tr><td><kbd>[</kbd> <kbd>]</kbd></td><td>Range start (Shift: end)</td></tr>
      <tr><td><kbd>/</kbd> <kbd>C</kbd></td><td>Dictionary · Collections</td></tr>
      <tr><td><kbd>Esc</kbd></td><td>Back / close</td></tr>
    </tbody></table>
    <p class="muted">Kanji underline = deck level:
      <span class="kl kl5">N5</span> <span class="kl kl4">N4</span> <span class="kl kl3">N3</span> <span class="kl kl0">other</span></p>
    <form method="dialog"><button class="primary">Close</button></form>
  </dialog>

  <div class="toast" :class="{ on: toast.show }">
    <span>{{ toast.msg }}</span>
    <button v-if="toast.action" class="toast-act" @click="runToastAction">{{ toast.action.label }}</button>
  </div>
</template>

<style>
.toast {
  position: fixed; bottom: 24px; left: 50%; transform: translateX(-50%);
  background: var(--fg); color: var(--bg); padding: 6px 14px; border-radius: 20px;
  font-size: 13px; transition: opacity .3s; pointer-events: none; opacity: 0;
  display: flex; align-items: center; gap: 12px; z-index: 10;
}
.toast.on { opacity: 1; pointer-events: auto; }
.toast-act { background: none; border: 0; color: inherit; font-weight: 600; padding: 0; text-decoration: underline; }
</style>
