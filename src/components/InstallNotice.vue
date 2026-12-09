<script setup>
// "Install the app" notification, pinned at the top of the notifications page. ANDROID and WINDOWS only, and it stays
// (it cannot be closed or deleted) until the app is installed on this device. Inside the installed app it never shows.
import { onBeforeUnmount, onMounted, ref } from 'vue'
import { Download } from '@lucide/vue'
import { canInstallNow, confirmedInstalled, insideApp, isAndroid, isWindows, onInstallEvent, promptInstall, rememberedInstalled } from '@/lib/installApp'

const pc = isWindows()
const supported = () => pc || isAndroid()
const show = ref(false)
const ready = ref(false) // the browser can show its install question now
const help = ref(false) // no install question available: show how to install from the browser menu
let stop = null

async function check() {
  ready.value = canInstallNow()
  if (!supported() || insideApp() || rememberedInstalled()) return (show.value = false)
  if ((await confirmedInstalled()) === true) return (show.value = false)
  show.value = true
}

async function install() {
  if (!canInstallNow()) return (help.value = true)
  const outcome = await promptInstall()
  if (outcome === 'accepted') show.value = false
  ready.value = canInstallNow()
}

onMounted(() => {
  if (!supported()) return
  stop = onInstallEvent((what) => (what === 'installed' ? (show.value = false) : check()))
  check()
})
onBeforeUnmount(() => stop?.())
</script>

<template>
  <div v-if="show" class="install-note sheet mt-6 flex items-start gap-3.5 p-4 lg:mt-0" role="status">
    <img src="/icon-192.png" alt="" width="44" height="44" class="size-11 shrink-0 rounded-xl" />
    <div class="min-w-0 flex-1">
      <p class="flex items-baseline justify-between gap-3">
        <span class="text-[15px] font-semibold text-slate-900">Install the Renta UG app</span>
        <span class="text-[11px] font-semibold tracking-wide text-brand-700 uppercase">Pinned</span>
      </p>
      <p v-if="pc" class="mt-0.5 text-sm leading-relaxed text-slate-600">Opens from your Start menu or taskbar like any other program, and sends you rent reminders.</p>
      <p v-else class="mt-0.5 text-sm leading-relaxed text-slate-600">Opens in one tap from your home screen and sends you rent reminders, even when the browser is closed.</p>
      <p v-if="help && pc" class="mt-2 rounded-xl bg-slate-50 p-2.5 text-xs leading-relaxed text-slate-600">
        In <strong>Chrome</strong> or <strong>Edge</strong>, click the <strong>install icon</strong> at the right end of the address bar, or open the browser menu (<strong>⋮</strong> or <strong>⋯</strong>) and choose <strong>Install</strong>.
      </p>
      <p v-else-if="help" class="mt-2 rounded-xl bg-slate-50 p-2.5 text-xs leading-relaxed text-slate-600">
        In Chrome, tap the <strong>⋮</strong> menu at the top right, then <strong>Install app</strong> (or <strong>Add to Home screen</strong>).
      </p>
      <button type="button" class="btn-primary mt-3 h-10 rounded-xl px-4 text-sm" @click="install"><Download class="size-4" /> Install app</button>
    </div>
  </div>
</template>

<style scoped>
.install-note { box-shadow: inset 0 0 0 1.5px var(--color-brand-200); }
</style>
