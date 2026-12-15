<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import {
  LEVELS, lvName, byId, cardLabel, inAnyCollection, openPicker, settings, state, stats, readStats, canStudy, studyCard, kanjiById, kanjiWords, cardStatus, wordStatus, STATUS_TEXT,
} from '../store.js';
import { DICT, MAX_RESULTS, search } from '../lib/dict.js';
import { sentenceRomaji, sentenceText, speak } from '../lib/text.js';
import JaSentence from './JaSentence.vue';
import KanjiText from './KanjiText.vue';
import KanjiLegend from './KanjiLegend.vue';

const q = ref('');
const lv = ref(null); // level filter, null = all
const sel = ref(0);
const input = ref(null);
const list = ref(null);

const results = computed(() => search(q.value, { lv: lv.value }));
const count = computed(() => `${results.value.length}${results.value.length === MAX_RESULTS ? '+' : ''} / ${DICT.length}`);
const entry = computed(() => results.value[Math.min(sel.value, Math.max(0, results.value.length - 1))]);
// a kanji is only looked up here; words can be studied and collected
const entryCards = computed(() => (entry.value && !entry.value.kanji ? entry.value.cards.map((id) => byId.get(id)) : []));
const examples = computed(() => {
  const e = entry.value;
  if (!e) return [];
  // a kanji's examples are the sentences of the words it is used in
  const ids = e.kanji ? kanjiWords(kanjiById.get(e.card)).map((w) => w.id) : [...new Set([...e.cards, ...e.refs])];
  return ids.map((id) => byId.get(id)).filter((c) => c.ex).slice(0, 6);
});
const badge = (e) => (e.card ? cardLabel(byId.get(e.card) || kanjiById.get(e.card)) : 'sentence');
const kCard = computed(() => (entry.value?.kanji ? kanjiById.get(entry.value.card) : null));

// studied status of an entry: a word in two levels has two cards, and a miss on either one counts
function entryStatus(e) {
  if (e.kanji) return 'new';
  const st = e.cards.map(wordStatus);
  return st.includes('bad') ? 'bad' : st.includes('good') ? 'good' : 'new';
}
const MARK = { good: '✓', bad: '✗', new: '' };
const pillText = (id, mode) => {
  const s = (mode === 'reading' ? readStats : stats)[id];
  return s ? `${s.last === 'b' ? '✗ Missed last time' : '✓ Known'} · ${s.g} good / ${s.b} bad` : 'Not studied yet';
};

// a kanji on its own has many readings: say the easiest word that uses it instead
function sayEntry() {
  const k = kCard.value;
  speak(k ? (kanjiWords(k)[0]?.word ?? k.k) : entry.value.w);
}
function setLv(v) { lv.value = v; sel.value = 0; }
function select(i) {
  sel.value = i;
  nextTick(() => list.value?.querySelector('.sel')?.scrollIntoView({ block: 'nearest' }));
}
function onKeydown(e) {
  if (e.key === 'ArrowDown') { e.preventDefault(); select(Math.min(results.value.length - 1, sel.value + 1)); }
  if (e.key === 'ArrowUp') { e.preventDefault(); select(Math.max(0, sel.value - 1)); }
  if (e.key === 'Enter' && entry.value) sayEntry();
}

watch(() => state.view, (v) => {
  if (v === 'dict') nextTick(() => { input.value.focus(); input.value.select(); });
});
</script>

<template>
  <main class="view">
    <div class="search">
      <input ref="input" v-model="q" type="search" autocomplete="off"
        placeholder="Search kanji, kana, romaji or English…  (e.g. 事件, じけん, jiken, incident)"
        @input="sel = 0" @keydown="onKeydown" />
      <div class="seg" title="Level">
        <button :class="{ on: lv === null }" @click="setLv(null)">All</button>
        <button v-for="l in LEVELS" :key="l" :class="{ on: lv === l }" @click="setLv(l)">{{ lvName(l) }}</button>
      </div>
      <span class="muted">{{ count }}</span>
      <span class="st-legend muted" title="Your saved progress"><span><span class="dot good"></span>known</span><span><span class="dot bad"></span>missed</span></span>
    </div>
    <div class="dict-body">
      <ul ref="list" class="results">
        <li v-for="(e, i) in results" :key="e.w + '|' + e.r" :class="['st-' + entryStatus(e), { sel: e === entry }]"
          :title="e.card && !e.kanji ? STATUS_TEXT[entryStatus(e)] : ''" @click="select(i)">
          <span class="rw"><KanjiText :text="e.w" /></span>
          <span><span class="rm">{{ e.m }}</span><span class="rr">{{ e.r }} · {{ e.rm }}</span></span>
          <span class="src"><span v-if="MARK[entryStatus(e)]" class="st-mark">{{ MARK[entryStatus(e)] }}</span>{{ e.card && inAnyCollection(e.card) ? '★ ' : '' }}{{ badge(e) }}</span>
        </li>
        <li v-if="!results.length" class="muted empty">No matches{{ lv !== null ? ` in ${lvName(lv)}` : '' }}.</li>
      </ul>
      <aside class="entry"><template v-if="entry">
        <div class="w-row"><span class="w jp"><KanjiText :text="entry.w" /></span>
          <button class="say" title="Listen (Enter)" @click="sayEntry">🔊</button></div>
        <div v-if="kCard" class="onkun muted">
          <span v-if="kCard.on">on: <span class="jp">{{ kCard.on }}</span></span>
          <span v-if="kCard.kun">kun: <span class="jp">{{ kCard.kun }}</span></span>
        </div>
        <div v-else class="jp" style="font-size: 18px">{{ entry.r }} <span class="muted" style="font-size: 14px">{{ entry.rm }}</span></div>
        <div class="meaning">{{ entry.m }}</div>
        <span v-if="entry.pos" class="pos">{{ entry.pos }}</span>
        <p v-for="c in entryCards.filter((c) => c.note)" :key="'n' + c.id" class="note">{{ c.note }}</p>
        <KanjiLegend />
        <div v-for="c in entryCards" :key="c.id" class="entry-acts">
          <span class="lvl">{{ cardLabel(c) }}</span>
          <span class="st-pill" :class="'st-' + cardStatus(c.id, 'meaning')">Meaning: {{ pillText(c.id, 'meaning') }}</span>
          <span v-if="canStudy(c.id, 'reading')" class="st-pill" :class="'st-' + cardStatus(c.id, 'reading')">Reading: {{ pillText(c.id, 'reading') }}</span>
          <button class="small-btn" :class="{ on: inAnyCollection(c.id) }" @click="openPicker(c)">
            {{ inAnyCollection(c.id) ? '★' : '☆' }} Collection
          </button>
          <button class="small-btn" @click="studyCard(c.id)">Study →</button>
        </div>
        <div v-if="!entry.card" class="muted small" style="margin-top: 10px">
          Appears in example sentences{{ entry.lvs.length ? ` (${[...entry.lvs].sort((a, b) => b - a).map(lvName).join(', ')})` : '' }}.
        </div>
        <ul v-if="kCard" class="toks kwords dict-kwords">
          <li v-for="w in kanjiWords(kCard)" :key="w.id" :class="'st-' + wordStatus(w.id)" :title="STATUS_TEXT[wordStatus(w.id)]" @click="speak(w.word)">
            <span class="tok-w"><KanjiText :text="w.word" :mark="kCard.k" /></span>
            <span class="tok-r">{{ w.kana }} · {{ w.romaji }} <span class="lvtag">{{ lvName(w.lv) }}</span></span>
            <span class="tok-m">{{ w.en }}</span>
          </li>
          <li v-for="w in kCard.ex" :key="w.w" @click="speak(w.w)">
            <span class="tok-w"><KanjiText :text="w.w" :mark="kCard.k" /></span>
            <span class="tok-r">{{ w.r }} · {{ w.rm }}</span>
            <span class="tok-m">{{ w.m }}</span>
          </li>
        </ul>
        <div v-for="c in examples" :key="c.id" class="ex">
          <div class="ja"><JaSentence :ex="c.ex" :klv="settings.sentKanji" /></div>
          <div class="rom">{{ sentenceRomaji(c.ex) }} <button class="say small" title="Play sentence" @click="speak(sentenceText(c.ex))">🔊</button></div>
          <div class="tr">{{ c.ex.en }} <button class="link" @click="studyCard(c.id)">{{ c.word }} · {{ cardLabel(c) }}</button></div>
        </div>
      </template></aside>
    </div>
  </main>
</template>
