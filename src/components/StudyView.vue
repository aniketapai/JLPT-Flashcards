<script setup>
import { computed, ref, watch } from 'vue';
import {
  MENU, lvName, sectionsOf, byId, settings, state, history, collections,
  levelN, setRange, setDir, setDeck, startSession, grade, undo, flip, toggle, practiceMissed, speakCurrent,
  cardLabel, collectionById, quickCollection, quickAdd, askName, createCollection, flash, showView,
  canStudy, levelIds, cardStatus, STATUS_TEXT,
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

// ---------- what is asked: the meaning, or how the kanji is read ----------
const reading = computed(() => settings.study === 'reading');
const inRange = computed(() => levelIds(settings.lv, settings.from, settings.to).filter((id) => canStudy(id)).length);

// ---------- sections (Menu deck): picking one sets the range to it ----------
const sections = computed(() => sectionsOf(settings.lv));
const section = computed(() => sections.value.findIndex((x) => x.from === settings.from && x.to === settings.to));
function pickSection(e) {
  const x = sections.value[e.target.value];
  if (!x) return;
  setRange(x.from, x.to);
  startSession();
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
const cardKey = computed(() => `${settings.study}:${mode.value}:${card.value?.id ?? ''}:${dir.value}:${s.value?.seen ?? 0}`);
const saved = computed(() => !!card.value && !!quickCollection()?.ids.includes(card.value.id));

const hover = ref(-1);
watch(cardKey, () => (hover.value = -1));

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
      <div v-if="reading" class="seg" title="Reading is always asked from the Japanese"><button class="on" disabled>Kanji → reading</button></div>
      <div v-else class="seg" title="Direction (D)">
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
          <button class="link" @click="setDeck(null)">Back to {{ lvName(settings.lv) }} words</button>
        </div>
      </div>
      <div v-else class="range">
        <div class="range-head">
          <span>{{ lvName(settings.lv) }} cards</span>
          <input type="number" min="1" :max="N" :value="settings.from"
            @change="onRange($event, 'from')" @keydown.enter="onNumEnter" />
          <span class="muted">to</span>
          <input type="number" min="1" :max="N" :value="settings.to"
            @change="onRange($event, 'to')" @keydown.enter="onNumEnter" />
          <span class="muted">· {{ reading ? `${inRange} with kanji` : `${settings.to - settings.from + 1} of ${N}` }}</span>
        </div>
        <select v-if="sections.length" class="sections" title="Section of the menu deck" :value="section" @change="pickSection">
          <option :value="-1" disabled>Pick a section…</option>
          <option v-for="(x, i) in sections" :key="x.from" :value="i">{{ x.name }} (#{{ x.from }}–{{ x.to }})</option>
        </select>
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
          <option value="">{{ lvName(settings.lv) }} words range</option>
          <optgroup v-if="collections.length" label="Collections">
            <option v-for="c in collections" :key="c.id" :value="c.id">★ {{ c.name }} · {{ c.kind }} ({{ c.ids.length }})</option>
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
          <div class="hint">{{ col && !col.ids.length ? 'This collection is empty. Add words from the Dictionary or the Collections tab.' : reading ? 'No words with kanji match. Adjust the range or filter, then press Start.' : 'No cards match. Adjust the range or filter, then press Start.' }}</div>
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
              {{ reading ? 'Reading' : dir === 'jp' ? 'JP → EN' : 'EN → JP' }}
              <button class="bm" :class="{ on: saved }" :title="saved ? `In “${quickCollection().name}”: click to remove (B)` : `Add to ${settings.study} collection (B)`"
                @click.stop="quickAdd(card)">{{ saved ? '★' : '☆' }}</button>
            </span>
          </div>

          <div v-if="mode === 'front' && dir === 'jp'" class="front">
            <div class="big jp"><KanjiText :text="card.word" /></div>
            <div class="hint">{{ reading ? 'How do you read it?' : 'Meaning?' }} · Space to flip</div>
          </div>
          <div v-else-if="mode === 'front'" class="front">
            <div class="big en">{{ card.en }}</div>
            <span class="pos">{{ card.pos }}</span>
            <div class="hint">Japanese? · Space to flip</div>
          </div>

          <div v-else class="back">
            <div>
              <div class="word-head" :class="{ 'ask-reading': reading }">
                <span class="w jp"><KanjiText :text="card.word" /></span>
                <span class="r"><span class="kana jp">{{ card.kana }}</span><span class="romaji">{{ card.romaji }}</span></span>
              </div>
              <div class="meaning">{{ card.en }}</div>
              <span class="pos">{{ card.pos }}</span>
              <p v-if="card.note" class="note">{{ card.note }}</p>
              <div v-if="card.parts" class="parts" title="What the word is made of">
                <template v-for="(t, i) in card.parts" :key="i"><span v-if="i" class="muted">+</span>
                  <button class="part" title="Click to hear it" @click.stop="speak(t.w)"><span class="jp"><KanjiText :text="t.w" /></span><span class="muted">{{ t.r !== t.w ? t.r + ' · ' : '' }}{{ t.m }}</span></button></template>
              </div>
              <KanjiLegend />

              <div v-if="card.ex" class="sentence">
                <div class="label">{{ card.lv === MENU ? 'On a menu' : 'Example' }}</div>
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
              <div v-else-if="card.lv !== MENU" class="sentence"><div class="noex">No example sentence yet.</div></div>
            </div>
          </div>
        </template>
      </article>

      <!-- the words live in their own column, as tall as the card and scrolling on its own,
           so a long list never pushes the Good / Bad buttons down -->
      <aside v-if="showCol" class="kcol">
        <div class="kcol-in">
          <h4>Words</h4>
          <div v-if="mode === 'front'" class="hint muted">Flip to see the words.</div>
          <div v-else-if="!card.ex" class="hint muted">{{ card.lv === MENU ? 'No sample menu line for this one.' : 'No example sentence yet.' }}</div>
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
