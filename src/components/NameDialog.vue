<script setup>
import { nextTick, ref, watch } from 'vue';
import { ui } from '../store.js';

const dlg = ref(null);
const input = ref(null);
const value = ref('');

watch(() => ui.ask, (a) => {
  if (!a) return;
  value.value = a.value;
  nextTick(() => { dlg.value.showModal(); input.value.focus(); input.value.select(); });
});

function finish(v) {
  const a = ui.ask;
  ui.ask = null;
  if (dlg.value.open) dlg.value.close();
  a?.resolve(v);
}
function save() { if (value.value.trim()) finish(value.value.trim()); }
</script>

<template>
  <dialog ref="dlg" @cancel.prevent="finish(null)">
    <h3>{{ ui.ask?.title }}</h3>
    <input ref="input" v-model="value" class="name-input" maxlength="40" placeholder="e.g. Verbs I keep forgetting"
      @keydown.enter.prevent="save" />
    <div class="dlg-btns">
      <button class="ghost" @click="finish(null)">Cancel</button>
      <button class="primary" :disabled="!value.trim()" @click="save">Save</button>
    </div>
  </dialog>
</template>
