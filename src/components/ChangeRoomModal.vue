<script setup>
import { computed, nextTick, ref, watch } from 'vue'
import { ArrowDown, ArrowRightLeft, CheckCircle2, DoorClosed, DoorOpen, HandCoins, Info } from '@lucide/vue'
import { useRentalStore, naturalCompare } from '@/stores/rental'
import { formatUGX, formatDate } from '@/utils/format'
import BaseModal from './BaseModal.vue'
import BaseSelect from './BaseSelect.vue'

// Change room: the room the tenant lives in now, the empty room to move them to (the same landlord's), what changes,
// then Confirm move. It is the same tenancy (database/86): their paid time, rent months, receipts and payments stay;
// the next rent months are the new room's rent. The tenant is told (by="admin": the landlord too).
//   by="landlord"  the tenant's landlord        by="admin"  the main admin
const props = defineProps({ tenant: { type: Object, default: null }, by: { type: String, default: 'landlord' } })
const open = defineModel({ type: Boolean, default: false })
// moved: the tenant was moved. record: record a payment first (the amount owed now)
const emit = defineEmits(['moved', 'record'])

const rental = useRentalStore()
const step = ref('pick') // pick | done
const target = ref('')
const busy = ref(false)
const error = ref('')
const done = ref({ name: '', from: '', to: '' })

watch(open, (v) => {
  if (!v) return
  step.value = 'pick'
  target.value = ''
  error.value = ''
})

const t = computed(() => props.tenant)
const first = computed(() => String(t.value?.name ?? 'The tenant').split(' ')[0])
const now = computed(() => (t.value ? rental.propertyById(t.value.propertyId) : null))
const nowRent = computed(() => Number(now.value?.rent ?? 0))

// Empty houses and rooms of the tenant's landlord, under their rental; rooms of the same rental first
const empty = computed(() => {
  if (!t.value) return []
  const same = now.value?.rentalId ?? null
  return rental.properties
    .filter((p) => p.landlordId === t.value.landlordId && p.id !== t.value.propertyId && !rental.tenantForProperty(p.id))
    .sort((a, b) => {
      const sa = same && a.rentalId === same ? 0 : 1
      const sb = same && b.rentalId === same ? 0 : 1
      return sa - sb || naturalCompare(rental.placeName(a.id), rental.placeName(b.id))
    })
})
const options = computed(() =>
  empty.value.map((p) => ({
    value: p.id,
    label: p.name,
    group: (p.rentalId && rental.rentalById(p.rentalId)?.name) || undefined,
    sub: p.rent ? `${formatUGX(p.rent)} a month` : 'Rent not set',
    hint: p.rent ? formatUGX(p.rent) : '',
  })),
)
const next = computed(() => (target.value ? rental.propertyById(target.value) : null))
const nextRent = computed(() => Number(next.value?.rent ?? 0))
const diff = computed(() => nextRent.value - nowRent.value)
const diffText = computed(() => {
  if (!next.value) return ''
  if (!diff.value) return 'Same rent'
  return `${formatUGX(Math.abs(diff.value))} ${diff.value > 0 ? 'more' : 'less'} a month`
})

// Months they owe that are not charged yet are counted at the room's rent (utils/payState.js): after the move, the
// new room's. Months already charged keep their rent.
const pay = computed(() => (t.value ? rental.payStateFor(t.value.id) : null))
const charged = computed(() => (t.value ? rental.paymentsForTenant(t.value.id).filter((p) => p.status !== 'paid' && p.balance > 0).length : 0))
const notCharged = computed(() => Math.max(0, (pay.value?.months?.length ?? 0) - charged.value))
const owedWarning = computed(() => Boolean(next.value) && diff.value !== 0 && notCharged.value > 0)

async function move() {
  if (busy.value || !target.value) return
  busy.value = true
  error.value = ''
  const name = t.value.name
  const from = rental.placeName(t.value.propertyId)
  const to = rental.placeName(target.value)
  try {
    await rental.moveTenant(t.value.id, target.value)
    done.value = { name, from, to }
    step.value = 'done'
    emit('moved')
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}

async function record() {
  open.value = false
  await nextTick() // this card lets go of the page before the next one opens
  emit('record', pay.value?.owed ?? 0)
}
</script>

<template>
  <BaseModal v-model="open" center width="max-w-md" :title="step === 'done' ? 'Room changed' : 'Change room'">
    <div v-if="step === 'done'" class="py-2 text-center" data-moved>
      <span class="done-ring mx-auto flex size-16 items-center justify-center rounded-full bg-emerald-50 text-emerald-600"><CheckCircle2 class="size-8" /></span>
      <p class="mt-4 text-lg font-semibold text-slate-900">{{ done.name.split(' ')[0] }} now lives in {{ done.to }}</p>
      <p class="mx-auto mt-1 max-w-xs text-sm leading-relaxed text-slate-600">
        {{ done.from }} is empty. <template v-if="by === 'admin'">The tenant and the landlord have been told.</template><template v-else>{{ done.name.split(' ')[0] }} has been told.</template>
      </p>
      <button type="button" class="btn-primary mt-6 h-11 w-full" @click="open = false">Done</button>
    </div>

    <div v-else-if="t">
      <!-- Now -->
      <div class="cr-room" data-room-now>
        <span class="cr-ico bg-slate-100 text-slate-600"><DoorClosed class="size-5" /></span>
        <div class="min-w-0 flex-1">
          <p class="text-xs font-semibold tracking-[0.1em] text-slate-500 uppercase">Lives in now</p>
          <p class="truncate font-semibold text-slate-900">{{ rental.placeName(t.propertyId) }}</p>
          <p class="text-sm text-slate-500 tabular-nums">{{ nowRent ? `${formatUGX(nowRent)} a month` : 'Rent not set' }}</p>
        </div>
      </div>

      <div class="flex justify-center py-1.5 text-slate-300"><ArrowDown class="size-5" /></div>

      <!-- Move to -->
      <div v-if="options.length">
        <label class="label" for="cr-room">Move {{ first }} to</label>
        <BaseSelect id="cr-room" v-model="target" :options="options" :icon="DoorOpen" placeholder="Choose an empty house or room" empty-text="No empty house or room" />

        <div v-if="next" class="cr-room cr-new mt-3" data-room-new>
          <span class="cr-ico bg-emerald-50 text-emerald-700"><DoorOpen class="size-5" /></span>
          <div class="min-w-0 flex-1">
            <p class="text-xs font-semibold tracking-[0.1em] text-emerald-700 uppercase">New room</p>
            <p class="truncate font-semibold text-slate-900">{{ rental.placeName(next.id) }}</p>
            <p class="text-sm text-slate-500 tabular-nums">{{ nextRent ? `${formatUGX(nextRent)} a month` : 'Rent not set' }} · <span :class="diff > 0 ? 'text-amber-700' : diff < 0 ? 'text-emerald-700' : ''">{{ diffText }}</span></p>
          </div>
        </div>

        <ul v-if="next" class="mt-4 space-y-2 text-sm leading-relaxed text-slate-600" data-what-changes>
          <li class="flex gap-2"><Info class="mt-0.5 size-4 shrink-0 text-slate-400" /><span>It stays the same tenancy{{ t.leaseEnd ? `: paid up to ${formatDate(t.leaseEnd)}` : '' }}. Payments and receipts stay with {{ first }}.</span></li>
          <li v-if="diff" class="flex gap-2"><Info class="mt-0.5 size-4 shrink-0 text-slate-400" /><span>Rent months already recorded keep their rent. The next ones are {{ nextRent ? formatUGX(nextRent) : 'the new room’s rent' }}.</span></li>
          <li class="flex gap-2"><Info class="mt-0.5 size-4 shrink-0 text-slate-400" /><span>{{ rental.placeName(t.propertyId) }} becomes empty, and {{ by === 'admin' ? 'the tenant and the landlord are' : `${first} is` }} told.</span></li>
        </ul>

        <div v-if="owedWarning" class="mt-3 rounded-2xl bg-amber-50 p-3.5 text-sm leading-relaxed text-amber-900" data-owed-warning>
          {{ first }} owes {{ notCharged }} month{{ notCharged === 1 ? '' : 's' }} not recorded yet. After the move {{ notCharged === 1 ? 'it counts' : 'they count' }} at the new room's rent{{ nextRent ? ` (${formatUGX(nextRent)} instead of ${formatUGX(nowRent)})` : '' }}.
          <button v-if="by === 'landlord'" type="button" class="mt-2 flex items-center gap-1.5 font-semibold text-amber-800 underline" @click="record"><HandCoins class="size-4" /> Record their payment first</button>
        </div>
      </div>

      <div v-else class="rounded-2xl bg-slate-50 p-4 text-center" data-no-room>
        <p class="font-semibold text-slate-900">No empty house or room</p>
        <p class="mt-1 text-sm text-slate-600">
          Every {{ by === 'admin' ? 'one of this landlord’s houses and rooms' : 'house and room you have' }} has a tenant.
          <template v-if="by === 'landlord'"> Add a room on <RouterLink to="/landlord/properties" class="font-semibold text-brand-700 underline" @click="open = false">Properties</RouterLink>, or end a tenancy first.</template>
        </p>
      </div>

      <!-- Always in reach, even when the card scrolls on a small phone -->
      <div class="cr-foot">
        <p v-if="error" class="form-error mb-3" role="alert">{{ error }}</p>
        <div class="grid grid-cols-2 gap-2">
          <button type="button" class="btn-secondary h-12 rounded-2xl" @click="open = false">Cancel</button>
          <button type="button" class="btn-primary h-12 rounded-2xl" :data-busy="busy" :disabled="busy || !target" data-confirm-move @click="move">
            <ArrowRightLeft class="size-4" /> {{ busy ? 'Moving…' : 'Confirm move' }}
          </button>
        </div>
      </div>
    </div>
  </BaseModal>
</template>

<style scoped>
.cr-room {
  display: flex;
  align-items: center;
  gap: 0.85rem;
  border-radius: 1rem;
  padding: 0.85rem 1rem;
  box-shadow: inset 0 0 0 1px var(--color-slate-200, #e2e8f0);
}
.cr-new { box-shadow: inset 0 0 0 1.5px #6ee7b7; }
.cr-ico {
  display: flex;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  width: 2.75rem;
  height: 2.75rem;
  border-radius: 0.9rem;
}
.cr-foot {
  position: sticky;
  z-index: 1;
  bottom: calc(-1 * max(1.25rem, env(safe-area-inset-bottom)));
  margin: 1rem -1.25rem calc(-1 * max(1.25rem, env(safe-area-inset-bottom)));
  border-top: 1px solid var(--color-slate-100);
  padding: 0.9rem 1.25rem max(1.25rem, env(safe-area-inset-bottom));
  background: var(--color-white);
}
html.dark .cr-foot { background: #000000; }
html.dark .cr-new { box-shadow: inset 0 0 0 1.5px #065f46; }
.done-ring { animation: pop 0.45s cubic-bezier(0.34, 1.56, 0.64, 1); }
@keyframes pop { from { transform: scale(0.6); opacity: 0; } }
@media (prefers-reduced-motion: reduce) { .done-ring { animation: none; } }
</style>
