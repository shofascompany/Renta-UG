<script setup>
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { MailCheck, ShieldCheck } from '@lucide/vue'
import BaseModal from '@/components/BaseModal.vue'

// Main admin: something that can't be undone needs a code that the server emails to the owner first.
//   1. ask   (#intro slot) → "Email me the code" calls request() → { sentTo, minutes }
//   2. enter the digits    → confirm(code) does the work; it may take a while (busyText)
//   3. done  (#done slot, gets the result of confirm)
const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  title: { type: String, required: true },
  doneTitle: { type: String, default: 'Done' },
  digits: { type: Number, required: true }, // 6, 8, 10 or 20
  request: { type: Function, required: true },
  confirm: { type: Function, required: true },
  confirmLabel: { type: String, default: 'Confirm' },
  busyText: { type: String, default: 'Working…' },
  icon: { type: [Object, Function], default: ShieldCheck },
  canAsk: { type: Boolean, default: true }, // false: something must be chosen in #intro first (askHint says what)
  askHint: { type: String, default: '' },
  wide: Boolean, // room for a list in #intro
})
const emit = defineEmits(['done'])

const step = ref('ask') // ask → enter → done
const sentTo = ref('')
const minutes = ref(15)
const typed = ref('')
const error = ref('')
const busy = ref('')
const result = ref(null)
const wait = ref(0)
const input = ref(null)
let timer = null

const group = computed(() => (props.digits === 6 ? 3 : props.digits % 5 === 0 && props.digits <= 10 ? 5 : 4))
const shown = computed(() => typed.value.replace(new RegExp(`(\\d{${group.value}})(?=\\d)`, 'g'), '$1 '))
const placeholder = computed(() => '0'.repeat(props.digits).replace(new RegExp(`(\\d{${group.value}})(?=\\d)`, 'g'), '$1 '))
const ready = computed(() => typed.value.length === props.digits)

watch(open, (v) => {
  if (!v || busy.value) return
  step.value = 'ask'
  typed.value = ''
  error.value = ''
  result.value = null
  sentTo.value = ''
  countdown(0)
})

function countdown(s) {
  clearInterval(timer)
  wait.value = s
  if (s > 0) timer = setInterval(() => (--wait.value <= 0 ? clearInterval(timer) : null), 1000)
}
onBeforeUnmount(() => clearInterval(timer))

function toEnter() {
  step.value = 'enter'
  nextTick(() => input.value?.focus())
}

function onInput(e) {
  typed.value = e.target.value.replace(/\D/g, '').slice(0, props.digits)
  e.target.value = shown.value
  error.value = ''
  if (ready.value) submit()
}

async function ask() {
  busy.value = 'request'
  error.value = ''
  try {
    const res = await props.request()
    sentTo.value = res.sentTo
    minutes.value = res.minutes ?? 15
    typed.value = ''
    countdown(60)
    toEnter()
  } catch (e) {
    const s = e.message.match(/in (\d+) seconds/)
    if (s) {
      countdown(Number(s[1])) // a code was sent a moment ago: they can type it
      toEnter()
    } else error.value = e.message
  } finally {
    busy.value = ''
  }
}

async function submit() {
  if (!ready.value || busy.value) return
  busy.value = 'confirm'
  error.value = ''
  try {
    result.value = await props.confirm(typed.value)
    step.value = 'done'
    countdown(0)
    emit('done', result.value)
  } catch (e) {
    error.value = e.message
    if (/Too many|expired/i.test(e.message)) {
      typed.value = ''
      countdown(0)
    }
  } finally {
    busy.value = ''
  }
}
</script>

<template>
  <BaseModal v-model="open" :title="step === 'done' ? doneTitle : title" :width="wide ? 'max-w-lg' : 'max-w-md'">
    <!-- 1. Why a code is needed -->
    <div v-if="step === 'ask'" class="text-center">
      <span class="icon-disc disc-solid mx-auto size-14 rounded-2xl"><component :is="icon" class="size-7" /></span>
      <slot name="intro" />
      <p v-if="error" class="form-error mt-4 text-left" role="alert">{{ error }}</p>
      <button type="button" class="btn-primary mt-5 h-12 w-full" :disabled="Boolean(busy) || !canAsk" :data-busy="busy === 'request'" @click="ask">
        <MailCheck class="size-4.5" /> {{ canAsk || !askHint ? `Email me the ${digits}-digit code` : askHint }}
      </button>
    </div>

    <!-- 2. Type the code from the email -->
    <div v-else-if="step === 'enter'">
      <div class="flex items-start gap-3 rounded-2xl bg-brand-50 p-3.5">
        <MailCheck class="mt-0.5 size-5 shrink-0 text-brand-700" />
        <p class="text-sm text-slate-700">
          <template v-if="sentTo">We sent a {{ digits }}-digit code to <b class="whitespace-nowrap">{{ sentTo }}</b>.</template>
          <template v-else>A code was already sent to the owner's email.</template>
          It works for {{ minutes }} minutes, once.
        </p>
      </div>
      <label for="email-code" class="mt-5 block text-sm font-medium text-slate-700">Code from the email</label>
      <input
        id="email-code"
        ref="input"
        class="input code-input mt-1.5 h-14 text-center font-mono text-lg tabular-nums"
        :value="shown"
        inputmode="numeric"
        autocomplete="one-time-code"
        :placeholder="placeholder"
        :maxlength="digits + Math.ceil(digits / group)"
        :disabled="busy === 'confirm'"
        @input="onInput"
        @keydown.enter.prevent="submit"
      />
      <div class="mt-2 flex items-center justify-between text-xs text-slate-500">
        <span class="tabular-nums">{{ typed.length }} / {{ digits }} digits</span>
        <button v-if="wait <= 0" type="button" class="font-semibold text-brand-700 hover:underline" :disabled="Boolean(busy)" @click="ask">Send a new code</button>
        <span v-else class="tabular-nums">New code in {{ wait }} s</span>
      </div>
      <div class="progress mt-2" aria-hidden="true"><span :style="{ width: `${(typed.length / digits) * 100}%` }" /></div>
      <p v-if="error" class="form-error mt-4" role="alert">{{ error }}</p>
      <button type="button" class="btn-primary mt-5 h-12 w-full" :disabled="!ready || Boolean(busy)" :data-busy="busy === 'confirm'" @click="submit">
        {{ busy === 'confirm' ? busyText : confirmLabel }}
      </button>
    </div>

    <!-- 3. Done -->
    <div v-else>
      <slot name="done" :result="result" :close="() => (open = false)" />
    </div>
  </BaseModal>
</template>

<style scoped>
.code-input { letter-spacing: 0.08em; }
.code-input::placeholder { color: var(--color-slate-300); }
.progress { height: 4px; border-radius: 999px; background: var(--color-slate-100); overflow: hidden; }
.progress span { display: block; height: 100%; border-radius: inherit; background: linear-gradient(90deg, #14b8a6, #0f766e); transition: width 0.15s ease; }
</style>
