<script setup>
// The Abratek Software Company logo, drawn as shapes so it stays sharp at any size: the "A" mark with its orange
// swoosh, the ABRATEK name (its second A holds an orange triangle instead of a bar) and "SOFTWARE COMPANY" between
// two orange lines. With `mark`, only the "A" and swoosh are drawn (for small spaces).
// The colours are the logo's own navy and orange in light and dark mode alike (on a dark page, put it on a light
// tile so the navy shows).
import { useId } from 'vue'

defineProps({ mark: { type: Boolean, default: false } })

// The swoosh sweeps from the foot of the "A" up and out past its right leg. The navy "A" is cut along the
// swoosh's outline, so the gap between them is the same width all the way along.
const SWOOSH = 'M27,400 C120,300 260,205 400,155 C490,124 590,116 675,127 C590,132 520,150 480,175 C400,215 260,305 175,400 Z'
// Its own id, so the logo can appear more than once on a page
const cut = `abratek-cut-${useId()}`
</script>

<template>
  <svg :viewBox="mark ? '0 0 690 410' : '-4 0 1169 692'" role="img" aria-label="Abratek Software Company logo" class="text-[#0a1a4a]">
    <!-- The mark: a navy "A" (rounded top, small window under it) crossed by an orange swoosh -->
    <g :transform="mark ? undefined : 'translate(277.5 0)'">
      <mask :id="cut" maskUnits="userSpaceOnUse" x="-20" y="-20" width="740" height="450">
        <rect x="-20" y="-20" width="740" height="450" fill="#fff" />
        <path :d="SWOOSH" fill="#000" stroke="#000" stroke-width="28" stroke-linejoin="round" />
      </mask>
      <path :mask="`url(#${cut})`" fill="currentColor" fill-rule="evenodd" d="M13,400 L239.8,40 C254.9,16 279,4 303,4 C327,4 351.1,16 366.2,40 L593,400 L473,400 L406.8,295 L199.2,295 L133,400 Z M303,130.2 L350.2,205 L214.9,270 Z" />
      <path fill="#ff7a00" :d="SWOOSH" />
    </g>

    <template v-if="!mark">
      <!-- ABRATEK -->
      <g fill="currentColor" fill-rule="evenodd" transform="translate(0 460)">
        <path d="M0,150 L80,0 L115,0 L195,150 L150,150 L131.3,115 L63.7,115 L45,150 Z M79.7,85 L115.3,85 L97.5,51.6 Z" />
        <path transform="translate(211 0)" d="M0,0 H95 C130,0 150,20 150,40 C150,58 140,68 128,73 C145,79 155,93 155,110 C155,133 135,150 100,150 H0 Z M34,28 H92 C104,28 111,34 111,43 C111,52 104,58 92,58 H34 Z M34,86 H96 C110,86 117,93 117,104 C117,115 110,122 96,122 H34 Z" />
        <path transform="translate(384 0)" d="M0,0 H92 C128,0 146,22 146,50 C146,72 133,87 113,93 L150,150 H108 L76,98 H34 V150 H0 Z M34,28 H90 C104,28 112,37 112,50 C112,63 104,71 90,71 H34 Z" />
        <g transform="translate(544 0)">
          <path d="M0,150 L80,0 L115,0 L195,150 L150,150 L97.5,51.6 L45,150 Z" />
          <path fill="#ff7a00" d="M97.5,77 L136.4,150 L58.6,150 Z" />
        </g>
        <path transform="translate(725 0)" d="M0,0 H124 V30 H79 V150 H45 V30 H0 Z" />
        <path transform="translate(865 0)" d="M0,0 H115 V30 H34 V60 H108 V88 H34 V120 H118 V150 H0 Z" />
        <path transform="translate(1001 0)" d="M0,0 H38 V60 L104,0 H156 L82,66 L160,150 H108 L54,92 L38,106 V150 H0 Z" />
      </g>

      <!-- SOFTWARE COMPANY, between two orange lines that taper away from it -->
      <path fill="#ff7a00" d="M0,665 L242,659 L242,671 Z M919,659 L1161,665 L919,671 Z" />
      <text x="580.5" y="681" text-anchor="middle" font-size="46" font-weight="600" textLength="620" lengthAdjust="spacing" fill="currentColor">SOFTWARE COMPANY</text>
    </template>
  </svg>
</template>
