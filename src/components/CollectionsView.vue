<script setup>
import { computed, reactive, ref, watch } from 'vue';
import {
  LEVELS, lvName, byId, MODES, collections, state,
  settings, setMode, askName, cardLabel, collectionById, createCollection, deleteCollection, renameCollection, addToCollection,
  removeFromCollection, moveInCollection, practiceCollection, tally, studyCard, levelSize, levelIds, flash, cardStatus, STATUS_TEXT,
} from '../store.js';
import { search } from '../lib/dict.js';
import { speak } from '../lib/text.js';
import KanjiText from './KanjiText.vue';

const open = computed(() => (state.openCollection ? collectionById(state.openCollection) : null));
const words = computed(() => (open.value ? open.value.ids.map((id) => byId.get(id)).filter(Boolean) : []));

const pct = (t, k, n) => (n ? (t[k] / n) * 100 + '%' : '0');
const status = (id) => cardStatus(id, open.value?.kind);

async function newCollection() {
  const name = await askName();
  if (!name) return;
  state.openCollection = createCollection(name).id;
}
function setKind(c, kind) {
  c.kind = kind;
  if (settings.deck === c.id && settings.study !== kind) setMode(kind); // it was being studied the other way
}
async function rename(c) {
  const name = await askName('Rename collection', c.name);
  if (name) renameCollection(c, name);
}

// ---------- add words: search ----------
const q = ref('');
const qLv = ref(null);
const picked = ref(new Set());
const found = computed(() => search(q.value, { lv: qLv.value, cardsOnly: true, limit: 120 })
  .map((e) => byId.get(e.cards.find((id) => byId.get(id).lv === qLv.value) ?? e.card)));
function togglePick(id) {
  const s = new Set(picked.value);
  s.has(id) ? s.delete(id) : s.add(id);
  picked.value = s;
}
function addPicked() {
  const n = addToCollection(open.value, picked.value);
  picked.value = new Set();
  flash(`Added ${n} word${n === 1 ? '' : 's'}`);
}

// ---------- add words: range ----------
const range = reactive({ lv: 5, from: 1, to: 20 });
const rangeMax = computed(() => levelSize(range.lv));
function addRange() {
  const a = Math.max(1, Math.min(rangeMax.value, +range.from || 1));
  const b = Math.max(1, Math.min(rangeMax.value, +range.to || a));
  const [lo, hi] = a <= b ? [a, b] : [b, a];
  const n = addToCollection(open.value, levelIds(range.lv, lo, hi));
  flash(n ? `Added ${n} card${n === 1 ? '' : 's'} from ${lvName(range.lv)} #${lo}–${hi}` : 'Those cards are already in the collection');
}

watch(() => state.openCollection, () => { q.value = ''; picked.value = new Set(); });

// ---------- drag to reorder ----------
const drag = reactive({ from: -1, over: -1 });
function onDrop(i) {
  if (drag.from >= 0) moveInCollection(open.value, drag.from, i);
  drag.from = drag.over = -1;
}
</script>

<template>
  <main class="view cols">
    <!-- list of collections -->
    <template v-if="!open">
      <div class="cols-head">
        <h2>Collections</h2>
        <button class="primary" @click="newCollection">+ New collection</button>
      </div>
      <div v-if="!collections.length" class="cols-empty">
        <div class="big-icon">☆</div>
        <p>Name a collection, then add words from the Dictionary, a search or a card range.
          ☆ on a card (<kbd>B</kbd>) adds it to your Reading or Meaning collection, whichever you are studying. Practise it on its own, or drill only the words you missed.</p>
        <button class="primary" @click="newCollection">Make your first collection</button>
      </div>
      <div class="col-grid">
        <article v-for="c in collections" :key="c.id" class="col-card" @click="state.openCollection = c.id">
          <div class="col-title"><b class="ellipsis">{{ c.name }}</b><span class="muted small">{{ c.kind === 'reading' ? 'Reading' : 'Meaning' }} · {{ c.ids.length }} word{{ c.ids.length === 1 ? '' : 's' }}</span></div>
          <div class="col-words jp ellipsis">{{ c.ids.slice(0, 12).map((id) => byId.get(id)?.word).filter(Boolean).join('、') || '—' }}</div>
          <template v-for="t in [tally(c.ids, c.kind)]" :key="'t'">
            <div class="tally">
              <span class="good" :style="{ width: pct(t, 'good', c.ids.length) }"></span>
              <span class="bad" :style="{ width: pct(t, 'bad', c.ids.length) }"></span>
            </div>
            <div class="tally-legend muted small">
              <span><span class="dot good"></span>{{ t.good }} known</span>
              <span><span class="dot bad"></span>{{ t.bad }} missed</span>
              <span>{{ t.fresh }} new</span>
              <span v-if="t.kana" title="Written in kana only, so there is no kanji reading to practise">{{ t.kana }} kana only</span>
            </div>
            <div class="col-btns">
              <button class="primary" :disabled="!t.total" @click.stop="practiceCollection(c)">Practise {{ c.kind }}</button>
              <button :disabled="!t.bad" @click.stop="practiceCollection(c, 'missed')">Missed ({{ t.bad }})</button>
            </div>
          </template>
        </article>
      </div>
    </template>

    <!-- one collection -->
    <template v-else>
      <button class="link back-link" @click="state.openCollection = null">← All collections</button>
      <div class="cols-head">
        <h2 class="ellipsis">{{ open.name }}</h2>
        <div class="seg" title="What this collection practises">
          <button v-for="[m, label] in MODES" :key="m" :class="{ on: open.kind === m }" @click="setKind(open, m)">{{ label }}</button>
        </div>
        <button class="ghost" @click="rename(open)">Rename</button>
        <button class="ghost danger" @click="deleteCollection(open)">Delete</button>
        <span class="grow"></span>
        <template v-for="t in [tally(open.ids, open.kind)]" :key="'t'">
          <button :disabled="!t.bad" @click="practiceCollection(open, 'missed')">Missed ({{ t.bad }})</button>
          <button class="primary" :disabled="!t.total" @click="practiceCollection(open)">Practise {{ open.kind }} ({{ t.total }})</button>
        </template>
      </div>

      <div class="col-detail">
        <section>
          <h4>Words <span class="muted">({{ words.length }}) · drag to reorder</span></h4>
          <p v-if="!words.length" class="muted small">No words yet. Search or pick a range on the right.</p>
          <ul class="col-list">
            <li v-for="(c, i) in words" :key="c.id" draggable="true"
              :class="{ over: drag.over === i && drag.from !== i, dragging: drag.from === i }"
              @dragstart="drag.from = i" @dragend="drag.from = drag.over = -1"
              @dragover.prevent="drag.over = i" @drop.prevent="onDrop(i)">
              <span class="handle" title="Drag to reorder">⋮⋮</span>
              <span class="dot" :class="status(c.id)" :title="{ new: 'Not studied yet', good: 'Last marked good', bad: 'Last marked bad' }[status(c.id)]"></span>
              <span class="cw jp"><KanjiText :text="c.word" /></span>
              <span class="cm"><span class="ellipsis">{{ c.en }}</span><span class="rr">{{ c.kana }} · {{ cardLabel(c) }}</span></span>
              <span class="row-btns">
                <button class="small-btn" title="Pronounce" @click="speak(c.word)">🔊</button>
                <button class="small-btn" title="Study this card" @click="studyCard(c.id, open.kind)">Study</button>
                <button class="small-btn" title="Remove from collection" @click="removeFromCollection(open, c.id)">✕</button>
              </span>
            </li>
          </ul>
        </section>

        <aside class="add-words">
          <h4>Add words</h4>
          <div class="add-search">
            <input v-model="q" type="search" autocomplete="off" placeholder="Search kanji, kana, romaji or English" />
            <div class="seg">
              <button :class="{ on: qLv === null }" @click="qLv = null">All</button>
              <button v-for="l in LEVELS" :key="l" :class="{ on: qLv === l }" @click="qLv = l">{{ lvName(l) }}</button>
            </div>
          </div>
          <ul class="pick-results">
            <li v-for="c in found" :key="c.id" :class="['st-' + status(c.id), { in: open.ids.includes(c.id) }]" :title="STATUS_TEXT[status(c.id)]">
              <label class="chk">
                <input type="checkbox" :disabled="open.ids.includes(c.id)" :checked="open.ids.includes(c.id) || picked.has(c.id)"
                  @change="togglePick(c.id)" />
                <span class="cw jp"><KanjiText :text="c.word" /></span>
                <span class="cm"><span class="ellipsis">{{ open.ids.includes(c.id) ? 'Already in this collection' : c.en }}</span><span class="rr">{{ c.kana }}</span></span>
                <span class="src"><span v-if="status(c.id) !== 'new'" class="st-mark">{{ status(c.id) === 'good' ? '✓' : '✗' }}</span>{{ cardLabel(c) }}</span>
              </label>
            </li>
          </ul>
          <button class="primary wide" :disabled="!picked.size" @click="addPicked">
            {{ picked.size ? `Add ${picked.size} word${picked.size === 1 ? '' : 's'}` : 'Tick words to add' }}
          </button>

          <h4 style="margin-top: 22px">Add a range of cards</h4>
          <div class="add-range">
            <select v-model="range.lv">
              <option v-for="l in LEVELS" :key="l" :value="l">{{ lvName(l) }} words</option>
            </select>
            <span class="muted">#</span>
            <input v-model.number="range.from" type="number" min="1" :max="rangeMax" />
            <span class="muted">to</span>
            <input v-model.number="range.to" type="number" min="1" :max="rangeMax" @keydown.enter="addRange" />
            <button @click="addRange">Add</button>
          </div>
          <p class="muted small">{{ lvName(range.lv) }} has {{ rangeMax }} cards, in the same order as the Study range.</p>
        </aside>
      </div>
    </template>
  </main>
</template>
