<script setup>
import { isPunct } from '../lib/text.js';
import RubyWord from './RubyWord.vue';

defineProps({ ex: { type: Object, required: true }, hover: { type: Number, default: -1 }, klv: Boolean });
const emit = defineEmits(['hover']);
</script>

<template><template v-for="(t, i) in ex.tokens" :key="i"><template v-if="isPunct(t)">{{ t.w }}</template><span v-else class="tk" :class="{ tgt: t.t, hover: hover === i }" @mouseenter="emit('hover', i)" @mouseleave="emit('hover', -1)"><RubyWord :w="t.w" :r="t.r" :klv="klv" /></span></template></template>
