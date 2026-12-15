<script setup>
import { nextTick, ref, watch } from 'vue';
import { askName, cardLabel, collections, createCollection, flash, setInCollection, ui } from '../store.js';

const dlg = ref(null);

watch(() => ui.pickerCard, (c) => {
  if (c && !dlg.value.open) nextTick(() => dlg.value.showModal());
});
function onClose() { ui.pickerCard = null; }

async function newCollection() {
  const card = ui.pickerCard;
  const name = await askName();
  if (!name) return;
  const c = createCollection(name, [card.id]);
  flash(`Added to “${c.name}”`);
}
</script>

<template>
  <dialog ref="dlg" class="picker" @close="onClose">
    <template v-if="ui.pickerCard">
      <h3>Add <span class="jp">{{ ui.pickerCard.word }}</span> to…</h3>
      <div class="muted small">{{ cardLabel(ui.pickerCard) }} · {{ ui.pickerCard.en }}</div>
      <ul class="pick-list">
        <li v-for="c in collections" :key="c.id">
          <label class="chk">
            <input type="checkbox" :checked="c.ids.includes(ui.pickerCard.id)"
              @change="setInCollection(c, ui.pickerCard.id, $event.target.checked)" />
            <span class="grow">{{ c.name }}</span>
            <span class="muted small">{{ c.kind }} · {{ c.ids.length }} word{{ c.ids.length === 1 ? '' : 's' }}</span>
          </label>
        </li>
        <li v-if="!collections.length" class="muted small">No collections yet. Make one to group words you want to drill together.</li>
      </ul>
      <div class="dlg-btns">
        <button class="ghost" @click="newCollection">+ New collection</button>
        <form method="dialog"><button class="primary">Done</button></form>
      </div>
    </template>
  </dialog>
</template>
