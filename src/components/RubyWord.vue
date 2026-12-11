<script setup>
import { computed } from 'vue';
import { rubyParts } from '../lib/text.js';
import KanjiText from './KanjiText.vue';

const props = defineProps({ w: { type: String, required: true }, r: String, klv: Boolean });
const parts = computed(() => rubyParts(props.w, props.r));
</script>

<template><template v-if="parts">{{ parts.pre }}<ruby><KanjiText :text="parts.core" :on="klv" /><rt>{{ parts.rt }}</rt></ruby>{{ parts.post }}</template><template v-else><KanjiText :text="w" :on="klv" /></template></template>
