<script setup>
import { KANJI_COLORS } from '../lib/kanji.js';
</script>

<template>
  <span class="klegend" title="Each kanji is underlined in the colour of the JLPT kanji deck it belongs to">
    <span v-for="[lv, label] in KANJI_COLORS" :key="lv"><span class="kl" :class="'kl' + lv">字</span>{{ label }}</span>
  </span>
</template>
