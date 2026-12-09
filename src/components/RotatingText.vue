<script setup>
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'

// Shows one item of a list at a time and moves on every few seconds.
//   <RotatingText :items="tips" :every="4000" v-slot="{ item, index }"> … </RotatingText>
// Speed: the timer lives here, so only this small part redraws when the sentence changes. When the page
// itself held the counter, the WHOLE page (every card and list on it) was redrawn every 4 seconds.
// The slot is written in the page, so the page's own transition and styles still apply to it.
const props = defineProps({
  items: { type: Array, default: () => [] },
  every: { type: Number, default: 4000 },
  stillWhenReducedMotion: Boolean, // stay on the first item for people who turned animations off
})

const index = ref(0)
const item = computed(() => (props.items.length ? props.items[index.value % props.items.length] : null))

let timer = null
onMounted(() => {
  if (props.stillWhenReducedMotion && window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) return
  // A hidden tab does not move on (nothing to see, and no work for the phone)
  timer = setInterval(() => document.visibilityState === 'visible' && (index.value += 1), props.every)
})
onBeforeUnmount(() => clearInterval(timer))
</script>

<template>
  <slot :item="item" :index="index % Math.max(1, items.length)" />
</template>
