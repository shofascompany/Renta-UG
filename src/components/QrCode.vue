<script setup>
import { computed, useId } from 'vue'
import { qrArt, logoBox, COLORS, LOGO, QUIET } from '@/lib/qrArt'

// A Renta-styled QR code (rounded dots and eyes, the logo in the middle), drawn as SVG: sharp at any size, prints
// well. White, with the quiet border scanners need. The printed stickers (lib/stickers.js) use the same shapes.
const props = defineProps({
  value: { type: String, required: true },
  label: { type: String, default: 'QR code' },
  logo: { type: Boolean, default: true },
})

const id = useId()
const art = computed(() => qrArt(props.value, { logo: props.logo }))
const box = computed(() => logoBox(art.value.hole))
const full = computed(() => art.value.size + QUIET * 2)
</script>

<template>
  <svg :viewBox="`${-QUIET} ${-QUIET} ${full} ${full}`" role="img" :aria-label="label" class="qr">
    <defs>
      <linearGradient :id="`${id}-dots`" x1="0" y1="0" :x2="art.size" :y2="art.size" gradientUnits="userSpaceOnUse">
        <stop offset="0" :stop-color="COLORS.from" />
        <stop offset="1" :stop-color="COLORS.to" />
      </linearGradient>
      <linearGradient :id="`${id}-logo`" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0" :stop-color="LOGO.from" />
        <stop offset="1" :stop-color="LOGO.to" />
      </linearGradient>
    </defs>
    <rect :x="-QUIET" :y="-QUIET" :width="full" :height="full" rx="2" fill="#fff" />
    <path :d="art.dots" :fill="`url(#${id}-dots)`" />
    <path :d="art.eyeRing" :fill="COLORS.eye" fill-rule="evenodd" />
    <path :d="art.eyeDot" :fill="COLORS.eyeDot" />
    <g v-if="box" :transform="`translate(${box.x} ${box.y}) scale(${box.scale})`">
      <path :d="LOGO.tile" :fill="`url(#${id}-logo)`" />
      <path :d="LOGO.house" fill="#fff" stroke="#fff" stroke-width="1.6" stroke-linejoin="round" />
      <path :d="LOGO.chimney" fill="#fff" />
      <path :d="LOGO.door" :fill="LOGO.to" />
    </g>
  </svg>
</template>

<style scoped>
.qr { display: block; width: 100%; height: auto; }
</style>
