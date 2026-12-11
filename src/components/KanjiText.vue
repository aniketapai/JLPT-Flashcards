<script setup>
// Text with each kanji underlined in the colour of its JLPT kanji deck (N5 green, N4 yellow, N3 red, other grey).
import { computed } from 'vue';
import { kanjiRuns } from '../lib/kanji.js';

const props = defineProps({
  text: { type: String, default: '' },
  on: { type: Boolean, default: true },
  mark: { type: String, default: '' }, // a kanji to highlight as well (the card's kanji)
});
const runs = computed(() => (props.on ? kanjiRuns(props.text) : [{ t: props.text, lv: null }]));
const LV = { 5: 'N5 kanji', 4: 'N4 kanji', 3: 'N3 kanji', 0: 'Not in the N5–N3 kanji decks' };
</script>

<template><template v-for="(r, i) in runs" :key="i"><span v-if="r.lv !== null" class="kl" :class="['kl' + r.lv, { kmark: mark && r.t === mark }]" :title="LV[r.lv]">{{ r.t }}</span><template v-else>{{ r.t }}</template></template></template>
