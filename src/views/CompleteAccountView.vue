<script setup>
import { computed, nextTick, ref } from 'vue'
import { useRouter } from 'vue-router'
import { Mail, KeyRound, Eye, EyeOff, CheckCircle2, ArrowLeft, ArrowRight, Loader2 } from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import Logo from '@/components/Logo.vue'
import GoogleSignInButton from '@/components/GoogleSignInButton.vue'
import { googleButtonShown } from '@/lib/googleSignIn'
import { PASSWORD_RULES, passwordProblem } from '@/lib/password'
import { isPlaceholderEmail } from '@/lib/placeholderEmail'

// Tenant's first sign-in after their landlord gave them app access (signed in with their phone, or with the email
// their landlord added them with): step 1 their email (typed, from "Continue with Google", or already filled in when
// they were added with it), step 2 choose a password. Then straight into the app.
// With Google, Google is linked as the account is finished, so they can log in with it too.
const auth = useAuthStore()
const router = useRouter()

const step = ref(1)
const email = ref(isPlaceholderEmail(auth.profile?.email) ? '' : String(auth.profile?.email ?? ''))
const googleOk = googleButtonShown()
const googleEmail = ref('') // the email Google gave (checked by the server)
const googleBusy = ref(false)
const fromGoogle = computed(() => Boolean(googleEmail.value) && email.value.trim().toLowerCase() === googleEmail.value)
const linked = ref(false) // finished with Google linked
const password = ref('')
const confirm = ref('')
const show = ref(false)
const busy = ref(false)
const error = ref('')
const done = ref(false)
const pwInput = ref(null)

const firstName = computed(() => auth.profile?.full_name?.split(' ')[0] ?? '')
const emailOk = computed(() => /^[^\s@]+@[^\s@]+\.[a-z]{2,}$/i.test(email.value.trim()))
const rules = computed(() => PASSWORD_RULES.map((r) => ({ ok: r.test(password.value), label: r.label })))
const mismatch = computed(() => confirm.value && password.value !== confirm.value)
const passwordOk = computed(() => rules.value.every((r) => r.ok) && password.value === confirm.value)

async function next() {
  error.value = ''
  if (!emailOk.value) return (error.value = 'Enter a valid email address.')
  step.value = 2
  await nextTick()
  pwInput.value?.focus()
}

// "Continue with Google" gave their email: on to the password
function afterGoogle(res) {
  email.value = res.email
  googleEmail.value = String(res.email).toLowerCase()
  next()
}

async function finish() {
  error.value = ''
  if (!passwordOk.value) {
    error.value = mismatch.value ? 'The passwords do not match.' : passwordProblem(password.value)
    return
  }
  busy.value = true
  try {
    const res = await auth.completeTenantAccount({ email: email.value.trim(), password: password.value })
    linked.value = res?.googleLinked === true
    done.value = true
    setTimeout(() => router.replace(auth.home), 1400)
  } catch (e) {
    error.value = e.message
    if (/email/i.test(e.message)) step.value = 1
  } finally {
    busy.value = false
  }
}

async function signOut() {
  await auth.signOut()
  router.push('/login')
}
</script>

<template>
  <div class="flex min-h-screen items-center justify-center bg-white px-4 py-12">
    <div class="w-full max-w-sm">
      <div class="mb-8 flex justify-center"><Logo /></div>

      <!-- Done -->
      <div v-if="done" class="text-center">
        <div class="pop mx-auto flex size-16 items-center justify-center rounded-full bg-emerald-50">
          <CheckCircle2 class="size-8 text-emerald-600" />
        </div>
        <h1 class="mt-5 text-2xl font-semibold tracking-tight text-slate-900">You're all set</h1>
        <p class="mt-2 text-sm text-slate-500">
          {{ linked ? 'From now on, log in with Continue with Google, or with your email or phone number and your new password.' : 'From now on, sign in with your email or phone number and your new password.' }}
        </p>
        <Loader2 class="mx-auto mt-6 size-5 animate-spin text-slate-400" />
      </div>

      <template v-else>
        <h1 class="text-center text-2xl font-semibold tracking-tight text-slate-900">Welcome{{ firstName ? `, ${firstName}` : '' }}</h1>
        <p class="mt-2 text-center text-sm text-slate-500">Your landlord has set up your Renta account. Two quick steps to finish.</p>

        <!-- Steps -->
        <ol class="mt-7 grid grid-cols-2 gap-2" aria-label="Progress">
          <li v-for="(s, i) in ['Your email', 'Your password']" :key="s">
            <div class="h-1 rounded-full transition-colors duration-300" :class="step > i ? 'bg-brand-600' : 'bg-slate-200'" />
            <p class="mt-2 text-xs font-medium" :class="step === i + 1 ? 'text-slate-900' : 'text-slate-400'">{{ i + 1 }}. {{ s }}</p>
          </li>
        </ol>

        <!-- Step 1: email (typed, or from Google) -->
        <div v-if="step === 1" class="mt-6">
          <form class="space-y-4" @submit.prevent="next">
            <div>
              <label class="label" for="ca-email">Email address</label>
              <div class="relative">
                <Mail class="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-slate-400" />
                <input
                  id="ca-email"
                  v-model="email"
                  type="email"
                  class="input pl-9"
                  placeholder="you@gmail.com"
                  autocomplete="email"
                  autocapitalize="off"
                  required
                  autofocus
                />
              </div>
              <p class="mt-1.5 text-xs text-slate-500">Used to sign in and to reset your password if you forget it.</p>
            </div>
            <p v-if="error" class="form-error" role="alert">{{ error }}</p>
            <button type="submit" class="btn-primary h-11 w-full" :disabled="!emailOk || googleBusy">
              Continue <ArrowRight class="size-4" />
            </button>
          </form>
          <!-- Or the email of their Google account -->
          <template v-if="googleOk">
            <div class="mt-5 flex items-center gap-3 text-xs font-medium text-slate-400" aria-hidden="true">
              <span class="h-px flex-1 bg-slate-200" /> or <span class="h-px flex-1 bg-slate-200" />
            </div>
            <GoogleSignInButton class="mt-4" mode="capture" context="use" :terms="false" :disabled="googleBusy" @busy="googleBusy = $event" @done="afterGoogle" />
            <p class="mt-2.5 text-center text-xs text-slate-500">Uses your Google email. You can then log in with Google too.</p>
          </template>
        </div>

        <!-- Step 2: password -->
        <form v-else class="mt-6 space-y-4" @submit.prevent="finish">
          <button type="button" class="-mt-1 inline-flex max-w-full items-center gap-1 text-xs font-medium text-slate-500 hover:text-slate-800" @click="step = 1; error = ''">
            <ArrowLeft class="size-3.5 shrink-0" /> <span class="truncate">{{ email }}</span>
          </button>
          <p v-if="fromGoogle" class="-mt-2 flex items-center gap-1.5 text-xs text-slate-500">
            <svg viewBox="0 0 48 48" class="size-3.5 shrink-0" aria-hidden="true">
              <path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z" />
              <path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z" />
              <path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z" />
              <path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z" />
            </svg>
            Your Google email. A password keeps phone sign-in working.
          </p>
          <div>
            <label class="label" for="ca-pw">Create a password</label>
            <div class="relative">
              <KeyRound class="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-slate-400" />
              <input
                id="ca-pw"
                ref="pwInput"
                v-model="password"
                :type="show ? 'text' : 'password'"
                class="input pr-10 pl-9"
                autocomplete="new-password"
                required
              />
              <button
                type="button"
                class="absolute inset-y-0 right-0 flex items-center px-3 text-slate-400 hover:text-slate-700"
                :aria-label="show ? 'Hide password' : 'Show password'"
                @click="show = !show"
              >
                <component :is="show ? EyeOff : Eye" class="size-4" />
              </button>
            </div>
            <ul class="mt-2 flex flex-wrap gap-x-4 gap-y-1">
              <li v-for="r in rules" :key="r.label" class="flex items-center gap-1.5 text-xs" :class="r.ok ? 'text-emerald-700' : 'text-slate-400'">
                <CheckCircle2 class="size-3.5" /> {{ r.label }}
              </li>
            </ul>
          </div>
          <div>
            <label class="label" for="ca-pw2">Confirm password</label>
            <input id="ca-pw2" v-model="confirm" :type="show ? 'text' : 'password'" class="input" autocomplete="new-password" required />
            <p v-if="mismatch" class="field-error mt-1">Passwords do not match.</p>
          </div>
          <p v-if="error" class="form-error" role="alert">{{ error }}</p>
          <button :data-busy="Boolean(busy)" type="submit" class="btn-primary h-11 w-full" :disabled="busy || !passwordOk">
            <Loader2 v-if="busy" class="size-4 animate-spin" />
            {{ busy ? 'Finishing…' : 'Finish setup' }}
          </button>
          <p class="text-center text-xs leading-relaxed text-slate-500">
            By finishing you agree to the <RouterLink to="/terms?for=tenant&only=1" target="_blank" class="font-medium text-brand-700">Terms</RouterLink>
            and <RouterLink to="/privacy?for=tenant&only=1" target="_blank" class="font-medium text-brand-700">Privacy policy</RouterLink>.
          </p>
        </form>

        <p class="mt-8 text-center text-xs text-slate-400">
          Not you?
          <button class="font-medium text-slate-500 hover:text-slate-700" @click="signOut">Sign out</button>
        </p>
      </template>
    </div>
  </div>
</template>

<style scoped>
.pop {
  animation: pop 0.45s cubic-bezier(0.34, 1.56, 0.64, 1) both;
}
@keyframes pop {
  from { opacity: 0; transform: scale(0.6); }
}
@media (prefers-reduced-motion: reduce) {
  .pop { animation: none; }
}
</style>
