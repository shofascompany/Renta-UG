<script setup>
import { computed, onBeforeUnmount, onMounted, ref, useSlots } from 'vue'
import { useAuthStore } from '@/stores/auth'
import { googleAvailable, googleButtonShown, prepareGoogle, releaseGoogle } from '@/lib/googleSignIn'

// "Continue with Google": Google's own button (it opens Google's sign-in popup), then the Renta server checks the
// result before anyone is signed in.
//   mode 'signin' → signs in / creates the account. Emits 'done' ({ status }) or 'link-required' ({ email }).
//   mode 'link'   → Settings: links Google to the signed-in account. Emits 'done' ({ email }).
//   mode 'capture' → a tenant finishing the account their landlord set up: gives their Google email. Emits 'done'
//                   ({ email }); Google is linked when the account is finished (auth.completeTenantAccount).
//   mode 'room'   → a room's sign-in page (prop `room`: its code): only the tenant who lives there. Emits 'done'
//                   ({ status: 'signed_in' | 'changed' }) or 'link-required' ({ email }); anyone else sees why not.
// Closing Google's popup changes nothing: the button simply stays.
// Loading (Google's button on its way, or signing in): four dots in Google's colours, no words on screen.
// Not set up yet (no VITE_GOOGLE_CLIENT_ID): a placeholder in Google's style that says so when tapped.
// In the store app (Capacitor) there is no Google button at all: Google refuses sign-in there.
// Slot "beside": another button in the same row (e.g. Scan to connect). Messages go under the whole row.
const props = defineProps({
  mode: { type: String, default: 'signin' },
  context: { type: String, default: 'signin' }, // Google's wording in its popup: signin | signup | use
  disabled: { type: Boolean, default: false },
  terms: { type: Boolean, default: true }, // "continuing creates your account; you agree to…"
  room: { type: String, default: '' }, // mode 'room': the room's code
})
const emit = defineEmits(['done', 'link-required', 'busy'])
const auth = useAuthStore()
const slots = useSlots()

const shown = googleButtonShown()
const available = googleAvailable()
const row = ref(null)
const holder = ref(null)
const state = ref(available ? 'loading' : 'off') // loading | ready | unavailable | off (not set up)
const busy = ref(false)
const error = ref('')
const notOn = ref(false) // the placeholder was tapped
// Read out by screen readers only: on screen the dots say it
const busyLabel = computed(() => ({ link: 'Linking Google…', capture: 'Getting your Google email…' })[props.mode] ?? 'Signing you in with Google…')

// Google's button has a fixed width (200–400 px). Alone it fills its space; with a button beside it, half the row.
// Google's frame reaches 10 px past each side of its button (room for its focus ring), so the gap is 10 px: the frame
// then never lies over the button beside it.
const GAP = 10
const width = ref(0)
const beside = () => Boolean(slots.beside)
const cellStyle = computed(() => (beside() ? { minWidth: `${width.value || 200}px` } : null))

let gis = null
let observer = null
let renderedWidth = 0
let resizeTimer = null

function measure() {
  if (!row.value) return
  const space = row.value.clientWidth
  const next = Math.round(Math.max(200, Math.min(400, beside() ? (space - GAP) / 2 : space)))
  if (!width.value || Math.abs(next - width.value) >= 8) width.value = next
  render()
}

function render() {
  if (!gis || !holder.value || !width.value) return
  if (width.value === renderedWidth && holder.value.childElementCount) return
  renderedWidth = width.value
  holder.value.replaceChildren()
  gis.renderButton(holder.value, {
    type: 'standard',
    theme: document.documentElement.classList.contains('dark') ? 'filled_black' : 'outline',
    // 'medium' (32 px): Google never turns a medium button into "Continue as <name>" with the person's picture, so it
    // always says "Continue with Google" (a large one does, for someone already signed in to Google)
    size: 'medium',
    text: 'continue_with', // "Continue with Google"
    shape: 'pill',
    logo_alignment: 'left',
    locale: 'en',
    width: width.value,
  })
}

async function onCredential(credential) {
  if (!credential || busy.value || props.disabled) return // a second tap while the first is running does nothing
  busy.value = true
  error.value = ''
  emit('busy', true)
  let keepBusy = false
  try {
    if (props.mode === 'link') {
      emit('done', await auth.linkGoogle(credential))
    } else if (props.mode === 'capture') {
      emit('done', await auth.googleCapture(credential))
    } else if (props.mode === 'room') {
      const res = await auth.roomGoogleSignIn(props.room, credential)
      if (res.status === 'link_required') emit('link-required', { email: res.email })
      else {
        keepBusy = true // the page moves on: the dashboard, or back to the room's welcome page
        emit('done', res)
      }
    } else {
      const res = await auth.googleSignIn(credential)
      if (res.status === 'link_required') emit('link-required', { email: res.email })
      else {
        keepBusy = true // the page moves on to the dashboard
        emit('done', res)
      }
    }
  } catch (e) {
    error.value = e?.message || 'Google sign-in did not work. Please try again, or use your email.'
  } finally {
    if (!keepBusy) {
      busy.value = false
      emit('busy', false)
    }
  }
}

onMounted(async () => {
  if (!shown) return
  measure()
  observer = new ResizeObserver(() => {
    clearTimeout(resizeTimer)
    resizeTimer = setTimeout(measure, 150)
  })
  if (row.value) observer.observe(row.value)
  if (!available) return
  try {
    gis = await prepareGoogle(onCredential)
    state.value = 'ready'
    render()
  } catch {
    state.value = 'unavailable'
  }
})
onBeforeUnmount(() => {
  releaseGoogle(onCredential)
  observer?.disconnect()
  clearTimeout(resizeTimer)
})
</script>

<template>
  <div v-if="shown || $slots.beside" class="w-full">
    <div ref="row" class="gbtn-row">
      <div v-if="shown" class="gbtn-cell" :class="$slots.beside ? 'shrink-0' : 'flex-1'" :style="cellStyle">
        <!-- Set up: Google's own button -->
        <div v-if="available" class="gbtn" :class="{ 'is-off': busy || disabled, 'is-busy': busy }">
          <div ref="holder" class="gbtn-holder" :aria-hidden="busy" />
          <div v-if="state === 'loading'" class="gbtn-skeleton" aria-hidden="true" data-google-loading>
            <span class="gbtn-dots"><span v-for="n in 4" :key="n" /></span>
          </div>
          <div v-if="busy" class="gbtn-busy" role="status" aria-live="polite" data-google-busy>
            <span class="gbtn-dots" aria-hidden="true"><span v-for="n in 4" :key="n" /></span>
            <span class="sr-only">{{ busyLabel }}</span>
          </div>
        </div>
        <!-- Not set up yet: the same look, and it says so -->
        <button v-else type="button" class="gbtn-placeholder" :disabled="disabled" @click="notOn = true">
          <svg viewBox="0 0 48 48" class="size-[18px] shrink-0" aria-hidden="true">
            <path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z" />
            <path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z" />
            <path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z" />
            <path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z" />
          </svg>
          <span class="truncate">Continue with Google</span>
        </button>
      </div>
      <slot name="beside" />
    </div>
    <p v-if="notOn" class="mt-2.5 text-center text-xs text-slate-500" role="status">
      Continue with Google isn't switched on yet. Please use your email for now.
    </p>
    <p v-if="state === 'unavailable'" class="mt-2 text-center text-xs text-slate-500">
      Google sign-in couldn't load right now. Check your internet connection, or use your email.
    </p>
    <p v-if="error" class="form-error mt-3" role="alert">{{ error }}</p>
    <p v-if="available && terms && mode === 'signin' && state !== 'unavailable'" class="mt-2.5 text-center text-xs leading-relaxed text-slate-500">
      New to Renta? Continuing with Google creates your account, and you agree to the
      <RouterLink to="/terms?for=tenant&only=1" target="_blank" class="font-medium text-brand-700">Terms</RouterLink> and
      <RouterLink to="/privacy?for=tenant&only=1" target="_blank" class="font-medium text-brand-700">Privacy policy</RouterLink>.
    </p>
  </div>
</template>

<style scoped>
.gbtn-row { display: flex; align-items: center; gap: 10px; }
.gbtn-cell { min-width: 0; }
.gbtn { position: relative; min-height: 36px; }
.gbtn-holder { display: flex; justify-content: center; align-items: center; min-height: 36px; color-scheme: normal; }
/* Google's frame is 20 px wider than its button (10 px each side, pulled back with negative margins). The site-wide
   "nothing wider than the screen" rule (main.css: iframe { max-width: 100% }) squeezed it to the button's width,
   which cut off the right end of the button. Its own width is always kept here. */
.gbtn-holder :deep(iframe) { max-width: none; }
/* Same height as Google's button while its script loads, so nothing jumps */
.gbtn-skeleton {
  position: absolute; inset: 2px 0; margin: 0 auto; max-width: 400px; display: flex; align-items: center; justify-content: center;
  border-radius: 999px; background: #fff; box-shadow: inset 0 0 0 1px #dadce0;
}
/* Busy or disabled: the button can't be pressed again */
.is-off .gbtn-holder { pointer-events: none; opacity: 0.35; }
/* Signing in: only the dots, on a solid button (Google's own words must not show through) */
.is-busy .gbtn-holder { visibility: hidden; }
.gbtn-busy {
  position: absolute; inset: 2px 0; margin: 0 auto; max-width: 400px; display: flex; align-items: center; justify-content: center;
  border-radius: 999px; background: #fff; box-shadow: inset 0 0 0 1px #dadce0; cursor: wait;
}
/* Loading, without words: Google's four colours bouncing one after another */
.gbtn-dots { display: inline-flex; align-items: center; gap: 6px; height: 14px; }
.gbtn-dots > span { width: 7px; height: 7px; border-radius: 999px; animation: gbtn-dot 1s ease-in-out infinite; }
.gbtn-dots > span:nth-child(1) { background: #4285f4; }
.gbtn-dots > span:nth-child(2) { background: #ea4335; animation-delay: 0.12s; }
.gbtn-dots > span:nth-child(3) { background: #fbbc05; animation-delay: 0.24s; }
.gbtn-dots > span:nth-child(4) { background: #34a853; animation-delay: 0.36s; }
@keyframes gbtn-dot {
  0%, 60%, 100% { transform: translateY(0); }
  30% { transform: translateY(-5px); }
}
/* Google's outline style (light), medium size: 32 px tall pill, grey border, the G on the left */
.gbtn-placeholder {
  display: flex; align-items: center; justify-content: center; gap: 8px;
  width: 100%; max-width: 400px; height: 32px; margin: 2px auto; padding: 0 10px;
  border-radius: 999px; border: 1px solid #dadce0; background: #fff;
  font-size: 14px; font-weight: 500; color: #1f1f1f; white-space: nowrap;
  transition: background-color 0.15s ease, border-color 0.15s ease;
}
.gbtn-placeholder:hover { background: #f8fafd; border-color: #d2e3fc; }
.gbtn-placeholder:disabled { opacity: 0.4; pointer-events: none; }
/* Less movement wanted: the dots only fade in turn */
@media (prefers-reduced-motion: reduce) { .gbtn-dots > span { animation-name: gbtn-dot-fade; animation-duration: 1.2s; } }
@keyframes gbtn-dot-fade { 50% { opacity: 0.3; } }
</style>

<!-- Not scoped on purpose: :global(html.dark) inside a scoped block would hit the whole page -->
<style>
html.dark .gbtn-busy,
html.dark .gbtn-skeleton { background: #131314; box-shadow: inset 0 0 0 1px #8e918f; }
html.dark .gbtn-placeholder { background: #131314; border-color: #8e918f; color: #e3e3e3; }
html.dark .gbtn-placeholder:hover { background: #1f1f20; }
</style>
