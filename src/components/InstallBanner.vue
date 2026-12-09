<script setup>
// "Install the app" notice: ANDROID PHONES and WINDOWS computers, and it keeps coming back until the device confirms
// the app is installed. It slides down from the top of the screen. Chrome and Edge fire "beforeinstallprompt" only
// when the app is NOT installed, so that event is the signal; "appinstalled" (or the device's list of installed
// apps) confirms the install, and from then on it never shows, in the browser or inside the app. Android tablets,
// iPhone, Mac, Linux… never see it. The ✕ only tucks it away until the site is opened again (it would otherwise
// cover the page header and its menu).
// The main admin never sees it: not on the admin pages (/admin2026…, its sign-in page included), and not anywhere
// else while signed in as the main admin. The app is for landlords and tenants.
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useRoute } from 'vue-router'
import { Download, X } from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import { canInstallNow, confirmedInstalled, insideApp, isAndroidPhone, isWindows, onInstallEvent, promptInstall } from '@/lib/installApp'

const route = useRoute()
const auth = useAuthStore()
const adminSide = computed(() => route.path.startsWith('/admin2026') || auth.isSuperadmin)

// An Android phone (not a tablet: Android phones say "Mobile" in their browser details, tablets don't) or Windows
const pc = isWindows()
const supported = () => {
  try {
    return pc || isAndroidPhone()
  } catch {
    return false
  }
}

const show = ref(false)
const tucked = ref(false) // closed with ✕ during this visit only
let stop = null

async function check() {
  if (!supported() || insideApp() || tucked.value || !canInstallNow()) return (show.value = false)
  if ((await confirmedInstalled()) === true) return (show.value = false)
  show.value = true
}

function close() {
  tucked.value = true
  show.value = false
}

// The browser's install question can be asked once per page visit. "Install" accepted: the phone installs it and
// confirms with "appinstalled". Not accepted: it comes back the next time the site is opened.
async function install() {
  await promptInstall()
  show.value = false
}

onMounted(() => {
  if (!supported()) return
  // Earlier versions hid it for 3 days after ✕; that is no longer used
  try {
    localStorage.removeItem('renta.installBannerHidden')
  } catch {
    /* storage blocked */
  }
  stop = onInstallEvent((what) => (what === 'installed' ? (show.value = false) : check()))
  check()
})
onBeforeUnmount(() => stop?.())
</script>

<template>
  <Transition name="ib">
    <div v-if="show && !adminSide" role="dialog" aria-label="Install Renta UG" class="fixed inset-x-3 top-3 z-[60] mx-auto flex max-w-md items-center gap-3 rounded-2xl bg-white p-3 pr-2 text-slate-900 shadow-2xl ring-1 ring-slate-200" style="margin-top: env(safe-area-inset-top)">
      <img src="/icon-192.png" alt="" width="44" height="44" class="size-11 shrink-0 rounded-xl" />
      <div class="min-w-0 flex-1">
        <p class="text-sm font-bold">Install the Renta UG app</p>
        <p class="text-xs text-slate-500">{{ pc ? 'Opens from your Start menu and sends you rent reminders.' : 'Opens in one tap and sends you rent reminders.' }}</p>
      </div>
      <button class="inline-flex shrink-0 items-center gap-1.5 rounded-xl bg-teal-700 px-3 py-2 text-sm font-bold text-white active:bg-teal-800" @click="install"><Download class="size-4" /> Install</button>
      <button class="grid size-8 shrink-0 place-items-center rounded-lg text-slate-400 active:bg-slate-100" aria-label="Not now" @click="close"><X class="size-4.5" /></button>
    </div>
  </Transition>
</template>

<style scoped>
.ib-enter-active, .ib-leave-active { transition: transform 0.3s ease, opacity 0.3s ease; }
.ib-enter-from, .ib-leave-to { transform: translateY(-120%); opacity: 0; }
</style>
