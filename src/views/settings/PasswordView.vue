<script setup>
import { computed, onMounted, ref } from 'vue'
import { KeyRound, Eye, EyeOff, CheckCircle2, ShieldCheck, Mail } from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import SettingsSubpage from '@/components/SettingsSubpage.vue'
import { PASSWORD_RULES } from '@/lib/password'

const auth = useAuthStore()

// An account made with Continue with Google has no password yet ("current password" can't be typed): we email a
// link to create one instead (the same link as "Forgot password", so the email has to be theirs).
const noPassword = ref(false)
onMounted(async () => {
  const methods = await auth.signInMethods()
  noPassword.value = methods?.password === false
})
const linkBusy = ref(false)
const linkSent = ref(false)
const linkError = ref('')
async function emailLink() {
  linkBusy.value = true
  linkError.value = ''
  try {
    await auth.requestPasswordReset(auth.user.email)
    linkSent.value = true
  } catch (e) {
    linkError.value = e.message
  } finally {
    linkBusy.value = false
  }
}

const current = ref('')
const next = ref('')
const confirm = ref('')
const show = ref(false)
const busy = ref(false)
const error = ref('')
const done = ref(false)

const rules = computed(() => [
  ...PASSWORD_RULES.map((r) => ({ ok: r.test(next.value), label: r.label })),
  { ok: Boolean(next.value) && next.value !== current.value, label: 'Different from your current password' },
])
const mismatch = computed(() => confirm.value && next.value !== confirm.value)
const valid = computed(() => current.value && rules.value.every((r) => r.ok) && next.value === confirm.value)

async function save() {
  error.value = ''
  if (!valid.value) {
    error.value = mismatch.value ? 'The new passwords do not match.' : 'Please complete all the requirements below.'
    return
  }
  busy.value = true
  try {
    await auth.changePassword(current.value, next.value)
    done.value = true
    current.value = next.value = confirm.value = ''
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <SettingsSubpage
    title="Change password"
    subtitle="Use a password you don't use anywhere else."
    :icon="KeyRound"
    back-to="account"
    back-label="Account details"
  >
    <!-- The permanent account: its password is fixed and never changes -->
    <div v-if="auth.isPermanent" class="card flex items-start gap-4 border-amber-200 bg-amber-50 p-5">
      <ShieldCheck class="mt-0.5 size-5 shrink-0 text-amber-700" />
      <div class="flex-1 text-sm">
        <p class="font-semibold text-amber-900">This account has a permanent password</p>
        <p class="mt-0.5 text-amber-900/80">
          This is the permanent Renta UG landlord account. Its password is fixed, so it can't be changed here, by "Forgot password" or by an admin. Keep it private.
        </p>
      </div>
    </div>

    <!-- Made with Google: no password yet -->
    <div v-else-if="noPassword" class="card space-y-4 p-6">
      <div class="flex items-start gap-4">
        <Mail class="mt-0.5 size-5 shrink-0 text-brand-600" />
        <div class="flex-1 text-sm">
          <p class="font-semibold text-slate-900">You log in with Google</p>
          <p class="mt-0.5 text-slate-600">
            Your account has no password yet. To also log in with your email and a password, we'll email you a link to create one.
          </p>
        </div>
      </div>
      <p v-if="linkSent" class="flex items-center gap-2 text-sm text-emerald-700">
        <CheckCircle2 class="size-4 shrink-0" /> Check your inbox at {{ auth.user?.email }}. The link works for 1 hour.
      </p>
      <p v-if="linkError" class="form-error" role="alert">{{ linkError }}</p>
      <div class="flex justify-end">
        <button type="button" class="btn-primary" :disabled="linkBusy || linkSent" :data-busy="linkBusy" @click="emailLink">
          {{ linkBusy ? 'Sending…' : linkSent ? 'Link sent' : 'Email me a link' }}
        </button>
      </div>
    </div>

    <div v-else-if="done" class="card flex items-start gap-4 border-emerald-200 bg-emerald-50 p-5">
      <CheckCircle2 class="mt-0.5 size-5 shrink-0 text-emerald-700" />
      <div class="flex-1 text-sm">
        <p class="font-medium text-emerald-700">Password changed</p>
        <p class="mt-0.5 text-slate-600">Use your new password the next time you sign in.</p>
      </div>
      <button class="btn-ghost shrink-0" @click="done = false">Change again</button>
    </div>

    <form v-else class="card space-y-5 p-6" @submit.prevent="save">
      <div>
        <label class="label" for="pw-current">Current password</label>
        <input id="pw-current" v-model="current" :type="show ? 'text' : 'password'" class="input" required autocomplete="current-password" />
      </div>

      <div>
        <label class="label" for="pw-new">New password</label>
        <input id="pw-new" v-model="next" :type="show ? 'text' : 'password'" class="input" required autocomplete="new-password" />
        <ul class="mt-2 space-y-1">
          <li v-for="r in rules" :key="r.label" class="flex items-center gap-2 text-xs" :class="r.ok ? 'text-emerald-700' : 'text-slate-500'">
            <CheckCircle2 class="size-3.5" :class="r.ok ? '' : 'opacity-40'" /> {{ r.label }}
          </li>
        </ul>
      </div>

      <div>
        <label class="label" for="pw-confirm">Confirm new password</label>
        <input id="pw-confirm" v-model="confirm" :type="show ? 'text' : 'password'" class="input" required autocomplete="new-password" />
        <p v-if="mismatch" class="field-error mt-1">Passwords do not match.</p>
      </div>

      <button type="button" class="inline-flex cursor-pointer items-center gap-2 text-sm text-slate-500 hover:text-slate-800" @click="show = !show">
        <component :is="show ? EyeOff : Eye" class="size-4" /> {{ show ? 'Hide passwords' : 'Show passwords' }}
      </button>

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>

      <div class="flex justify-end pt-1">
        <button :data-busy="Boolean(busy)" type="submit" class="btn-primary" :disabled="busy || !valid">{{ busy ? 'Saving…' : 'Update password' }}</button>
      </div>
    </form>

    <p v-if="!auth.isPermanent && !noPassword" class="px-1 text-xs text-slate-400">
      Forgot your current password? Sign out, then use <strong>Forgot password</strong> on the sign-in page.
    </p>
  </SettingsSubpage>
</template>
