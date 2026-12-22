<script setup>
import { computed } from 'vue'
import { CalendarCheck2 } from '@lucide/vue'
import { formatUGX } from '@/utils/format'
import { coverage, debtSplit, durationText, isoDay, partsText } from '@/utils/rentCycle'

// What a payment buys, in one small card: the time it adds and the date the rent then runs to. One short extra line
// only when it matters: debt days paid first, still behind, or a part payment.
// Same rules as the database (database/82): a rent month is a calendar month (paid on 30 June → 30 July), part of a
// month's rent buys days.
const props = defineProps({
  tenant: Object, // { leaseEnd, name }
  dues: { type: Array, default: () => [] }, // unpaid rent months, oldest first
  rent: { type: Number, default: 0 },
  amount: { type: Number, default: 0 },
  before: { type: Number, default: 0 }, // already sent, waiting for the landlord
  payDay: { type: String, default: () => isoDay(new Date()) },
  you: { type: Boolean, default: true }, // tenant's own view ("you") or the landlord's ("they")
})

const c = computed(() => coverage({ tenant: props.tenant, dues: props.dues, rent: props.rent, amount: props.amount, before: props.before, payDay: props.payDay }))
const split = computed(() => debtSplit(c.value, props.tenant))
// Money still needed to complete the month this payment ends in
const short = computed(() => {
  let left = props.before + props.amount
  for (const d of props.dues) {
    const o = Math.max(0, d.amount - d.amountPaid)
    if (left < o) return o - left
    left -= o
  }
  return props.rent > 0 && left % props.rent ? props.rent - (left % props.rent) : 0
})
const days = (n) => `${n} day${n === 1 ? '' : 's'}`
// The headline: time added (or debt days paid, when that is all it does). A rent month paid in full reads "1 month"
// whatever its length; after debt days, the time from the end of the debt to the new end, in calendar months.
const added = computed(() => {
  const s = split.value
  if (s.debtPaid && !s.added) return null
  return s.debtPaid ? durationText(s.added, s.to) : partsText(c.value.parts)
})
// One extra line, only when it is useful
const extra = computed(() => {
  const s = split.value
  if (s.behind) return { warn: true, text: `Still ${days(s.behind)} behind after this.` }
  if (s.debtPaid) return { text: `${days(s.debtPaid)} of debt paid first.` }
  if (short.value) return { text: `Part payment: ${formatUGX(short.value)} more completes the month.` }
  return null
})
</script>

<template>
  <div v-if="amount > 0" class="cov rounded-2xl px-3.5 py-3">
    <div class="flex items-center gap-3">
      <span class="cov-ico flex size-9 shrink-0 items-center justify-center rounded-xl"><CalendarCheck2 class="size-4.5" /></span>
      <p class="min-w-0 flex-1 text-sm leading-snug text-slate-700">
        <template v-if="added">Pays for <strong class="text-slate-900">{{ added }}</strong></template>
        <template v-else>Pays <strong class="text-slate-900">{{ days(split.debtPaid) }}</strong> of debt</template>      </p>
    </div>
    <p v-if="extra" class="mt-2 text-xs font-medium" :class="extra.warn ? 'text-red-700' : 'text-slate-600'">{{ extra.text }}</p>
  </div>
</template>

<style scoped>
.cov { background: var(--color-brand-50); box-shadow: inset 0 0 0 1px var(--color-brand-200); }
html.dark .cov { background: #000000; }
.cov-ico { color: #fff; background: linear-gradient(140deg, #2dd4bf, #0f766e 60%, #0a3b38); }
</style>
