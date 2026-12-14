<script setup>
import { computed, ref, watch } from 'vue';
import {
  byId, settings, state, history, collections,
  levelN, setRange, setDir, setDeck, startSession, grade, undo, flip, toggle, practiceMissed, speakCurrent,
  cardLabel, collectionById, inAnyCollection, openPicker, askName, createCollection, flash, showView,
  isKanjiCard, kanjiWords, cardStatus, STATUS_TEXT,
} from '../store.js';
import { isPunct, sentenceRomaji, speak } from '../lib/text.js';
import JaSentence from './JaSentence.vue';
import KanjiText from './KanjiText.vue';
import KanjiLegend from './KanjiLegend.vue';

const DIRS = [['jp', 'JP → EN'], ['en', 'EN → JP'], ['mix', 'Mixed']];

// ---------- range ----------
const N = computed(() => levelN());
const pct = (v) => ((v - 1) / Math.max(1, N.value - 1)) * 100;
const fillStyle = computed(() => ({ left: pct(settings.from) + '%', width: pct(settings.to) - pct(settings.from) + '%' }));
// whichever thumb is at the far right must stay grabbable
const fromZ = computed(() => (settings.from > N.value - 10 ? 3 : 2));

function onRange(e, which) {
  if (which === 'from') setRange(e.target.value, settings.to, 'from');
  else setRange(settings.from, e.target.value, 'to');
  e.target.value = settings[which]; // keep the DOM in step when the value got clamped
}
function onNumEnter(e) { e.target.blur(); startSession(); }

let wheelT;
function onWheel(e) {
  const rect = e.currentTarget.getBoundingClientRect();
  const at = 1 + ((e.clientX - rect.left) / rect.width) * (N.value - 1);
  const step = (e.deltaY > 0 ? -1 : 1) * (e.shiftKey ? 10 : 1);
  if (Math.abs(at - settings.from) <= Math.abs(at - settings.to)) setRange(settings.from + step, settings.to, 'from');
  else setRange(settings.from, settings.to + step, 'to');
  clearTimeout(wheelT);
  wheelT = setTimeout(() => startSession(), 600);
}

// ---------- deck: level range or a collection ----------
const col = computed(() => (settings.deck ? collectionById(settings.deck) : null));
function openCollection() {
  state.openCollection = col.value.id;
  showView('cols');
}

// ---------- session / card ----------
const s = computed(() => state.session);
const left = computed(() => (s.value ? s.value.queue.length : 0));
const barWidth = computed(() => {
  const x = s.value;
  return x && x.total ? ((x.total - new Set(x.queue).size) / x.total) * 100 + '%' : '0';
});
const card = computed(() => (left.value ? byId.get(s.value.queue[0]) : null));
const dir = computed(() => (card.value ? s.value.dirs[card.value.id] || settings.dir : settings.dir));
const mode = computed(() => (!s.value || !s.value.total ? 'empty' : !left.value ? 'done' : state.flipped ? 'back' : 'front'));
// a new key remounts the card, which replays its fade-in
const cardKey = computed(() => `${mode.value}:${card.value?.id ?? ''}:${dir.value}:${s.value?.seen ?? 0}`);
const saved = computed(() => !!card.value && inAnyCollection(card.value.id));

const hover = ref(-1);
watch(cardKey, () => (hover.value = -1));

// kanji cards are studied through words: the key word (easiest one) on the front, all of them on the back
const isK = computed(() => isKanjiCard(card.value));
const kWords = computed(() => (isK.value ? kanjiWords(card.value) : []));
const keyWord = computed(() => kWords.value[0] || null);
// example sentence on a kanji card: the first of its words that has one
const kSentence = computed(() => kWords.value.find((w) => w.ex) || null);
// the words column stays up on both sides of a card so the card doesn't change width when flipped
const showCol = computed(() => mode.value === 'front' || mode.value === 'back');

function onCardClick() { if (mode.value === 'front') flip(); }

async function saveMissed() {
  const name = await askName('Save missed words', `Missed · ${s.value.label || ''}`.trim());
  if (!name) return;
  const c = createCollection(name, s.value.missed);
  flash(`Saved ${c.ids.length} word${c.ids.length === 1 ? '' : 's'} to “${c.name}”`);
}
</script>

<template>
  <main class="view">
    <section class="controls">
      <div class="seg" title="Direction (D)">
        <button v-for="[d, label] in DIRS" :key="d" :class="{ on: settings.dir === d }" @click="setDir(d)">{{ label }}</button>
      </div>

      <div v-if="col" class="range deck-col">
        <div class="range-head">
          <span class="bm on">★</span>
          <b class="grow ellipsis">{{ col.name }}</b>
          <span class="muted">· {{ col.ids.length }} word{{ col.ids.length === 1 ? '' : 's' }}</span>
        </div>
        <div class="deck-links">
          <button class="link" @click="openCollection">Edit collection</button>
          <button class="link" @click="setDeck(null)">Back to N{{ settings.lv }} {{ settings.mode === 'kanji' ? 'kanji' : 'words' }}</button>
        </div>
      </div>
      <div v-else class="range">
        <div class="range-head">
          <span>N{{ settings.lv }} {{ settings.mode === 'kanji' ? 'kanji' : 'cards' }}</span>
          <input type="number" min="1" :max="N" :value="settings.from"
            @change="onRange($event, 'from')" @keydown.enter="onNumEnter" />
          <span class="muted">to</span>
          <input type="number" min="1" :max="N" :value="settings.to"
            @change="onRange($event, 'to')" @keydown.enter="onNumEnter" />
          <span class="muted">· {{ settings.to - settings.from + 1 }} of {{ N }}</span>
        </div>
        <div class="dual" @wheel.prevent="onWheel">
          <div class="dual-track"><div class="dual-fill" :style="fillStyle"></div></div>
          <input type="range" min="1" :max="N" step="1" aria-label="From card" :value="settings.from" :style="{ zIndex: fromZ }"
            @input="onRange($event, 'from')" @change="startSession()" />
          <input type="range" min="1" :max="N" step="1" aria-label="To card" :value="settings.to"
            @input="onRange($event, 'to')" @change="startSession()" />
        </div>
      </div>

      <div class="opts">
        <select title="What to study" :value="settings.deck || ''" @change="setDeck($event.target.value || null)">
          <option value="">N{{ settings.lv }} {{ settings.mode === 'kanji' ? 'kanji' : 'words' }} range</option>
          <optgroup v-if="collections.length" label="Collections">
            <option v-for="c in collections" :key="c.id" :value="c.id">★ {{ c.name }} ({{ c.ids.length }})</option>
          </optgroup>
        </select>
        <label class="chk">
          <input type="checkbox" :checked="settings.shuffle"
            @change="settings.shuffle = $event.target.checked; startSession()" /> Shuffle
        </label>
        <select title="Which cards" :value="settings.filter"
          @change="settings.filter = $event.target.value; startSession()">
          <option value="all">All cards</option>
          <option value="missed">Last marked bad</option>
          <option value="new">Not studied yet</option>
        </select>
        <button class="primary" title="Start new session (N)" @click="startSession()">Start <kbd>N</kbd></button>
      </div>
    </section>

    <section class="progress">
      <div class="bar"><div :style="{ width: barWidth }"></div></div>
      <div class="pstats">
        <span>{{ s ? `${s.label ? s.label + ' · ' : ''}${left} left · ${s.total} in session` : '' }}</span>
        <span><span class="dot good"></span>{{ s ? s.good : 0 }}</span>
        <span><span class="dot bad"></span>{{ s ? s.bad : 0 }}</span>
      </div>
    </section>

    <section class="stage" :class="{ 'with-kcol': showCol }">
      <article :key="cardKey" class="card" :class="{ flipped: mode === 'back' }" tabindex="0" aria-live="polite" @click="onCardClick">
        <div v-if="mode === 'empty'" class="front">
          <div class="hint">{{ col && !col.ids.length ? 'This collection is empty. Add words from the Dictionary or the Collections tab.' : 'No cards match. Adjust the range or filter, then press Start.' }}</div>
        </div>

        <div v-else-if="mode === 'done'" class="done">
          <h2>Session complete</h2>
          <div class="muted">{{ s.label }}</div>
          <div class="nums">
            <div><b>{{ s.total }}</b><span class="muted">cards</span></div>
            <div><b style="color: var(--good)">{{ s.total - s.missed.length }}</b><span class="muted">first try</span></div>
            <div><b style="color: var(--bad)">{{ s.missed.length }}</b><span class="muted">missed</span></div>
          </div>
          <div class="btns">
            <button class="primary" @click.stop="startSession()">Restart <kbd>N</kbd></button>
            <button v-if="s.missed.length" @click.stop="practiceMissed()">Practice missed <kbd>M</kbd></button>
            <button v-if="s.missed.length" class="ghost" @click.stop="saveMissed()">★ Save missed as collection</button>
          </div>
        </div>

        <template v-else>
          <div class="meta">
            <span>{{ cardLabel(card) }} <span v-if="cardStatus(card.id) !== 'new'" class="st-mark" :class="'st-' + cardStatus(card.id)" :title="STATUS_TEXT[cardStatus(card.id)]">{{ cardStatus(card.id) === 'good' ? '✓' : '✗' }}</span></span>
            <span class="meta-r">
              {{ dir === 'jp' ? 'JP → EN' : 'EN → JP' }}
              <button class="bm" :class="{ on: saved }" :title="saved ? 'In a collection (B)' : 'Add to collection (B)'"
                @click.stop="openPicker(card)">{{ saved ? '★' : '☆' }}</button>
            </span>
          </div>

          <div v-if="mode === 'front' && isK && dir === 'jp'" class="front">
            <div class="big jp"><KanjiText :text="card.k" /></div>
            <div v-if="keyWord" class="key-word jp"><KanjiText :text="keyWord.word" :mark="card.k" /></div>
            <div class="hint">Read the word · meaning? · Space to flip</div>
          </div>
          <div v-else-if="mode === 'front' && isK" class="front">
            <div class="big en">{{ card.en }}</div>
            <span v-if="keyWord" class="pos">as in “{{ keyWord.en }}”</span>
            <div class="hint">Which kanji? · Space to flip</div>
          </div>
          <div v-else-if="mode === 'front' && dir === 'jp'" class="front">
            <div class="big jp"><KanjiText :text="card.word" /></div>
            <div class="hint">Meaning? · Space to flip</div>
          </div>
          <div v-else-if="mode === 'front'" class="front">
            <div class="big en">{{ card.en }}</div>
            <span class="pos">{{ card.pos }}</span>
            <div class="hint">Japanese? · Space to flip</div>
          </div>

          <div v-else-if="isK" class="back">
            <div>
              <div class="word-head">
                <span class="w jp kbig"><KanjiText :text="card.k" /></span>
                <span v-if="keyWord" class="r">
                  <span class="kana jp"><KanjiText :text="keyWord.word" :mark="card.k" /> · {{ keyWord.kana }}</span>
                  <span class="romaji">{{ keyWord.romaji }} — {{ keyWord.en }}</span>
                </span>
              </div>
              <div class="meaning">{{ card.en }}</div>
              <KanjiLegend />
              <div class="onkun muted">
                <span v-if="card.on">on: <span class="jp">{{ card.on }}</span></span>
                <span v-if="card.kun">kun: <span class="jp">{{ card.kun }}</span></span>
              </div>

              <div v-if="kSentence" class="sentence">
                <div class="label">Example · {{ kSentence.word }}</div>
                <div class="ja" :class="{ nofuri: !settings.furi }"><JaSentence :ex="kSentence.ex" :klv="settings.sentKanji" /></div>
                <div v-if="settings.rom" class="rom">{{ sentenceRomaji(kSentence.ex) }}</div>
                <div class="tr">{{ kSentence.ex.en }}</div>
                <div class="toggles">
                  <button :class="{ on: settings.furi }" @click.stop="toggle('furi')">Furigana <kbd>F</kbd></button>
                  <button :class="{ on: settings.rom }" @click.stop="toggle('rom')">Romaji <kbd>R</kbd></button>
                  <button :class="{ on: settings.sentKanji }" @click.stop="toggle('sentKanji')">Kanji colours <kbd>U</kbd></button>
                  <button @click.stop="speakCurrent(true)">🔊 Sentence <kbd>⇧P</kbd></button>
                </div>
              </div>
            </div>
          </div>

          <div v-else class="back">
            <div>
              <div class="word-head">
                <span class="w jp"><KanjiText :text="card.word" /></span>
                <span class="r"><span class="kana jp">{{ card.kana }}</span><span class="romaji">{{ card.romaji }}</span></span>
              </div>
              <div class="meaning">{{ card.en }}</div>
              <span class="pos">{{ card.pos }}</span>
              <KanjiLegend />

              <div v-if="card.ex" class="sentence">
                <div class="label">Example</div>
                <div class="ja" :class="{ nofuri: !settings.furi }"><JaSentence :ex="card.ex" :hover="hover" :klv="settings.sentKanji" @hover="hover = $event" /></div>
                <div v-if="settings.rom" class="rom">{{ sentenceRomaji(card.ex) }}</div>
                <div class="tr">{{ card.ex.en }}</div>
                <div class="toggles">
                  <button :class="{ on: settings.furi }" @click.stop="toggle('furi')">Furigana <kbd>F</kbd></button>
                  <button :class="{ on: settings.rom }" @click.stop="toggle('rom')">Romaji <kbd>R</kbd></button>
                  <button :class="{ on: settings.sentKanji }" @click.stop="toggle('sentKanji')">Kanji colours <kbd>U</kbd></button>
                  <button @click.stop="speakCurrent(true)">🔊 Sentence <kbd>⇧P</kbd></button>
                </div>
              </div>
              <div v-else-if="card.src" class="sentence">
                <div class="label">Example</div>
                <div class="ja">{{ card.src.ja }}</div>
                <div class="tr">{{ card.src.en }}</div>
              </div>
              <div v-else class="sentence"><div class="noex">No example sentence yet.</div></div>
            </div>
          </div>
        </template>
      </article>

      <!-- the words live in their own column, as tall as the card and scrolling on its own,
           so a long list never pushes the Good / Bad buttons down -->
      <aside v-if="showCol" class="kcol">
        <div v-if="!isK" class="kcol-in">
          <h4>Words</h4>
          <div v-if="mode === 'front'" class="hint muted">Flip to see the words.</div>
          <div v-else-if="!card.ex" class="hint muted">No example sentence yet.</div>
          <ul v-else class="toks">
            <template v-for="(t, i) in card.ex.tokens" :key="i">
              <li v-if="!isPunct(t)" :class="{ tgt: t.t, hover: hover === i }" title="Click to hear it"
                @mouseenter="hover = i" @mouseleave="hover = -1" @click.stop="speak(t.w)">
                <span class="tok-w"><KanjiText :text="t.w" /></span>
                <span class="tok-r">{{ t.r !== t.w ? t.r + ' · ' : '' }}{{ t.rm }}</span>
                <span class="tok-m">{{ t.m }}</span>
              </li>
            </template>
          </ul>
        </div>
        <div v-else class="kcol-in">
          <h4>Words with {{ card.k }} ({{ kWords.length + card.ex.length }})</h4>
          <div v-if="mode === 'front'" class="hint muted">Flip to see the words.</div>
          <ul v-else class="toks kwords">
            <li v-for="w in kWords" :key="w.id" :class="['st-' + cardStatus(w.id), { tgt: w === keyWord }]" :title="STATUS_TEXT[cardStatus(w.id)] + ' · click to hear it'" @click.stop="speak(w.word)">
              <span class="tok-w"><KanjiText :text="w.word" :mark="card.k" /></span>
              <span class="tok-r">{{ w.kana }} · {{ w.romaji }} <span class="lvtag">N{{ w.lv }}</span></span>
              <span class="tok-m">{{ w.en }}</span>
            </li>
            <li v-for="w in card.ex" :key="w.w" title="Click to hear it" @click.stop="speak(w.w)">
              <span class="tok-w"><KanjiText :text="w.w" :mark="card.k" /></span>
              <span class="tok-r">{{ w.r }} · {{ w.rm }}</span>
              <span class="tok-m">{{ w.m }}</span>
            </li>
          </ul>
        </div>
      </aside>
    </section>

    <section class="actions">
      <button class="ghost" title="Undo last answer (Z / Backspace)" :disabled="!history.length" @click="undo()">↶ Undo <kbd>Z</kbd></button>
      <button class="bad" title="Bad: show again later (← / 1)" :disabled="!left" @click="grade(false)">Bad <kbd>←</kbd></button>
      <button class="ghost" title="Flip (Space)" :disabled="!left" @click="flip()">Flip <kbd>Space</kbd></button>
      <button class="good" title="Good (→ / 2)" :disabled="!left" @click="grade(true)">Good <kbd>→</kbd></button>
      <button class="ghost" title="Pronounce (P)" :disabled="!left" @click="speakCurrent(false)">🔊 <kbd>P</kbd></button>
    </section>
  </main>
</template>
