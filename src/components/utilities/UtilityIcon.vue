<script setup>
import { computed } from 'vue'
import { utilityLook, toneTile } from '@/lib/utilities'

// A utility's own icon on its colour: a drop for water, a bolt for electricity… (lib/utilities.js)
//   <UtilityIcon name="Water" size="lg" />   size: sm | md | lg | xl
const props = defineProps({ name: String, size: { type: String, default: 'md' } })
const look = computed(() => utilityLook(props.name))
const GLYPH = { sm: 'size-4', md: 'size-5', lg: 'size-6', xl: 'size-8' }
</script>

<template>
  <span class="icon-tile ut-icon" :class="[toneTile(look.tone), `ut-${size}`]" aria-hidden="true">
    <component :is="look.icon" :class="GLYPH[size] ?? GLYPH.md" />
  </span>
</template>

<style scoped>
.ut-sm { width: 2.25rem; height: 2.25rem; border-radius: 0.8rem; }
.ut-lg { width: 3.25rem; height: 3.25rem; border-radius: 1.05rem; }
.ut-xl { width: 4.25rem; height: 4.25rem; border-radius: 1.35rem; }
</style>
