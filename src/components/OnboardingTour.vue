<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  ArrowLeft, ArrowRight, Sparkles, Wallet, ShieldCheck, Camera, HardDrive, BellRing, Check, Loader2, Smartphone, Download, Zap,
  LogIn, BellDot, Phone, CircleCheck,
} from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import LogoMark from './LogoMark.vue'
import PhoneInput from './PhoneInput.vue'
import { onboarding, isOnboardingDue, markOnboarded, markWelcomed, isWelcomed, welcomeSlides, tourSteps } from '@/lib/onboarding'
import { TENANT_PAY_METHODS, TENANT_PAY_METHOD_IDS } from '@/lib/payMethods'
import { permissionState, askPermission } from '@/lib/devicePermissions'
import { scrollPageTo, pageScrollY } from '@/lib/pageScroll'
import { isValidPhone, toE164 } from '@/lib/phone'
import {
  isAndroidPhone, insideApp, rememberedInstalled, confirmedInstalled, canInstallNow, onInstallEvent, promptInstall, waitForInstallable,
} from '@/lib/installApp'

// The first sign-in on this device (lib/onboarding.js): welcome screens, then a guided tour that lights up the
// real buttons, page by page. It waits for a normal page (allowed: not paying, setting up, connecting or leaving).
// Finished or skipped: not shown again on this kind of device. Help & support can show it again.
// A landlord without an active subscription (tour-later) sees the welcome screens; the tour waits until they subscribe.
// Welcome screens, in order:
//   phone    accounts made with Google that have no phone number yet: "Your phone number" (saved on the profile).
//            Until it is saved, it is asked again (on its own) each time the app is opened.
//   info     the role's slides (lib/onboarding.js)
//   pay      tenants: "Which payment method is easier for you?" (saved on the profile, as PreferredPaymentPrompt does)
//   perms    a checklist: camera, storage, notifications (lib/devicePermissions.js); left out when nothing is left to allow
//   install  Android phones only, in the browser: an Install button while the app is not on this phone; once it is,
//            "Open the Renta UG app for a better experience" (words only, no button)
const props = defineProps({ allowed: Boolean, tourLater: Boolean })
const auth = useAuthStore()
const route = useRoute()
const router = useRouter()

const stage = ref(null) // null | 'welcome' | 'tour'
const showing = computed(() => Boolean(stage.value) && props.allowed)
const firstName = computed(() => (auth.profile?.full_name ?? '').trim().split(/\s+/)[0] ?? '')
const slides = computed(() => welcomeSlides(auth.role, firstName.value))
const steps = computed(() => tourSteps(auth.role))

// Welcome screens (the list is set when they open, so a saved choice doesn't move the screens around)
const screens = ref([])
const slide = ref(0)
const screen = computed(() => screens.value[slide.value] ?? { kind: 'info', i: 0 })
const info = computed(() => slides.value[screen.value.i] ?? slides.value[0])
const lastSlide = computed(() => slide.value >= screens.value.length - 1)
const welcomeBtn = ref(null)

const needsPayment = () =>
  auth.isTenant && auth.profile && 'preferred_payment' in auth.profile && !TENANT_PAY_METHOD_IDS.includes(auth.profile.preferred_payment)
// An account made with Google has no phone number yet (database/75: auth_provider)
const needsPhone = () => auth.profile?.auth_provider === 'google' && !String(auth.profile?.phone ?? '').trim()

// full: the welcome screens (then the tour) · phone: only the phone number screen (the rest was already seen)
const runMode = ref('full')

function buildScreens() {
  const list = []
  if (needsPhone()) {
    list.push({ kind: 'phone' })
    onboarding.askedPhone = true
  }
  phone.value = ''
  phoneSaved.value = false
  phoneError.value = ''
  if (runMode.value === 'phone') return (screens.value = list)
  list.push(...slides.value.map((_, i) => ({ kind: 'info', i })))
  if (needsPayment()) {
    list.push({ kind: 'pay' })
    onboarding.askedPayment = true
  }
  list.push({ kind: 'perms' })
  if (isAndroidPhone() && !insideApp()) list.push({ kind: 'install' })
  screens.value = list
  pay.value = ''
  paySaved.value = false
  payError.value = ''
  install.value = 'idle'
  checkInstalled()
  // Nothing left to allow: that screen is left out (if not reached yet)
  checkPerms().then(() => perms.every((p) => !askable(p)) && drop('perms'))
}
function drop(kind) {
  const i = screens.value.findIndex((s) => s.kind === kind)
  if (i > slide.value) screens.value = screens.value.filter((_, n) => n !== i)
}

// ── phone: accounts made with Google ──
const phone = ref('') // "+256772123456" (PhoneInput)
const phoneSaved = ref(false)
const phoneBusy = ref(false)
const phoneError = ref('')
// Moving on is only possible once the number is saved (Skip / Not now close the screens; it is asked again next time)
const phoneBlocks = computed(() => screen.value.kind === 'phone' && !phoneSaved.value)
// Typing again after saving: the new number is saved on Next
watch(phone, () => {
  phoneError.value = ''
  phoneSaved.value = false
})
async function savePhone() {
  phoneError.value = ''
  if (!phone.value) return void (phoneError.value = 'Enter your phone number.')
  const e164 = toE164(phone.value)
  if (!isValidPhone(phone.value) || !e164) return void (phoneError.value = 'Enter a valid phone number, for example 772 123 456.')
  phoneBusy.value = true
  try {
    await auth.setPhone(e164)
    phoneSaved.value = true
    return true
  } catch (e) {
    phoneError.value = e.message || 'Could not save your phone number. Check your connection and try again.'
    return false
  } finally {
    phoneBusy.value = false
  }
}

// ── pay: which payment method is easier ──
const pay = ref('')
const paySaved = ref(false)
const payBusy = ref(false)
const payError = ref('')
function choosePay(id) {
  pay.value = id
  paySaved.value = false
  payError.value = ''
}

// ── perms: camera, storage, notifications ──
const perms = reactive([
  { id: 'camera', icon: Camera, title: 'Camera', text: 'To scan room QR codes', blocked: 'Blocked: allow the camera in your browser’s site settings.', state: 'checking', busy: false },
  { id: 'storage', icon: HardDrive, title: 'Storage', text: 'To save your receipts and reports on this phone', blocked: 'Storage isn’t available: free up some space on your phone, or allow this site to save data in your browser’s settings.', state: 'checking', busy: false },
  { id: 'notifications', icon: BellRing, title: 'Notifications', text: 'Payment confirmations and rent reminders', blocked: 'Blocked: allow notifications in your browser’s site settings.', state: 'checking', busy: false },
])
// Can still be asked (storage can be asked again: the browser may say yes later)
const askable = (p) => p.state === 'prompt' || p.state === 'checking' || (p.id === 'storage' && p.state === 'denied')
const permsDone = computed(() => perms.filter((p) => p.state === 'granted').length)
const checkPerms = () => Promise.all(perms.map(async (p) => (p.state = await permissionState(p.id))))
async function allow(p) {
  if (p.busy) return
  p.busy = true
  try {
    p.state = await askPermission(p.id)
    // Chrome allows storage once notifications are on: if it said no before, ask again (Chrome asks nobody)
    const s = perms.find((x) => x.id === 'storage')
    if (p.id === 'notifications' && p.state === 'granted' && s.state === 'denied') s.state = await askPermission('storage')
  } finally {
    p.busy = false
  }
}

// ── install: Android phones, in the browser ──
// Not installed: the Install button. Installed (the browser said so): "Open in the app for a better experience",
// words only. A browser that offers to install it again (beforeinstallprompt) means it is not on this phone.
const install = ref('idle') // idle | busy | done | hint (the browser didn't offer it: say how)
const appInstalled = ref(false)
function checkInstalled() {
  appInstalled.value = !canInstallNow() && rememberedInstalled()
  confirmedInstalled().then((yes) => yes === true && !canInstallNow() && (appInstalled.value = true))
}
const stopInstallEvents = onInstallEvent((what) => {
  if (what === 'installed') {
    appInstalled.value = true
    install.value = 'idle'
  } else if (what === 'available') {
    appInstalled.value = false
    if (install.value === 'hint') install.value = 'idle'
  }
})
async function installApp() {
  if (install.value === 'busy' || install.value === 'done') return
  install.value = 'busy'
  // The browser shows its install question only right after a tap: ask at once when it is ready, or wait a
  // moment for it (it gets ready shortly after the page loads)
  if (!canInstallNow() && !(await waitForInstallable(2500))) {
    if ((await confirmedInstalled()) === true) {
      appInstalled.value = true
      install.value = 'idle'
    } else install.value = 'hint'
    return
  }
  const outcome = await promptInstall().catch(() => 'unavailable')
  install.value = outcome === 'accepted' ? 'done' : outcome === 'unavailable' ? 'hint' : 'idle'
}

const busy = computed(() => payBusy.value || phoneBusy.value)
const ctaLabel = computed(() => {
  if (screen.value.kind === 'phone' && !phoneSaved.value) return phoneBusy.value ? 'Saving…' : 'Save and continue'
  if (screen.value.kind === 'pay' && pay.value && !paySaved.value) return payBusy.value ? 'Saving…' : 'Save and continue'
  if (!lastSlide.value) return 'Next'
  return runMode.value === 'phone' || props.tourLater ? 'Done' : 'Show me around'
})

// Guided tour
const stepIndex = ref(0)
const step = computed(() => steps.value[stepIndex.value])
const isLast = computed(() => stepIndex.value === steps.value.length - 1)
const progress = computed(() => Math.round(((stepIndex.value + 1) / steps.value.length) * 100))
const rect = ref(null) // the lit-up box on screen, or null (the card sits in the middle)
const cardStyle = ref({})
const moving = ref(false) // the light glides to the next button
const cardEl = ref(null)
const nextBtn = ref(null)
const root = ref(null)
let target = null
let tourPath = '' // the page the current step is on: going anywhere else ends the tour
let runId = 0
let raf = 0
let replayWanted = false

watch(stage, (s) => (onboarding.active = Boolean(s)), { immediate: true }) // other pop-ups wait meanwhile

const atHome = () => route.path.replace(/\/$/, '') === (auth.isLandlord ? '/landlord' : '/tenant')

function maybeStart() {
  const id = auth.user?.id
  if (stage.value || !props.allowed || !id) return
  if (replayWanted) {
    replayWanted = false
    return open('full')
  }
  if (!isOnboardingDue(id)) return askPhone()
  // The welcome screens were seen before the subscription: the tour starts once there is one, from the dashboard
  if (isWelcomed(id)) return props.tourLater || !atHome() ? askPhone() : startTour()
  open('full')
}
// The phone number is still missing (Skip / Not now): asked on its own, once each time the app is opened
function askPhone() {
  if (!onboarding.askedPhone && needsPhone()) open('phone')
}
function open(mode) {
  runMode.value = mode
  slide.value = 0
  buildScreens()
  if (screens.value.length) stage.value = 'welcome'
}
watch(() => [props.allowed, auth.user?.id, props.tourLater, route.path], maybeStart, { immediate: true })
watch(
  () => onboarding.replay,
  () => {
    replayWanted = true
    maybeStart()
  },
)

// done: finished or skipped, not shown again on this device. Closing the phone screen alone keeps everything due.
function close(done) {
  const id = auth.user?.id
  if (done && id) markOnboarded(id)
  replayWanted = false
  runId++
  cancelAnimationFrame(raf)
  target = null
  rect.value = null
  stage.value = null
}
const finish = () => close(true)
const dismiss = () => close(stage.value !== 'welcome' || runMode.value !== 'phone') // Skip, Not now, Escape

// ── Welcome screens ──
async function nextSlide() {
  if (busy.value) return
  if (phoneBlocks.value && !(await savePhone())) return
  if (screen.value.kind === 'pay' && pay.value && !paySaved.value) {
    payBusy.value = true
    payError.value = ''
    try {
      await auth.setPreferredPayment(pay.value)
      paySaved.value = true
    } catch (e) {
      payError.value = e.message
      return
    } finally {
      payBusy.value = false
    }
  }
  if (!lastSlide.value) return void slide.value++
  if (runMode.value === 'phone') return close(false)
  // No subscription yet: the pages the tour shows are locked, so it waits (maybeStart)
  if (props.tourLater) {
    markWelcomed(auth.user?.id)
    return close(false)
  }
  startTour()
}
const forward = () => !lastSlide.value && !phoneBlocks.value && slide.value++
const backward = () => slide.value > 0 && slide.value--
const goTo = (i) => (i <= slide.value || !phoneBlocks.value) && (slide.value = i)
// Swipe between the screens (not while picking a country or selecting typed text)
let swipeX = null
const swipeStart = (e) => (swipeX = e.target.closest?.('input, .menu-panel') ? null : e.clientX)
function swipeEnd(e) {
  if (swipeX === null) return
  const dx = e.clientX - swipeX
  swipeX = null
  if (dx < -50) forward()
  else if (dx > 50) backward()
}
function phoneEnter(e) {
  if (e.target.tagName !== 'INPUT') return
  e.preventDefault()
  nextSlide()
}

// ── Guided tour ──
const reduceMotion = () => window.matchMedia?.('(prefers-reduced-motion: reduce)').matches

function startTour() {
  runMode.value = 'full'
  stepIndex.value = 0
  stage.value = 'tour'
  run(1)
}
function next() {
  if (isLast.value) return finish()
  stepIndex.value++
  run(1)
}
function back() {
  if (stepIndex.value === 0) return
  stepIndex.value--
  run(-1)
}

// On screen here: not hidden, not a side menu slid away, not behind an inert panel
function isShown(el) {
  const r = el.getBoundingClientRect()
  if (r.width < 2 || r.height < 2 || r.right <= 0 || r.left >= window.innerWidth) return false
  return !el.closest('[inert]') && getComputedStyle(el).visibility !== 'hidden'
}
function findTarget(names) {
  for (const name of names) for (const el of document.querySelectorAll(`[data-tour="${name}"]`)) if (isShown(el)) return el
  return null
}
function waitFor(names, id, ms) {
  const until = performance.now() + ms
  return new Promise((resolve) => {
    const look = () => {
      if (id !== runId) return resolve(null)
      const el = findTarget(names)
      if (el || performance.now() > until) return resolve(el)
      setTimeout(look, 80)
    }
    look()
  })
}

// Scroll the page so the button and the card both fit (fixed bars and tabs never need it)
const topGap = 76
const bottomGap = () => (window.innerWidth < 1024 ? 96 : 16) // the floating tabs on phones
function pinned(el) {
  for (let n = el; n && n !== document.body; n = n.parentElement) if (/fixed|sticky/.test(getComputedStyle(n).position)) return true
  return false
}
function bringIntoView(el) {
  if (pinned(el)) return
  const r = el.getBoundingClientRect()
  const vh = window.innerHeight
  const room = vh - topGap - bottomGap()
  const cardH = (cardEl.value?.offsetHeight || 200) + 16
  const fitsNow = r.top >= topGap && r.bottom <= vh - bottomGap() && (vh - bottomGap() - r.bottom >= cardH || r.top - topGap >= cardH)
  if (fitsNow) return
  // Button and card together, in the middle of the free space; a tall block starts just under the top bar
  const block = r.height + cardH
  const y = block <= room ? r.top - topGap - (room - block) / 2 : r.top - topGap
  scrollPageTo({ top: Math.max(0, pageScrollY() + y), behavior: reduceMotion() ? 'auto' : 'smooth' })
}

async function run(dir) {
  const id = ++runId
  const s = steps.value[stepIndex.value]
  moving.value = true
  let navigated = false
  if (s.to && route.path !== s.to) {
    tourPath = s.to
    navigated = true
    await router.push(s.to).catch(() => {})
    if (id !== runId || stage.value !== 'tour') return
    if (route.path !== s.to) return finish() // the page didn't open: end the tour quietly
  }
  tourPath = route.path
  await nextTick()
  let el = null
  if (s.target) {
    el = await waitFor(s.target, id, navigated ? 1500 : 300)
    if (id !== runId || stage.value !== 'tour') return
    if (!el) {
      // Not on this account or this screen (e.g. the menu button on a computer): skip it
      const i = stepIndex.value + dir
      if (i < 0) return run(1)
      if (i >= steps.value.length) return finish()
      stepIndex.value = i
      return run(dir)
    }
  }
  target = el
  if (el) bringIntoView(el)
  track()
  setTimeout(() => id === runId && (moving.value = false), 450)
  await nextTick()
  nextBtn.value?.focus({ preventScroll: true })
}

// Follow the button every frame (scrolling, animations, rotating the phone)
function track() {
  cancelAnimationFrame(raf)
  const tick = () => {
    if (stage.value !== 'tour') return
    if (target && !target.isConnected && step.value?.target) target = findTarget(step.value.target) // the page re-drew it
    measure()
    raf = requestAnimationFrame(tick)
  }
  raf = requestAnimationFrame(tick)
}
let last = ''
function measure() {
  const vw = window.innerWidth
  const vh = window.innerHeight
  const M = 12
  let box = null
  if (target?.isConnected) {
    const r = target.getBoundingClientRect()
    const pad = 6
    const top = Math.max(4, r.top - pad)
    const bottom = Math.min(vh - 4, r.bottom + pad)
    const left = Math.max(4, r.left - pad)
    const right = Math.min(vw - 4, r.right + pad)
    if (bottom - top > 8 && right - left > 8) box = { top: Math.round(top), left: Math.round(left), width: Math.round(right - left), height: Math.round(bottom - top) }
  }
  const cw = cardEl.value?.offsetWidth || 340
  const ch = cardEl.value?.offsetHeight || 200
  let style
  if (!box) style = { top: `${Math.round(Math.max(M, (vh - ch) / 2))}px`, left: `${Math.round((vw - cw) / 2)}px` }
  else {
    const left = `${Math.round(Math.min(Math.max(M, box.left + box.width / 2 - cw / 2), vw - cw - M))}px`
    if (vh - (box.top + box.height) - M >= ch + M) style = { top: `${box.top + box.height + M}px`, left }
    else if (box.top - M >= ch + M) style = { top: `${box.top - M - ch}px`, left }
    else style = { bottom: 'max(12px, env(safe-area-inset-bottom))', left } // no room either side: at the bottom
  }
  const key = JSON.stringify([box, style])
  if (key === last) return
  last = key
  rect.value = box
  cardStyle.value = style
}

// Back button / a link: the person left the tour's page, so the tour ends
watch(
  () => route.path,
  (p) => stage.value === 'tour' && tourPath && p !== tourPath && finish(),
)
// Hidden for a moment (e.g. a full-screen page) and back: pick up the same step again
watch(showing, async (v) => {
  if (!v) return cancelAnimationFrame(raf)
  await nextTick()
  if (stage.value === 'tour') run(1)
  else welcomeBtn.value?.focus({ preventScroll: true })
})

// Keyboard: arrows move, Escape closes, Tab stays inside. An open country list handles its own keys
// (useAnchoredMenu: Escape closes only the list); arrows in a text box move the cursor.
function onKey(e) {
  if (!showing.value) return
  if (e.key === 'Escape') return dismiss()
  const typing = e.target?.closest?.('input, textarea, .menu-panel')
  if (e.key === 'ArrowRight' && !typing) return stage.value === 'tour' ? next() : forward()
  if (e.key === 'ArrowLeft' && !typing) return stage.value === 'tour' ? back() : backward()
  if (e.key !== 'Tab' || !root.value) return
  const items = [...root.value.querySelectorAll('button:not([disabled]), input:not([disabled]):not([tabindex="-1"])')]
  if (!items.length) return
  const i = items.indexOf(document.activeElement)
  if (e.shiftKey && i <= 0) (e.preventDefault(), items.at(-1).focus())
  else if (!e.shiftKey && (i === -1 || i === items.length - 1)) (e.preventDefault(), items[0].focus())
}
onMounted(() => window.addEventListener('keydown', onKey))
onBeforeUnmount(() => {
  window.removeEventListener('keydown', onKey)
  stopInstallEvents()
  cancelAnimationFrame(raf)
  runId++
  onboarding.active = false
})
</script>

<template>
  <Teleport to="body">
    <Transition name="ob-fade" @after-enter="welcomeBtn?.focus({ preventScroll: true })">
      <!-- Welcome screens -->
      <div
        v-if="showing && stage === 'welcome'"
        ref="root"
        class="ob-welcome fixed inset-0 z-[80] flex flex-col"
        role="dialog"
        aria-modal="true"
        aria-labelledby="ob-welcome-title"
        @pointerdown="swipeStart"
        @pointerup="swipeEnd"
        @pointercancel="swipeX = null"
      >
        <div class="ob-glow" aria-hidden="true" />
        <header class="relative mx-auto flex w-full max-w-md items-center justify-between px-5 pt-[max(1.1rem,env(safe-area-inset-top))]">
          <span class="flex items-center gap-2"><LogoMark class="size-8" /><span class="ob-brand">Renta UG</span></span>
          <button type="button" class="ob-skip" @click="dismiss">Skip</button>
        </header>

        <div class="relative flex min-h-0 flex-1 overflow-y-auto px-6 py-4 text-center">
          <Transition name="ob-slide" mode="out-in">
            <!-- phone: accounts made with Google -->
            <div v-if="screen.kind === 'phone'" :key="slide" class="m-auto w-full max-w-sm">
              <span class="ob-ico ob-ico-sm mx-auto"><Phone class="size-8" stroke-width="1.75" /></span>
              <h1 id="ob-welcome-title" class="ob-title mt-5">What’s your phone number?</h1>
              <p class="ob-text mt-2">
                {{ auth.isLandlord ? 'Your tenants use it to call or message you about rent.' : 'Your landlord uses it to reach you about rent and your home.' }}
              </p>
              <div class="ob-phone mt-6 text-left" @keydown.enter="phoneEnter">
                <label for="ob-phone" class="ob-label">Phone number</label>
                <PhoneInput id="ob-phone" v-model="phone" class="mt-1.5" />
              </div>
              <p v-if="phoneSaved" class="ob-ok mt-3"><CircleCheck class="size-4" /> Saved to your account</p>
              <p v-else-if="phoneError" class="ob-error mt-3" role="alert">{{ phoneError }}</p>
              <p v-else class="ob-fine mt-3">You can change it any time in Settings → Account.</p>
            </div>

            <!-- info -->
            <div v-else-if="screen.kind === 'info'" :key="slide" class="m-auto w-full max-w-sm">
              <span class="ob-ico mx-auto"><component :is="info.icon" class="size-10" stroke-width="1.75" /></span>
              <h1 id="ob-welcome-title" class="ob-title mt-7">{{ info.title }}</h1>
              <p class="ob-text mt-3">{{ info.text }}</p>
            </div>

            <!-- pay: which payment method is easier -->
            <div v-else-if="screen.kind === 'pay'" :key="slide" class="m-auto w-full max-w-sm">
              <span class="ob-ico ob-ico-sm mx-auto"><Wallet class="size-8" stroke-width="1.75" /></span>
              <h1 id="ob-welcome-title" class="ob-title mt-5">Which payment method is easier for you?</h1>
              <p class="ob-text mt-2">Your Pay page opens on it. You can change it any time in Settings.</p>
              <div class="mt-6 space-y-2.5 text-left" role="radiogroup" aria-label="Preferred way to pay">
                <button
                  v-for="m in TENANT_PAY_METHODS"
                  :key="m.id"
                  type="button"
                  role="radio"
                  :aria-checked="pay === m.id"
                  class="ob-opt"
                  :class="pay === m.id && 'ob-opt-on'"
                  @click="choosePay(m.id)"
                >
                  <span class="ob-opt-ico"><component :is="m.icon" class="size-5" /></span>
                  <span class="min-w-0 flex-1">
                    <span class="block font-semibold">{{ m.label }}</span>
                    <span class="ob-opt-hint block text-xs">{{ m.hint }}</span>
                  </span>
                  <span class="ob-radio" aria-hidden="true"><Check v-if="pay === m.id" class="size-3.5" stroke-width="3" /></span>
                </button>
              </div>
              <p v-if="paySaved" class="ob-ok mt-3"><Check class="size-4" /> Saved</p>
              <p v-if="payError" class="ob-error mt-3" role="alert">{{ payError }}</p>
            </div>

            <!-- perms: a checklist -->
            <div v-else-if="screen.kind === 'perms'" :key="slide" class="m-auto w-full max-w-sm">
              <span class="ob-ico ob-ico-sm mx-auto"><ShieldCheck class="size-8" stroke-width="1.75" /></span>
              <h1 id="ob-welcome-title" class="ob-title mt-5">Allow a few things</h1>
              <p class="ob-text mt-2">So scanning, reminders and your receipts work smoothly. Your phone asks you to confirm each one.</p>
              <ul class="ob-checks mt-6 text-left">
                <li v-for="p in perms" :key="p.id" class="ob-check" :class="p.state === 'granted' && 'ob-check-on'">
                  <span class="ob-check-ico"><Check v-if="p.state === 'granted'" class="size-4.5" stroke-width="3" /><component :is="p.icon" v-else class="size-4.5" /></span>
                  <span class="min-w-0 flex-1">
                    <span class="block font-semibold">{{ p.title }}</span>
                    <span class="ob-opt-hint block text-xs leading-snug">
                      {{
                        p.state === 'denied'
                          ? p.blocked
                          : p.state === 'unsupported'
                            ? 'Not available on this device'
                            : p.state === 'needs-install'
                              ? 'Add Renta to your Home Screen first'
                              : p.text
                      }}
                    </span>
                  </span>
                  <span v-if="p.state === 'granted'" class="ob-allowed">Allowed</span>
                  <button v-else-if="askable(p)" type="button" class="ob-allow" :disabled="p.busy || p.state === 'checking'" @click="allow(p)">
                    <Loader2 v-if="p.busy || p.state === 'checking'" class="size-4 animate-spin" />
                    <template v-else>{{ p.state === 'denied' ? 'Try again' : 'Allow' }}</template>
                  </button>
                </li>
              </ul>
              <p class="ob-fine mt-3">{{ permsDone }} of {{ perms.length }} allowed · change them any time in your phone's settings</p>
            </div>

            <!-- install: Android phones. Already installed: words only, no button -->
            <div v-else-if="screen.kind === 'install' && (appInstalled || install === 'done')" :key="`${slide}-in-app`" class="m-auto w-full max-w-sm">
              <span class="ob-ico ob-ico-sm mx-auto"><Smartphone class="size-8" stroke-width="1.75" /></span>
              <h1 id="ob-welcome-title" class="ob-title mt-5">Open in the app for a better experience</h1>
              <p class="ob-text mt-2">
                {{ install === 'done' ? 'Renta UG is being added to this phone.' : 'Renta UG is installed on this phone.' }}
                Open it from your home screen: it opens faster, keeps you logged in and gets notifications like any other app.
              </p>
              <p class="ob-ok mt-5"><CircleCheck class="size-4" /> {{ install === 'done' ? 'Installing on this phone' : 'Installed on this phone' }}</p>
            </div>
            <div v-else-if="screen.kind === 'install'" :key="slide" class="m-auto w-full max-w-sm">
              <span class="ob-ico ob-ico-sm mx-auto"><Smartphone class="size-8" stroke-width="1.75" /></span>
              <h1 id="ob-welcome-title" class="ob-title mt-5">Install the app for a better experience</h1>
              <ul class="ob-perks mt-5 text-left">
                <li><span class="ob-perk-ico"><Zap class="size-4" /></span> Opens faster, straight from your home screen</li>
                <li><span class="ob-perk-ico"><LogIn class="size-4" /></span> Keeps you logged in</li>
                <li><span class="ob-perk-ico"><BellDot class="size-4" /></span> Notifications arrive like any other app</li>
              </ul>
              <button type="button" class="ob-install mt-6" :disabled="install === 'busy'" @click="installApp">
                <template v-if="install === 'busy'"><Loader2 class="size-5 animate-spin" /> Opening…</template>
                <template v-else><Download class="size-5" /> Install the app</template>
              </button>
              <p v-if="install === 'hint'" class="ob-fine mt-3" role="status">
                Your browser didn't offer it here. In Chrome, tap <b>⋮</b> (top right), then <b>Install app</b> or <b>Add to Home screen</b>.
              </p>
            </div>
          </Transition>
        </div>

        <footer class="relative mx-auto w-full max-w-sm px-6 pt-2 pb-[max(1.5rem,env(safe-area-inset-bottom))]">
          <div class="flex justify-center gap-2">
            <button
              v-for="(s, i) in screens"
              :key="i"
              type="button"
              class="ob-dot"
              :class="i === slide && 'ob-dot-on'"
              :aria-label="`Screen ${i + 1} of ${screens.length}`"
              :aria-current="i === slide ? 'step' : undefined"
              :disabled="i > slide && phoneBlocks"
              @click="goTo(i)"
            />
          </div>
          <button ref="welcomeBtn" type="button" class="ob-cta mt-6" :disabled="busy" @click="nextSlide">
            <Loader2 v-if="busy" class="size-4.5 animate-spin" />
            {{ ctaLabel }} <ArrowRight v-if="!busy" class="size-4.5" />
          </button>
          <button v-if="lastSlide && (runMode === 'phone' || !tourLater)" type="button" class="ob-later mt-2" @click="dismiss">Not now</button>
          <div v-else class="ob-later mt-2" aria-hidden="true" />
        </footer>
      </div>

      <!-- Guided tour: the page is dimmed except the button being shown; the page can't be tapped meanwhile -->
      <div
        v-else-if="showing && stage === 'tour'"
        ref="root"
        class="ob-tour fixed inset-0 z-[80]"
        role="dialog"
        aria-modal="true"
        aria-labelledby="ob-step-title"
      >
        <div v-if="rect" class="ob-spot" :class="moving && 'ob-glide'" :style="{ top: `${rect.top}px`, left: `${rect.left}px`, width: `${rect.width}px`, height: `${rect.height}px` }" />
        <div v-else class="ob-dim" />

        <div ref="cardEl" class="ob-card" :class="moving && 'ob-glide'" :style="cardStyle">
          <div class="ob-bar" aria-hidden="true"><span :style="{ width: `${progress}%` }" /></div>
          <div class="mt-3.5 flex items-start gap-3" aria-live="polite">
            <span v-if="!rect" class="ob-done-ico"><Sparkles class="size-5" /></span>
            <div class="min-w-0 flex-1">
              <h2 id="ob-step-title" class="text-[17px] leading-snug font-bold text-slate-900">{{ step.title }}</h2>
              <p class="mt-1 text-sm leading-relaxed text-slate-600">{{ step.text }}</p>
            </div>
          </div>
          <div class="mt-4 flex items-center gap-2">
            <button v-if="!isLast" type="button" class="ob-text-btn mr-auto" @click="finish">Skip tour</button>
            <button v-if="stepIndex > 0 && !isLast" type="button" class="ob-back" aria-label="Back" @click="back"><ArrowLeft class="size-4.5" /></button>
            <button ref="nextBtn" type="button" class="btn-primary h-11 rounded-xl px-5" :class="isLast && 'w-full'" @click="next">
              {{ isLast ? 'Done' : 'Next' }}<ArrowRight v-if="!isLast" class="size-4" />
            </button>
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
/* ── Welcome screens ── */
.ob-welcome {
  color: #fff;
  background: linear-gradient(165deg, #0f766e 0%, #0b4f4a 48%, #062b28 100%);
  touch-action: pan-y;
  user-select: none;
}
.ob-glow {
  position: absolute;
  inset: 0;
  pointer-events: none;
  background:
    radial-gradient(70% 45% at 50% 28%, rgb(45 212 191 / 0.35), transparent 70%),
    radial-gradient(50% 35% at 100% 100%, rgb(250 204 21 / 0.12), transparent 70%);
}
.ob-brand { font-size: 1.05rem; font-weight: 700; letter-spacing: -0.01em; }
.ob-skip {
  height: 2.5rem;
  border-radius: 999px;
  padding: 0 1rem;
  font-size: 0.875rem;
  font-weight: 600;
  color: rgb(255 255 255 / 0.85);
  background: rgb(255 255 255 / 0.12);
  transition: background-color 0.15s ease;
}
.ob-skip:hover { background: rgb(255 255 255 / 0.2); }
.ob-ico {
  display: flex;
  width: 5.5rem;
  height: 5.5rem;
  align-items: center;
  justify-content: center;
  border-radius: 1.75rem;
  color: #fff;
  background: rgb(255 255 255 / 0.14);
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.22), 0 20px 40px -18px rgb(0 0 0 / 0.6);
}
.ob-title { font-size: 1.75rem; line-height: 1.2; font-weight: 800; letter-spacing: -0.02em; }
.ob-text { font-size: 1rem; line-height: 1.6; color: rgb(255 255 255 / 0.8); }
.ob-dot { width: 0.5rem; height: 0.5rem; border-radius: 999px; background: rgb(255 255 255 / 0.35); transition: width 0.25s ease, background-color 0.25s ease; }
.ob-dot-on { width: 1.6rem; background: #fff; }
.ob-cta {
  display: flex;
  width: 100%;
  height: 3.25rem;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  border-radius: 1rem;
  font-size: 1rem;
  font-weight: 700;
  color: #0f766e;
  background: #fff;
  box-shadow: 0 14px 30px -14px rgb(0 0 0 / 0.6);
  transition: transform 0.15s ease;
}
.ob-cta:active { transform: scale(0.98); }
.ob-cta:disabled { opacity: 0.85; }
.ob-ico-sm { width: 4.25rem; height: 4.25rem; border-radius: 1.4rem; }
.ob-welcome .ob-title { text-wrap: balance; }

/* phone */
.ob-label { display: block; font-size: 0.85rem; font-weight: 600; color: rgb(255 255 255 / 0.85); }
.ob-phone :deep(input) { user-select: text; }

/* pay: two cards to choose from */
.ob-opt {
  display: flex; width: 100%; align-items: center; gap: 0.8rem; border-radius: 1.1rem; padding: 0.8rem 0.9rem;
  color: #fff; background: rgb(255 255 255 / 0.08); box-shadow: inset 0 0 0 1.5px rgb(255 255 255 / 0.16);
  transition: background-color 0.18s ease, box-shadow 0.18s ease, transform 0.15s ease;
}
.ob-opt:hover { background: rgb(255 255 255 / 0.12); }
.ob-opt:active { transform: scale(0.99); }
.ob-opt-on, .ob-opt-on:hover { background: rgb(94 234 212 / 0.16); box-shadow: inset 0 0 0 2px #5eead4, 0 12px 26px -16px rgb(45 212 191 / 0.8); }
.ob-opt-ico { display: grid; place-items: center; width: 2.6rem; height: 2.6rem; flex-shrink: 0; border-radius: 0.8rem; color: #ccfbf1; background: rgb(255 255 255 / 0.12); }
.ob-opt-on .ob-opt-ico { color: #042f2e; background: #5eead4; }
.ob-opt-hint { color: rgb(255 255 255 / 0.68); }
.ob-radio { display: grid; place-items: center; width: 1.35rem; height: 1.35rem; flex-shrink: 0; border-radius: 999px; color: #042f2e; box-shadow: inset 0 0 0 2px rgb(255 255 255 / 0.4); transition: background-color 0.18s ease, box-shadow 0.18s ease; }
.ob-opt-on .ob-radio { background: #5eead4; box-shadow: none; }
.ob-ok { display: flex; align-items: center; justify-content: center; gap: 0.35rem; font-size: 0.85rem; font-weight: 600; color: #99f6e4; }
.ob-error { border-radius: 0.8rem; padding: 0.55rem 0.8rem; font-size: 0.85rem; color: #fecaca; background: rgb(127 29 29 / 0.35); }

/* perms: the checklist */
.ob-checks { overflow: hidden; border-radius: 1.2rem; background: rgb(255 255 255 / 0.06); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.14); }
.ob-check { display: flex; align-items: center; gap: 0.8rem; padding: 0.8rem 0.9rem; transition: background-color 0.25s ease; }
.ob-check + .ob-check { border-top: 1px solid rgb(255 255 255 / 0.1); }
.ob-check-on { background: rgb(94 234 212 / 0.08); }
.ob-check-ico { display: grid; place-items: center; width: 2.3rem; height: 2.3rem; flex-shrink: 0; border-radius: 999px; color: #ccfbf1; background: rgb(255 255 255 / 0.12); transition: background-color 0.25s ease, color 0.25s ease; }
.ob-check-on .ob-check-ico { color: #042f2e; background: #5eead4; animation: ob-pop 0.35s cubic-bezier(0.34, 1.56, 0.64, 1); }
.ob-allow {
  display: inline-flex; min-width: 4.5rem; height: 2.25rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 999px;
  padding: 0 0.95rem; font-size: 0.82rem; font-weight: 700; color: #0f766e; background: #fff; transition: transform 0.15s ease, opacity 0.15s ease;
}
.ob-allow:active { transform: scale(0.96); }
.ob-allow:disabled { opacity: 0.7; }
.ob-allowed { flex-shrink: 0; font-size: 0.78rem; font-weight: 700; color: #99f6e4; }
.ob-fine { font-size: 0.78rem; line-height: 1.5; color: rgb(255 255 255 / 0.62); }

/* install */
.ob-perks { display: grid; gap: 0.6rem; font-size: 0.92rem; color: rgb(255 255 255 / 0.88); }
.ob-perks li { display: flex; align-items: center; gap: 0.7rem; }
.ob-perk-ico { display: grid; place-items: center; width: 2rem; height: 2rem; flex-shrink: 0; border-radius: 0.65rem; color: #99f6e4; background: rgb(255 255 255 / 0.1); }
.ob-install {
  display: flex; width: 100%; min-height: 3.25rem; align-items: center; justify-content: center; gap: 0.55rem; border-radius: 1rem; padding: 0.5rem 1rem;
  font-size: 1rem; font-weight: 700; color: #042f2e; background: linear-gradient(135deg, #99f6e4, #5eead4 45%, #2dd4bf);
  box-shadow: 0 0 0 1px rgb(153 246 228 / 0.6), 0 14px 30px -12px rgb(45 212 191 / 0.7); transition: transform 0.15s ease;
}
.ob-install:active { transform: scale(0.98); }
.ob-install:disabled { cursor: default; }
@keyframes ob-pop { from { transform: scale(0.6); } }
.ob-later { width: 100%; height: 2.75rem; border-radius: 1rem; font-size: 0.9rem; font-weight: 600; color: rgb(255 255 255 / 0.8); }
.ob-later:hover { color: #fff; }

/* ── Guided tour ── */
.ob-tour { cursor: default; }
.ob-spot {
  position: fixed;
  border-radius: 1rem;
  box-shadow: 0 0 0 9999px rgb(2 6 23 / 0.62);
  outline: 2px solid rgb(94 234 212 / 0.95);
  outline-offset: 0;
  pointer-events: none;
  animation: ob-pulse 1.8s ease-in-out infinite;
}
.ob-dim { position: fixed; inset: 0; background: rgb(2 6 23 / 0.62); }
.ob-card {
  position: fixed;
  width: min(22rem, calc(100vw - 24px));
  border-radius: 1.25rem;
  padding: 1rem 1.1rem 1.05rem;
  background: var(--color-white);
  box-shadow: 0 24px 60px -18px rgb(2 6 23 / 0.6), 0 0 0 1px rgb(15 23 42 / 0.06);
}
html.dark .ob-card { background: #0d0d0d; box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.16), 0 24px 60px -18px rgb(0 0 0 / 0.9); }
.ob-glide { transition: top 0.4s cubic-bezier(0.22, 1, 0.36, 1), left 0.4s cubic-bezier(0.22, 1, 0.36, 1), bottom 0.4s cubic-bezier(0.22, 1, 0.36, 1), width 0.4s cubic-bezier(0.22, 1, 0.36, 1), height 0.4s cubic-bezier(0.22, 1, 0.36, 1); }
.ob-bar { height: 0.25rem; overflow: hidden; border-radius: 999px; background: var(--color-slate-100); }
.ob-bar > span { display: block; height: 100%; border-radius: inherit; background: linear-gradient(90deg, #2dd4bf, #0f766e); transition: width 0.35s ease; }
.ob-done-ico { display: flex; width: 2.5rem; height: 2.5rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.9rem; color: #fff; background: linear-gradient(140deg, #14b8a6, #0f766e); }
.ob-text-btn { height: 2.75rem; padding: 0 0.25rem; font-size: 0.85rem; font-weight: 600; color: var(--color-slate-500); }
.ob-text-btn:hover { color: var(--color-slate-800); }
.ob-back {
  display: flex;
  width: 2.75rem;
  height: 2.75rem;
  align-items: center;
  justify-content: center;
  border-radius: 0.75rem;
  color: var(--color-slate-600);
  background: var(--color-slate-100);
}
.ob-back:hover { color: var(--color-slate-900); }
@keyframes ob-pulse {
  0%, 100% { outline-color: rgb(94 234 212 / 0.95); }
  50% { outline-color: rgb(94 234 212 / 0.35); }
}

/* ── Motion ── */
.ob-fade-enter-active, .ob-fade-leave-active { transition: opacity 0.25s ease; }
.ob-fade-enter-from, .ob-fade-leave-to { opacity: 0; }
.ob-slide-enter-active, .ob-slide-leave-active { transition: opacity 0.22s ease, transform 0.22s ease; }
.ob-slide-enter-from { opacity: 0; transform: translateX(18px); }
.ob-slide-leave-to { opacity: 0; transform: translateX(-18px); }
@media (prefers-reduced-motion: reduce) {
  .ob-spot, .ob-check-on .ob-check-ico { animation: none; }
  .ob-glide, .ob-slide-enter-active, .ob-slide-leave-active, .ob-bar > span { transition: none; }
  .ob-slide-enter-from, .ob-slide-leave-to { transform: none; }
}
</style>

<style>
/* The country list of the phone screen opens above the welcome screens (both sit at z-index 80 otherwise) */
body:has(.ob-welcome) .menu-panel { z-index: 90; }
</style>
