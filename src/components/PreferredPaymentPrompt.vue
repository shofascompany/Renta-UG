<script setup>
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { CircleCheckBig, Wallet } from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import { TENANT_PAY_METHODS, TENANT_PAY_METHOD_IDS } from '@/lib/payMethods'
import { onboarding } from '@/lib/onboarding'
import BaseModal from './BaseModal.vue'

// Onboarding: a tenant is asked once how they prefer to pay rent (mobile money or bank). It is saved on their
// profile (Settings → Account shows it and lets them change it) and the Pay page opens on it.
// Asked only when the database has the column (database/68) and nothing is chosen yet, and only on a quiet page.
// The welcome screens (OnboardingTour) ask it first; skipped there, it is asked the next time the app is opened.
const props = defineProps({ allowed: Boolean })
const auth = useAuthStore()

const open = ref(false)
const choice = ref('')
const busy = ref(false)
const error = ref('')
const done = ref(false)
const needed = computed(() => auth.isTenant && auth.profile && 'preferred_payment' in auth.profile && !TENANT_PAY_METHOD_IDS.includes(auth.profile.preferred_payment))

// Closed without choosing: asked again the next time the app is opened, not straight away
let dismissed = false
watch(open, (v) => {
  if (!v && needed.value) dismissed = true
})
let timer = null
function tick() {
  if (open.value || dismissed || onboarding.askedPayment || !needed.value || !props.allowed || document.visibilityState !== 'visible' || document.querySelector('[role=dialog]')) return
  choice.value = ''
  open.value = true
}
onMounted(() => {
  timer = setInterval(tick, 1500)
  tick()
})
onBeforeUnmount(() => clearInterval(timer))

async function save() {
  if (!choice.value || busy.value) return
  busy.value = true
  error.value = ''
  try {
    await auth.setPreferredPayment(choice.value)
    done.value = true
    setTimeout(() => ((open.value = false), (done.value = false)), 1400)
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <BaseModal v-model="open" center bare width="max-w-sm" title="How do you prefer to pay?">
    <div v-if="done" class="py-6 text-center" role="status">
      <CircleCheckBig class="mx-auto size-12 text-emerald-600" />
      <p class="mt-3 text-lg font-bold text-slate-900">Saved</p>
      <p class="mt-1 text-sm text-slate-500">You can change it any time in Settings → Account.</p>
    </div>
    <div v-else class="pt-2">
      <span class="pref-ico mx-auto flex size-14 items-center justify-center rounded-2xl"><Wallet class="size-7" /></span>
      <h2 class="mt-4 text-center text-xl font-bold text-slate-900">How do you prefer to pay rent?</h2>
      <p class="mt-1 text-center text-sm text-slate-500">Your Pay page will open on this. You can change it later.</p>

      <div class="mt-5 space-y-2.5" role="radiogroup" aria-label="Preferred way to pay">
        <button
          v-for="m in TENANT_PAY_METHODS"
          :key="m.id"
          type="button"
          role="radio"
          :aria-checked="choice === m.id"
          class="pref-opt flex w-full items-center gap-3 rounded-2xl p-3.5 text-left transition"
          :class="choice === m.id && 'pref-on'"
          @click="choice = m.id"
        >
          <span class="flex size-11 shrink-0 items-center justify-center rounded-xl bg-brand-50 text-brand-700"><component :is="m.icon" class="size-5" /></span>
          <span class="min-w-0 flex-1">
            <span class="block font-semibold text-slate-900">{{ m.label }}</span>
            <span class="block text-xs text-slate-500">{{ m.hint }}</span>
          </span>
        </button>
      </div>

      <p v-if="error" class="form-error mt-4" role="alert">{{ error }}</p>
      <button type="button" class="btn-primary mt-5 h-12 w-full" :data-busy="busy" :disabled="!choice || busy" @click="save">{{ busy ? 'Saving…' : 'Save' }}</button>
    </div>
  </BaseModal>
</template>

<style scoped>
.pref-ico { color: #fff; background: linear-gradient(140deg, #14b8a6, #0f766e); box-shadow: 0 12px 26px -12px rgb(15 118 110 / 0.8); }
.pref-opt { background: var(--color-white); box-shadow: inset 0 0 0 1.5px var(--color-slate-200); }
.pref-opt:hover { box-shadow: inset 0 0 0 1.5px var(--color-slate-400); }
.pref-on, .pref-on:hover { box-shadow: inset 0 0 0 2px var(--color-brand-600); background: var(--color-brand-50); }
</style>
