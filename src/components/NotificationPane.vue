<script setup>
import { computed } from 'vue'
import { Clock, MailOpen, X } from '@lucide/vue'

// Laptops: the reading pane beside the notification list (phones open a card / sheet instead).
//   item    the notification shown, or null → "Select a notification"
//   look    { label, icon, tone }   tone: emerald | amber | red | sky | brand | slate
//   from    its title, without the emoji
//   empty   the line under "Select a notification"
//   #actions  the buttons under the message
const props = defineProps({
  item: { type: Object, default: null },
  look: { type: Object, default: () => ({}) },
  from: { type: String, default: '' },
  empty: { type: String, default: 'It opens here.' },
})
const emit = defineEmits(['close'])

const date = computed(() =>
  props.item
    ? new Date(props.item.createdAt).toLocaleString('en-GB', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric', hour: 'numeric', minute: '2-digit', hour12: true })
    : '',
)
</script>

<template>
  <section class="np sheet flex-col overflow-hidden" :class="`np-${look.tone ?? 'brand'}`" aria-label="Notification">
    <template v-if="item">
      <header class="np-head relative flex shrink-0 items-start gap-4 px-7 pt-7 pb-6">
        <span class="np-ico flex size-12 shrink-0 items-center justify-center rounded-2xl"><component :is="look.icon" class="size-6" /></span>
        <div class="min-w-0 flex-1 pr-10">
          <p class="text-xs font-semibold tracking-[0.14em] uppercase opacity-85">{{ look.label }}</p>
          <h2 class="mt-1 text-xl leading-snug font-bold">{{ from || 'Renta UG' }}</h2>
          <p class="mt-1.5 flex items-center gap-1.5 text-sm opacity-85"><Clock class="size-3.5" /> {{ date }}</p>
        </div>
        <button type="button" class="np-x absolute top-5 right-5 flex size-9 items-center justify-center rounded-full transition" aria-label="Close" @click="emit('close')">
          <X class="size-4.5" />
        </button>
      </header>

      <div class="min-h-0 flex-1 overflow-y-auto px-7 pt-6 pb-7">
        <p class="max-w-prose text-base leading-7 break-words whitespace-pre-line text-slate-700 select-text">{{ item.body }}</p>
      </div>

      <footer v-if="$slots.actions" class="flex shrink-0 flex-wrap items-center gap-2.5 border-t border-slate-100 px-7 py-5">
        <slot name="actions" />
      </footer>
    </template>

    <div v-else class="flex min-h-[26rem] flex-1 flex-col items-center justify-center px-8 py-16 text-center">
      <span class="np-empty-ico flex size-16 items-center justify-center rounded-3xl"><MailOpen class="size-7" /></span>
      <p class="mt-5 text-lg font-semibold text-slate-900">Select a notification</p>
      <p class="mt-1 max-w-xs text-sm leading-relaxed text-slate-500">{{ empty }}</p>
    </div>
  </section>
</template>

<style scoped>
.np { --a: #14918a; --b: #0a3b38; }
.np-emerald { --a: #10b981; --b: #065f46; }
.np-amber { --a: #f59e0b; --b: #92400e; }
.np-red { --a: #ef4444; --b: #7f1d1d; }
.np-sky { --a: #0ea5e9; --b: #0c4a6e; }
.np-slate { --a: #64748b; --b: #1e293b; }
/* Fixed colours, the same in light and dark mode */
.np-head { color: #fff; background: linear-gradient(135deg, var(--a), var(--b)); }
.np-ico { background: rgb(255 255 255 / 0.2); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.3); }
.np-x { color: #fff; background: rgb(255 255 255 / 0.18); }
.np-x:hover { background: rgb(255 255 255 / 0.3); }
.np-empty-ico { color: #0f766e; background: color-mix(in srgb, #14b8a6 14%, transparent); }
</style>

<!-- Not scoped: a scoped :global(html.dark) would lose the class part and hit the whole page -->
<style>
html.dark .np-empty-ico { color: #2dd4bf; }
</style>
