<script setup>
import { computed, onUnmounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  ArrowLeft, ImageDown, Loader2, MessageCircle, CheckCircle2, XCircle, Clock, Ban, Info, ShieldCheck, ChevronRight,
  CalendarRange, CalendarDays, Maximize2, X, StickyNote,
} from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useAuthStore } from '@/stores/auth'
import { useReceiptDownload } from '@/composables/useReceiptDownload'
import { askConfirm } from '@/composables/useConfirm'
import { drawReceipt, receiptNumber } from '@/lib/receiptImage'
import { prettyPhone } from '@/lib/networks'
import { scrollPageTo } from '@/lib/pageScroll'
import { formatUGX } from '@/utils/format'
import { fullDate, rangesOf, rangesText, dayAfter, paymentDuration, showsMethod, utilityReceiptMethod, PAYMENT_STATUS } from '@/utils/utilityMonths'
import EmptyState from '@/components/EmptyState.vue'
import UtilityIcon from '@/components/utilities/UtilityIcon.vue'

// One utility payment as a full page, for the tenant, the landlord and the main admin alike:
//   /tenant/utilities/payment/:id  ·  /landlord/utilities/payment/:id  ·  /admin2026/utilities/payment/:id
// The amount, the days it pays for (in full, like rent: from the first day to the day after the last day paid,
// "1 January 2027 – 1 February 2027"), who paid and who to, and every detail. How it was
// paid shows only for mobile money and bank. Confirmed: the receipt itself, with Download and WhatsApp.
// The landlord confirms or turns down a tenant's payment here (?reject=1 opens on "why"); a tenant can take back one
// still waiting. The main admin only reads.
const props = defineProps({ id: { type: String, required: true } })
const route = useRoute()
const router = useRouter()
const rental = useRentalStore()
const auth = useAuthStore()

const p = computed(() => rental.utilityPaymentIndex.get(props.id) ?? null)
// The days it pays for (stretches of days in a row), and how long that is: "1 month 15 days"
const runs = computed(() => (p.value ? rangesOf(p.value) : []))
const duration = computed(() => (p.value && runs.value.length ? paymentDuration(p.value, rental.utilityById(p.value.utilityId)) : ''))
// One stretch in full, like rent: "1 January 2027 – 1 February 2027"
const rangeText = (r) => rangesText([r], false)
const tenant = computed(() => (p.value ? rental.tenantById(p.value.tenantId) : null))
const tenantName = computed(() => tenant.value?.name ?? 'Former tenant')
const firstName = computed(() => tenantName.value.split(' ')[0])
const house = computed(() => {
  const id = tenant.value?.propertyId ?? tenant.value?.lastPropertyId
  return id && rental.propertyById(id) ? rental.placeName(id) : ''
})
const landlordName = computed(() => {
  if (!p.value) return ''
  if (auth.isSuperadmin) return rental.landlords.find((l) => l.id === p.value.landlordId)?.name ?? 'Landlord'
  if (auth.isTenant) return rental.owner?.full_name || 'Your landlord'
  return auth.user?.name || 'You'
})
const status = computed(() => PAYMENT_STATUS[p.value?.status] ?? PAYMENT_STATUS.pending)
const STATUS_ICON = { pending: Clock, confirmed: CheckCircle2, rejected: XCircle, cancelled: Ban }
const HERO = { pending: 'h-wait', confirmed: 'h-paid', rejected: 'h-red', cancelled: 'h-off' }
const statusText = computed(() => {
  if (p.value?.status !== 'pending') return status.value.label
  return auth.isLandlord ? 'Waiting for you to confirm' : 'Waiting for the landlord'
})
const NET = { mtn: 'MTN', airtel: 'Airtel' }
const initials = (name) => String(name).split(' ').filter(Boolean).map((w) => w[0]).slice(0, 2).join('').toUpperCase() || '?'

// Who it is between: the landlord sees the tenant (and opens them), the tenant sees the landlord
const who = computed(() => {
  if (!p.value) return null
  if (auth.isTenant) return { label: 'Paid to', name: landlordName.value, sub: house.value, to: null }
  const t = tenant.value
  const to = !t ? null : auth.isSuperadmin ? `/admin2026/tenants/${t.id}` : t.propertyId ? `/landlord/tenants/${t.id}` : null
  const sub = auth.isSuperadmin ? [house.value, landlordName.value].filter(Boolean).join(' · ') : house.value
  return { label: 'Paid by', name: tenantName.value, sub, to }
})
const utilityLink = computed(() => {
  const x = p.value
  if (!x || !rental.utilityById(x.utilityId)) return null
  if (auth.isTenant) return `/tenant/utilities/${x.utilityId}`
  if (auth.isSuperadmin) return `/admin2026/utilities/${x.landlordId}/${x.utilityId}`
  return `/landlord/utilities/${x.utilityId}`
})

// ── The receipt: the same picture that is downloaded ──
const { saving, saveUtility, shareUtility, utilityReceipt, canShare } = useReceiptDownload()
const receiptSrc = computed(() => {
  if (p.value?.status !== 'confirmed') return ''
  try {
    return drawReceipt({ id: p.value.id, ...utilityReceipt(p.value) }).toDataURL('image/png')
  } catch {
    return ''
  }
})
const zoom = ref(false)
const onKey = (e) => e.key === 'Escape' && (zoom.value = false)
watch(zoom, (on) => (on ? window.addEventListener('keydown', onKey) : window.removeEventListener('keydown', onKey)))
onUnmounted(() => window.removeEventListener('keydown', onKey))
const receiptError = ref('')
async function download() {
  receiptError.value = ''
  try {
    await saveUtility(p.value)
  } catch (e) {
    receiptError.value = `Could not save the receipt: ${e.message}`
  }
}
async function share() {
  receiptError.value = ''
  try {
    await shareUtility(p.value)
  } catch (e) {
    receiptError.value = `Could not share the receipt: ${e.message}`
  }
}

// ── Landlord: confirm or turn down a tenant's payment ──
const canReview = computed(() => auth.isLandlord && p.value?.status === 'pending')
const rejecting = ref(route.query.reject === '1')
const reason = ref('')
const busy = ref(false)
const error = ref('')
const done = ref('')
function said(text) {
  done.value = text
  scrollPageTo({ top: 0, behavior: 'smooth' })
}
async function confirm() {
  error.value = ''
  busy.value = true
  try {
    await rental.confirmUtilityPayment(p.value.id)
    said(`Confirmed. ${firstName.value} has been told, and the receipt is ready below.`)
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}
async function reject() {
  error.value = ''
  busy.value = true
  try {
    await rental.rejectUtilityPayment(p.value.id, reason.value)
    rejecting.value = false
    said(`Turned down. ${firstName.value} has been told.`)
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}

// ── Tenant: take back a payment still waiting ──
const canCancel = computed(() => auth.isTenant && p.value?.status === 'pending' && p.value.submittedRole === 'tenant')
async function cancel() {
  const x = p.value
  const yes = await askConfirm({
    title: 'Cancel this payment?',
    text: `Your payment of ${formatUGX(x.amount)} for ${x.utilityName} is taken back and your landlord will not confirm it. Cancelling does not return money you have already sent.`,
    confirm: 'Yes, cancel it',
    cancel: 'Keep it',
    action: () => rental.cancelUtilityPayment(x.id),
  })
  if (yes) said('Cancelled. Nothing was paid.')
}

function back() {
  if (window.history.state?.back) return router.back()
  if (auth.isTenant) return router.push({ path: '/tenant/utilities', query: { tab: 'payments' } })
  if (auth.isSuperadmin) return router.push(utilityLink.value ?? '/admin2026/utilities')
  router.push({ path: '/landlord/utilities', query: { tab: 'records' } })
}
</script>

<template>
  <div class="mx-auto max-w-3xl pb-16">
    <div class="mb-4 flex items-center gap-2">
      <button type="button" class="flex h-11 items-center gap-1.5 rounded-2xl bg-white pr-4 pl-3 text-sm font-semibold text-slate-700 shadow-sm ring-1 ring-slate-200 active:scale-95" @click="back">
        <ArrowLeft class="size-[1.1rem]" /> Back
      </button>
      <p v-if="p" class="ml-auto truncate text-xs font-semibold tracking-[0.12em] text-slate-400 uppercase">Utility payment</p>
    </div>

    <template v-if="p">
      <div v-if="done" class="rise mb-4 flex items-start gap-3 rounded-2xl border border-emerald-200 bg-emerald-50 p-4" role="status">
        <CheckCircle2 class="mt-0.5 size-5 shrink-0 text-emerald-600" />
        <p class="min-w-0 flex-1 text-sm text-emerald-900">{{ done }}</p>
        <button type="button" class="rounded-lg p-1 text-emerald-700 hover:bg-emerald-100" aria-label="Dismiss" @click="done = ''"><X class="size-4" /></button>
      </div>

      <div class="up-grid">
        <!-- ── The payment ── -->
        <div class="min-w-0 space-y-5">
          <section class="up-hero rise relative overflow-hidden rounded-3xl p-5 sm:p-7" :class="HERO[p.status] ?? 'h-wait'" data-hero>
            <div class="flex items-center gap-3.5">
              <UtilityIcon :name="p.utilityName" size="lg" class="up-ico" />
              <div class="min-w-0 flex-1">
                <p class="truncate text-lg font-bold">{{ p.utilityName }}</p>
                <p class="text-xs font-semibold tracking-[0.12em] uppercase opacity-80" data-duration>{{ duration || 'Utility payment' }}</p>
              </div>
            </div>
            <p class="mt-4 text-[2.25rem] leading-tight font-extrabold tracking-tight tabular-nums sm:text-[2.75rem]" data-amount>{{ formatUGX(p.amount) }}</p>
            <!-- The days it pays for: one line for each stretch of days in a row -->
            <p v-for="r in runs" :key="r.from" class="mt-1 text-[15px] font-semibold" data-covers>{{ rangeText(r) }}</p>
            <p v-if="!runs.length" class="mt-1 text-[15px] font-semibold" data-covers>—</p>
            <p class="up-status mt-4"><component :is="STATUS_ICON[p.status] ?? Clock" class="size-4" stroke-width="2.4" /> {{ statusText }}</p>

            <div v-if="who" class="up-glass mt-5 flex items-center gap-3 rounded-2xl p-3">
              <span class="up-glass flex size-10 shrink-0 items-center justify-center rounded-xl text-sm font-bold">{{ initials(who.name) }}</span>
              <div class="min-w-0 flex-1">
                <p class="text-[11px] font-semibold tracking-[0.1em] uppercase opacity-75">{{ who.label }}</p>
                <p class="truncate font-semibold">{{ who.name }}</p>
                <p v-if="who.sub" class="truncate text-xs opacity-80">{{ who.sub }}</p>
              </div>
              <RouterLink v-if="who.to" :to="who.to" class="up-chip">Open <ChevronRight class="size-3.5" /></RouterLink>
            </div>
          </section>

          <!-- Landlord: check it, then confirm -->
          <section v-if="canReview" class="sheet rise space-y-4 p-4 sm:p-5" style="--d: 40ms" data-review>
            <p class="flex items-start gap-2.5 rounded-2xl bg-amber-50 p-3.5 text-sm leading-relaxed text-amber-900">
              <Info class="mt-0.5 size-4 shrink-0" />
              <span v-if="p.method === 'mobile_money'">Check your {{ NET[p.network] ?? 'mobile money' }} messages for {{ formatUGX(p.amount) }}<template v-if="p.payerPhone"> from {{ prettyPhone(p.payerPhone) }}</template> before you confirm. The number is typed by the tenant and is not checked.</span>
              <span v-else-if="p.method === 'bank'">Find {{ formatUGX(p.amount) }} on your bank statement ({{ firstName }} sent you the receipt on WhatsApp) before you confirm.</span>
              <span v-else>Confirm only if {{ firstName }} handed you {{ formatUGX(p.amount) }}.</span>
            </p>
            <div v-if="rejecting" class="space-y-3">
              <div>
                <label class="label" for="up-reason">Why <span class="font-normal text-slate-400">(shown to the tenant)</span></label>
                <input id="up-reason" v-model="reason" class="input" maxlength="200" placeholder="e.g. No money came in on that day" />
              </div>
              <div class="grid grid-cols-2 gap-2.5">
                <button type="button" class="btn-secondary h-12 rounded-2xl" :disabled="busy" @click="rejecting = false">Back</button>
                <button type="button" class="up-danger h-12 rounded-2xl" :data-busy="busy" :disabled="busy" @click="reject">{{ busy ? 'Turning down…' : 'Turn it down' }}</button>
              </div>
            </div>
            <div v-else class="grid grid-cols-2 gap-2.5">
              <button type="button" class="up-danger h-12 rounded-2xl" :disabled="busy" @click="rejecting = true">Reject</button>
              <button type="button" class="btn-primary h-12 rounded-2xl" :data-busy="busy" :disabled="busy" @click="confirm"><CheckCircle2 class="size-4" /> {{ busy ? 'Confirming…' : 'Confirm' }}</button>
            </div>
            <p v-if="error" class="form-error" role="alert">{{ error }}</p>
          </section>

          <!-- Tenant: take it back while it waits -->
          <section v-if="p.status === 'pending' && auth.isTenant" class="rise space-y-2.5" style="--d: 40ms">
            <button v-if="canCancel" type="button" class="up-danger h-12 w-full rounded-2xl" @click="cancel">Cancel this payment</button>
            <p class="flex items-center justify-center gap-1.5 text-center text-xs text-slate-400"><ShieldCheck class="size-3.5 shrink-0" /> It counts as soon as your landlord confirms it. You get a notification.</p>
          </section>

          <!-- Confirmed: the receipt itself -->
          <section v-if="p.status === 'confirmed'" class="rise" style="--d: 60ms" data-receipt>
            <h2 class="section-title">Receipt</h2>
            <button v-if="receiptSrc" type="button" class="up-receipt group" aria-label="See the receipt bigger" @click="zoom = true">
              <img :src="receiptSrc" :alt="`Receipt No. ${receiptNumber(p.id)}`" class="block w-full rounded-xl" />
              <span class="up-zoom"><Maximize2 class="size-3.5" /> Tap to see it bigger</span>
            </button>
            <div class="mt-3 grid gap-2.5" :class="canShare && 'grid-cols-2'">
              <button type="button" class="btn-primary h-12 rounded-2xl" :data-busy="saving === p.id" :disabled="Boolean(saving)" @click="download">
                <Loader2 v-if="saving === p.id" class="size-4 animate-spin" /><ImageDown v-else class="size-4" /> {{ saving === p.id ? 'Saving…' : 'Download receipt' }}
              </button>
              <button v-if="canShare" type="button" class="up-wa h-12 rounded-2xl" @click="share"><MessageCircle class="size-4" /> WhatsApp</button>
            </div>
            <p v-if="receiptError" class="form-error mt-2" role="alert">{{ receiptError }}</p>
          </section>
        </div>

        <!-- ── The days and the details ── -->
        <div class="min-w-0 space-y-5">
          <section class="rise" style="--d: 80ms" data-days>
            <h2 class="section-title">Days it pays for</h2>
            <div class="sheet overflow-hidden">
              <dl class="grid grid-cols-2 text-sm">
                <div class="px-4 py-3.5 sm:px-5"><dt class="flex items-center gap-1.5 text-xs text-slate-500"><CalendarRange class="size-3.5" /> From</dt><dd class="mt-0.5 font-semibold text-slate-900" data-from>{{ runs.length ? fullDate(runs[0].from) : '—' }}</dd></div>
                <div class="border-l border-slate-100 px-4 py-3.5 sm:px-5"><dt class="text-xs text-slate-500">To</dt><dd class="mt-0.5 font-semibold text-slate-900" data-to>{{ runs.length ? fullDate(dayAfter(runs.at(-1).to)) : '—' }}</dd></div>
              </dl>
              <p v-if="duration" class="flex items-center gap-2 border-t border-slate-100 px-4 py-3 text-sm text-slate-600 sm:px-5" data-how-long>
                <CalendarDays class="size-4 shrink-0 text-slate-400" /> <span class="min-w-0 flex-1"><strong class="font-semibold text-slate-900">{{ duration }}</strong><template v-if="runs.length > 1"> in {{ runs.length }} parts: days already paid are skipped</template></span>
              </p>
              <ul v-if="runs.length > 1" class="divide-y divide-slate-100 border-t border-slate-100">
                <li v-for="r in runs" :key="r.from" class="flex items-center gap-3 px-4 py-3 sm:px-5">
                  <CalendarRange class="size-4 shrink-0 text-slate-400" />
                  <span class="min-w-0 flex-1 text-sm text-slate-900">{{ rangeText(r) }}</span>
                </li>
              </ul>
            </div>
          </section>

          <section class="rise" style="--d: 100ms">
            <h2 class="section-title">Details</h2>
            <dl class="sheet divide-y divide-slate-100 text-sm" data-details>
              <div v-if="!auth.isTenant" class="up-row"><dt>Tenant</dt><dd>{{ tenantName }}<span v-if="house" class="up-sub">{{ house }}</span></dd></div>
              <div v-if="!auth.isLandlord" class="up-row"><dt>Landlord</dt><dd>{{ landlordName }}</dd></div>
              <div class="up-row"><dt>Utility</dt><dd>{{ p.utilityName }}</dd></div>
              <div v-if="showsMethod(p)" class="up-row" data-paid-with><dt>Paid with</dt><dd>{{ utilityReceiptMethod(p) }}</dd></div>
              <div v-if="showsMethod(p) && p.payerPhone" class="up-row"><dt>Sent from</dt><dd class="tabular-nums">{{ prettyPhone(p.payerPhone) }}</dd></div>
              <div class="up-row"><dt>Date paid</dt><dd>{{ fullDate(p.paidOn) }}</dd></div>
              <div class="up-row"><dt>{{ p.submittedRole === 'landlord' ? 'Recorded by' : 'Sent by' }}</dt><dd>{{ p.submittedRole === 'landlord' ? 'The landlord' : 'The tenant, in the app' }}</dd></div>
              <div v-if="p.status === 'confirmed'" class="up-row"><dt>Confirmed on</dt><dd>{{ fullDate(p.reviewedAt ?? p.createdAt) }}</dd></div>
              <div v-if="p.status === 'confirmed'" class="up-row"><dt>Receipt No.</dt><dd class="font-mono">{{ receiptNumber(p.id) }}</dd></div>
              <div v-if="p.status === 'rejected'" class="up-row"><dt>Turned down</dt><dd>{{ fullDate(p.reviewedAt) }}<span v-if="p.rejectReason" class="up-sub up-sub-red">{{ p.rejectReason }}</span></dd></div>
              <div v-if="p.status === 'cancelled'" class="up-row"><dt>Cancelled</dt><dd>{{ fullDate(p.reviewedAt) }}<span class="up-sub">by the tenant</span></dd></div>
            </dl>
            <p v-if="p.note" class="mt-3 flex items-start gap-2.5 rounded-2xl bg-white p-3.5 text-sm text-slate-700 ring-1 ring-slate-200"><StickyNote class="mt-0.5 size-4 shrink-0 text-slate-400" /> <span class="min-w-0 break-words"><strong class="text-slate-900">Note:</strong> {{ p.note }}</span></p>
          </section>

          <RouterLink v-if="utilityLink" :to="utilityLink" class="btn-secondary rise h-12 w-full rounded-2xl" style="--d: 120ms">Open {{ p.utilityName }}</RouterLink>
        </div>
      </div>
    </template>

    <div v-else class="sheet">
      <EmptyState
        kind="missing"
        :title="rental.loaded ? 'This payment is not here' : 'Loading…'"
        :text="rental.loaded ? 'It may have been removed with its utility. Your list of utility payments has everything there is now.' : ''"
        :to="auth.isTenant ? '/tenant/utilities?tab=payments' : auth.isSuperadmin ? '/admin2026/utilities' : '/landlord/utilities?tab=records'"
        :action="rental.loaded ? 'Back to utility payments' : ''"
      />
    </div>

    <!-- The receipt, big (scrolls sideways on a phone) -->
    <Teleport to="body">
      <Transition name="fade">
        <div v-if="zoom && receiptSrc" class="up-zoom-wrap fixed inset-0 z-[80] overflow-auto overscroll-contain bg-black/90" role="dialog" aria-label="Receipt" @click.self="zoom = false">
          <button type="button" class="fixed top-3 right-3 z-10 flex size-11 items-center justify-center rounded-full bg-white/15 text-white ring-1 ring-white/25 backdrop-blur" aria-label="Close" @click="zoom = false"><X class="size-5" /></button>
          <div class="flex min-h-full w-max min-w-full items-center p-4 pt-16 sm:pt-4" @click.self="zoom = false">
            <img :src="receiptSrc" :alt="`Receipt No. ${receiptNumber(p.id)}`" class="up-zoom-img mx-auto block rounded-lg" />
          </div>
        </div>
      </Transition>
    </Teleport>
  </div>
</template>

<style scoped>
/* Wide screens: the payment and its receipt on the left, the days and details on the right */
.up-grid { display: grid; gap: 1.25rem; }
@media (min-width: 1024px) {
  .up-grid { grid-template-columns: minmax(0, 1.1fr) minmax(0, 1fr); align-items: start; }
}
.up-hero { --color-white: #fff; color: #fff; box-shadow: 0 20px 40px -26px rgb(0 0 0 / 0.6); }
.up-hero::after { content: ''; position: absolute; inset: auto -25% -55% auto; width: 65%; aspect-ratio: 1; border-radius: 9999px; background: rgb(255 255 255 / 0.1); pointer-events: none; }
.h-paid { background: linear-gradient(135deg, #14b8a6, #0f766e 55%, #0a3b38); }
.h-wait { background: linear-gradient(135deg, #f5b544, #d97706 55%, #92400e); }
.h-red { background: linear-gradient(135deg, #f87171, #dc2626 55%, #7f1d1d); }
.h-off { background: linear-gradient(135deg, #64748b, #334155 60%, #1e293b); }
html.dark .up-hero { background: #000000; box-shadow: inset 0 0 0 1px #2a2a2a; }
html.dark .h-paid { border-top: 3px solid #14b8a6; }
html.dark .h-wait { border-top: 3px solid #f59e0b; }
html.dark .h-red { border-top: 3px solid #ef4444; }
html.dark .h-off { border-top: 3px solid #64748b; }
.up-ico { box-shadow: 0 0 0 3px rgb(255 255 255 / 0.35), 0 10px 20px -10px rgb(0 0 0 / 0.6); }
.up-status { display: inline-flex; align-items: center; gap: 0.45rem; border-radius: 9999px; padding: 0.4rem 0.85rem; font-size: 0.875rem; font-weight: 700; background: rgb(255 255 255 / 0.2); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.3); }
.up-glass { position: relative; z-index: 1; background: rgb(255 255 255 / 0.14); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.2); }
html.dark .up-glass { background: rgb(255 255 255 / 0.08); }
.up-chip { display: inline-flex; flex-shrink: 0; align-items: center; gap: 0.15rem; height: 2.1rem; border-radius: 9999px; padding: 0 0.75rem; font-size: 0.75rem; font-weight: 700; color: #0a3b38; background: #fff; }

.up-receipt { position: relative; display: block; width: 100%; border-radius: 1.1rem; padding: 0.5rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 16px 34px -26px rgb(15 23 42 / 0.55); transition: box-shadow 0.15s ease; }
.up-receipt:hover { box-shadow: inset 0 0 0 1.5px var(--color-brand-300), 0 16px 34px -26px rgb(15 23 42 / 0.55); }
.up-receipt img { box-shadow: 0 0 0 1px rgb(15 23 42 / 0.06); }
.up-zoom { display: flex; align-items: center; justify-content: center; gap: 0.35rem; padding: 0.55rem 0 0.1rem; font-size: 0.75rem; font-weight: 600; color: var(--color-slate-500); }
.up-receipt:hover .up-zoom { color: var(--color-brand-700); }
/* Big enough to read on a phone (it scrolls sideways there), the screen's width on a computer, never past its own size */
.up-zoom-img { width: min(1600px, max(820px, calc(100vw - 2rem))); max-width: none; box-shadow: 0 30px 60px -30px rgb(0 0 0 / 0.8); }

.up-row { display: flex; align-items: flex-start; justify-content: space-between; gap: 1rem; padding: 0.8rem 1rem; }
.up-row dt { flex-shrink: 0; color: var(--color-slate-500); }
.up-row dd { min-width: 0; text-align: right; font-weight: 600; color: var(--color-slate-900); overflow-wrap: anywhere; }
.up-sub { display: block; font-size: 0.75rem; font-weight: 400; color: var(--color-slate-500); }
.up-sub.up-sub-red { color: var(--color-red-600); }
.up-danger { display: inline-flex; align-items: center; justify-content: center; gap: 0.4rem; font-weight: 600; color: #b91c1c; background: #fef2f2; box-shadow: inset 0 0 0 1px #fecaca; }
html.dark .up-danger { color: #fca5a5; background: #000000; box-shadow: inset 0 0 0 1px rgb(248 113 113 / 0.35); }
.up-wa { display: inline-flex; align-items: center; justify-content: center; gap: 0.45rem; font-weight: 600; color: #fff; background: linear-gradient(135deg, #25d366, #128c4a); box-shadow: 0 10px 22px -14px rgb(18 140 74 / 0.9); }
.up-wa:active { transform: scale(0.98); }
.fade-enter-active, .fade-leave-active { transition: opacity 0.2s ease; }
.fade-enter-from, .fade-leave-to { opacity: 0; }
</style>
