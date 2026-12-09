<script setup>
import { useId } from 'vue'

// Each copy has its own gradient id. A page often has several copies at once (top bar, side menu…) and some of
// them are hidden; with one shared id the browser can take the hidden copy's gradient, and then the teal tile
// disappears and only the white house is left.
const grad = `renta-mark-${useId()}`
</script>

<template>
  <!-- The Renta app icon in full colour: a big house with a chimney and arched door. The same colours in light and
       dark mode, on every page. -->
  <svg viewBox="0 0 32 32" aria-hidden="true">
    <defs>
      <linearGradient :id="grad" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0" stop-color="#14b8a6" />
        <stop offset="1" stop-color="#0f766e" />
      </linearGradient>
    </defs>
    <rect width="32" height="32" rx="8" :fill="`url(#${grad})`" />
    <path d="M16 4.2 29.2 16h-3.6v11.4H6.4V16H2.8z" fill="#fff" stroke="#fff" stroke-width="1.6" stroke-linejoin="round" />
    <rect x="20.6" y="6.6" width="3.4" height="6.2" fill="#fff" />
    <path d="M12.6 28.2v-7a3.4 3.4 0 0 1 6.8 0v7z" fill="#0f766e" />
  </svg>
</template>
