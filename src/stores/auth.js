import { defineStore } from 'pinia'
import { supabase, must } from '@/lib/supabase'
import { api } from '@/lib/api'
import { refreshPushSubscription, disablePushForThisDevice } from '@/lib/push'
import { deviceName } from '@/lib/device'
import { markSignedIn } from '@/lib/onboarding'
import { setPendingLink, pendingLink, clearPendingLink } from '@/lib/googleSignIn'
import { samePhone } from '@/lib/phone'
import { isPlaceholderEmail } from '@/lib/placeholderEmail'

// The email the person registered (typed in, or from Google). The profile is read fresh from the database on every
// start, so it comes first: a session kept on a phone can still carry the stand-in address a tenant had before they
// added their own. The stand-in itself is never shown: '' when there is no real email.
const realEmail = (s) => [s.profile?.email, s.session?.user?.email].find((e) => e && !isPlaceholderEmail(e)) ?? ''

// "New sign-in on <device> at <time>" (+ rent status for tenants). Never blocks signing in.
async function notifySignIn() {
  try {
    const { error } = await supabase.rpc('notify_sign_in', { p_device: await deviceName() })
    if (error) console.warn('[renta] sign-in notification skipped:', error.message)
  } catch {
    /* offline: skip */
  }
}

let initPromise = null

export const useAuthStore = defineStore('auth', {
  state: () => ({ session: null, profile: null, ready: false }),

  getters: {
    isAuthenticated: (s) => Boolean(s.session),
    role: (s) => s.profile?.role ?? 'tenant',
    // The permanent landlord account (database/49 + 50): never deleted, free for life, fixed password
    isPermanent: (s) =>
      s.profile?.subscription_exempt === true || String(s.profile?.email ?? '').toLowerCase() === 'ngumisiriza@gmail.com',
    isSuperadmin: (s) => s.profile?.role === 'superadmin',
    isLandlord: (s) => s.profile?.role === 'landlord',
    // Only a REAL tenant profile. (A landlord whose profile hasn't loaded yet must never be treated as a
    // tenant: that showed new landlords the tenant "Connect to your landlord" code screen.)
    isTenant: (s) => s.profile?.role === 'tenant',
    // Landlord still on the temporary password from the main admin
    needsPassword: (s) => s.profile?.role === 'landlord' && s.profile?.must_change_password === true,
    // Tenant whose landlord just gave them app access: must add an email + password first
    needsSetup: (s) => s.profile?.role === 'tenant' && s.profile?.must_change_password === true,
    home: (s) =>
      ({ superadmin: '/admin2026/overview', landlord: '/landlord' })[s.profile?.role] ?? '/tenant',
    user: (s) =>
      s.session && {
        id: s.session.user.id,
        email: realEmail(s),
        name: s.profile?.full_name || realEmail(s) || 'Your account',
        role: s.profile?.role ?? 'tenant',
      },
  },

  actions: {
    init() {
      initPromise ??= (async () => {
        const { data } = await supabase.auth.getSession()
        await this.setSession(data.session)
        supabase.auth.onAuthStateChange((_event, session) => {
          // Defer: calling Supabase inside this callback can deadlock the client
          setTimeout(() => this.setSession(session))
        })
        this.ready = true
      })()
      return initPromise
    },

    async setSession(session) {
      this.session = session
      if (!session) {
        this.profile = null
        // Signed out (or the session ended): no saved copy of anyone's data stays on this device
        try {
          for (const k of Object.keys(localStorage)) if (k.startsWith('renta:data:')) localStorage.removeItem(k)
        } catch {
          /* storage blocked */
        }
        return
      }
      if (this.profile?.id === session.user.id) return
      refreshPushSubscription() // this device's notifications now belong to this account
      await this.loadProfile(session.user.id)
    },

    // The account's profile (role, first sign-in…). Tried a few times: right after a first sign-in the
    // connection can be slow, and without the profile the app can't tell a landlord from a tenant.
    async loadProfile(userId = this.session?.user?.id) {
      if (!userId) return null
      for (let attempt = 0; attempt < 3; attempt++) {
        try {
          const row = must(await supabase.from('profiles').select('*').eq('id', userId).maybeSingle())
          if (row) return (this.profile = row)
        } catch (e) {
          console.error('Could not load profile', e)
        }
        await new Promise((r) => setTimeout(r, 400 * (attempt + 1)))
      }
      this.profile = null
      return null
    },

    // portal: 'admin' for /admin2026 (main admin only), 'app' for the normal login (landlords + tenants)
    async signIn(email, password, portal = 'app') {
      const result = await supabase.auth.signInWithPassword({ email, password })
      if (/banned/i.test(result.error?.message ?? '')) {
        throw new Error('This account has been suspended. Please contact Renta UG.')
      }
      const data = must(result)
      await this.finishSignIn(data.session, portal)
      await this.finishGoogleLink()
    },

    // Continue with Google: the server checks Google's token (server/googleAuth.js). Known Google account or a new
    // one → a one-time token for a normal Supabase session. An email that already has an account → 'link_required':
    // they log in with its password first, then Google is linked (finishGoogleLink).
    async googleSignIn(credential) {
      const res = await api('/api/auth/google/sign-in', { credential })
      if (res.status === 'link_required') {
        setPendingLink(res.email, res.ticket)
        return res
      }
      const data = must(await supabase.auth.verifyOtp({ token_hash: res.tokenHash, type: 'email' }))
      await this.finishSignIn(data.session)
      return res
    },
    // After a password login: link the Google account the person just chose, if it is for this same email.
    // A failure never stops the login (Settings → Account can link it later).
    async finishGoogleLink() {
      const p = pendingLink(this.session?.user?.email)
      if (!p) return false
      try {
        await api('/api/auth/google/link', { ticket: p.ticket })
        return true
      } catch {
        return false
      } finally {
        clearPendingLink()
      }
    },
    // Settings → Account: link Google (a fresh Google sign-in for the same email) or unlink it
    async linkGoogle(credential) {
      return api('/api/auth/google/link', { credential })
    },
    async unlinkGoogle() {
      await api('/api/auth/google/unlink', {})
    },
    // { password: boolean, google: { email, linkedAt } | null }, or null if the database update hasn't been run
    async signInMethods() {
      const { data, error } = await supabase.rpc('my_sign_in_methods')
      return error ? null : data
    },

    // Shared by email and phone sign-in: load the profile, then apply the same checks.
    async finishSignIn(session, portal = 'app') {
      this.profile = null
      await this.setSession(session)

      const role = this.profile?.role
      const wrong =
        portal === 'admin' ? role !== 'superadmin' : role === 'superadmin'
      if (wrong) {
        await this.signOut()
        throw new Error(portal === 'admin' ? 'This is not an admin account.' : 'Invalid login credentials')
      }
      if (this.profile && this.profile.active === false) {
        await this.signOut()
        throw new Error('This account has been suspended. Please contact Renta UG.')
      }
      markSignedIn(this.profile) // first sign-in on this device: welcome screens + tour
      await notifySignIn()
    },

    // New account: email + password. No emailed code: the server creates it at once (server/signup.js), then we sign
    // in, which also marks the welcome screens and tour as due (finishSignIn → markSignedIn).
    async signUp(email, password) {
      await api('/api/signup/create', { email, password })
      await this.signIn(email, password)
    },
    // First sign-in (no password yet) by email. Landlords need no code.
    async firstLoginSignIn(email, setupCode = undefined) {
      const { tokenHash } = await api('/api/auth/first-login', { email, setupCode })
      const data = must(await supabase.auth.verifyOtp({ token_hash: tokenHash, type: 'email' }))
      this.profile = null
      await this.setSession(data.session)
      markSignedIn(this.profile)
      await notifySignIn()
    },

    // Sign in with a phone number: the server finds the account (its email stays private).
    async phoneSignIn(phone, password) {
      const res = await api('/api/auth/phone-sign-in', { phone, password })
      const data = must(
        await supabase.auth.setSession({ access_token: res.accessToken, refresh_token: res.refreshToken }),
      )
      await this.finishSignIn(data.session)
      await this.finishGoogleLink()
    },

    // A room's QR code, and the room already has a tenant with an account (RoomSignInView): the page shows whose account
    // it is, and only its password opens it (checked on the server, server/room.js), signing them in to it. → 'ok', or
    // 'changed' when nobody with an account lives there any more (the page goes back to the room's welcome page, which
    // checks the room again). A wrong password throws.
    // After Continue with Google asked for the password ('link_required'), Google is linked once it is right.
    async roomSignIn(code, password) {
      const res = await api('/api/room/enter', { code, password })
      if (res.status !== 'ok') return res.status ?? 'changed'
      await this.leaveOtherAccount()
      const data = must(await supabase.auth.setSession({ access_token: res.accessToken, refresh_token: res.refreshToken }))
      await this.finishSignIn(data.session)
      await this.finishGoogleLink()
      return 'ok'
    },
    // The same page, with Continue with Google (server/googleAuth.js, step 'room'): only the tenant's own Google account.
    // → { status: 'signed_in' }, { status: 'link_required', email } (their password once, then Google is linked:
    // roomSignIn), or { status: 'changed' }. Any other Google account throws, and nobody is signed in.
    async roomGoogleSignIn(code, credential) {
      const res = await api('/api/auth/google/room', { code, credential })
      if (res.status === 'link_required') {
        setPendingLink(res.email, res.ticket)
        return res
      }
      if (res.status !== 'signed_in') return { status: res.status ?? 'changed' }
      await this.leaveOtherAccount()
      const data = must(await supabase.auth.verifyOtp({ token_hash: res.tokenHash, type: 'email' }))
      await this.finishSignIn(data.session)
      return { status: 'signed_in' }
    },
    // A room's tenant signing in on a phone where another account is signed in: that one is signed out here first
    // (only on this device). A Google link waiting for the tenant's password is kept.
    async leaveOtherAccount() {
      if (!this.session) return
      await disablePushForThisDevice()
      await supabase.auth.signOut({ scope: 'local' })
      this.session = null
      this.profile = null
      // Let the "signed out" callback (deferred in init) run now, so it can never land after the new session
      await new Promise((resolve) => setTimeout(resolve))
    },

    // First sign-in by phone number (no password yet). Landlords: phone only; tenants: + their setup code.
    async firstLoginPhoneSignIn(phone, setupCode = undefined) {
      const { tokenHash } = await api('/api/auth/phone-sign-in', { phone, setupCode })
      const data = must(await supabase.auth.verifyOtp({ token_hash: tokenHash, type: 'email' }))
      this.profile = null
      await this.setSession(data.session)
      markSignedIn(this.profile)
      await notifySignIn()
    },

    // Sign-in page: what kind of account is this phone number? Same answers as emailStatus().
    async phoneStatus(phone) {
      const { data, error } = await supabase.rpc('login_phone_status', { p_phone: phone })
      if (!error && typeof data === 'string') return data
      if (error && !/login_phone_status|function|schema cache/i.test(error.message)) return 'unknown'
      // Database update not run yet: ask the server instead
      try {
        return (await api('/api/auth/phone-sign-in', { phone, check: true })).status ?? 'unknown'
      } catch {
        return 'unknown'
      }
    },

    // Sign-in page: what kind of account is this email?
    // 'first_login' | 'landlord' | 'tenant' | 'suspended' | 'not_found' | 'unknown' (couldn't check → normal sign-in)
    async emailStatus(email) {
      const { data, error } = await supabase.rpc('login_email_status', { p_email: email })
      if (!error && typeof data === 'string') return data
      if (error && !/login_email_status|function|schema cache/i.test(error.message)) return 'unknown' // e.g. offline
      // Database update not run yet: fall back to the Express server (local development)
      try {
        return (await api('/api/auth/status', { email })).firstLogin === true ? 'first_login' : 'unknown'
      } catch {
        return 'unknown'
      }
    },

    // First sign-in: choose their own password, then never ask again.
    async setOwnPassword(password) {
      const { error } = await supabase.auth.updateUser({ password })
      if (error) {
        throw new Error(
          /different from the old/i.test(error.message)
            ? 'Please choose a password different from the temporary one.'
            : error.message,
        )
      }
      must(await supabase.rpc('complete_password_setup'))
      this.profile = { ...this.profile, must_change_password: false }
    },

    // Tenant's first sign-in, step 1 with "Continue with Google": the server checks Google's token and gives back the
    // Google email (nothing is saved yet). Its ticket links Google once the account is finished.
    async googleCapture(credential) {
      const res = await api('/api/auth/google/capture', { credential })
      setPendingLink(res.email, res.ticket)
      return res
    },

    // Tenant's first sign-in after app access: add their email and choose a password.
    // Returns { googleLinked }: the email came from Google and Google is now linked (they can log in with it too).
    async completeTenantAccount({ email, password }) {
      const res = await api('/api/auth/complete-tenant', { email, password })
      await supabase.auth.refreshSession() // the session now carries the new email
      this.profile = { ...this.profile, email: res.email, must_change_password: false }
      // Only for the email Google gave (a different one typed afterwards links nothing). A failure never stops
      // finishing: Settings → Account can link Google later.
      const p = pendingLink(res.email)
      clearPendingLink()
      if (!p) return { googleLinked: false }
      try {
        await api('/api/auth/google/link', { ticket: p.ticket })
        return { googleLinked: true }
      } catch {
        return { googleLinked: false }
      }
    },

    // Settings → Account: users may change only their own name and phone (enforced by the database).
    async updateProfile({ name, phone }) {
      const changes = { full_name: name.trim(), phone: phone.trim() || null }
      must(await supabase.from('profiles').update(changes).eq('id', this.session.user.id))
      this.profile = { ...this.profile, ...changes }
    },
    // Welcome screens: an account made with Google adds its phone number (only the phone changes). A number that
    // another Renta account already uses is refused, so signing in by phone always finds one account.
    async setPhone(phone) {
      const changes = { phone: String(phone ?? '').trim() }
      if (!changes.phone) throw new Error('Enter your phone number.')
      const status = await this.phoneStatus(changes.phone)
      if (!['not_found', 'unknown'].includes(status) && !samePhone(changes.phone, this.profile?.phone)) {
        throw new Error('This phone number is already used by another Renta account. Enter a different number.')
      }
      must(await supabase.from('profiles').update(changes).eq('id', this.session.user.id))
      this.profile = { ...this.profile, ...changes }
    },

    // The way a tenant prefers to pay: 'mobile_money' | 'bank' | 'cash' (database/68). The Pay page opens on it.
    async setPreferredPayment(method) {
      const { error } = await supabase.rpc('set_preferred_payment', { p_method: method })
      if (error) throw new Error(/set_preferred_payment|schema cache/.test(error.message) ? 'The database needs an update: run database/update_existing.sql in Supabase.' : error.message)
      this.profile = { ...this.profile, preferred_payment: method }
    },

    // Settings → Change password: confirm the current password first, then set the new one.
    async changePassword(current, next) {
      const check = await supabase.auth.signInWithPassword({ email: realEmail(this) || this.session.user.email, password: current })
      if (check.error) {
        throw new Error(/invalid login/i.test(check.error.message) ? 'Your current password is not correct.' : check.error.message)
      }
      const { error } = await supabase.auth.updateUser({ password: next })
      if (error) {
        throw new Error(
          /different from the old/i.test(error.message) ? 'Your new password must be different from the current one.' : error.message,
        )
      }
    },

    // Forgot password, step 1: the Renta server emails a reset link (not Supabase).
    async requestPasswordReset(email) {
      await api('/api/password/forgot', { email })
    },

    // Forgot password, step 2: the link's one-time token proves the email is theirs. Save the new password,
    // then end every session, so they sign in again with it.
    async completePasswordReset(tokenHash, password) {
      const { error } = await supabase.auth.verifyOtp({ token_hash: tokenHash, type: 'recovery' })
      if (error) throw new Error('This reset link has expired or was already used. Ask for a new one.')
      const { error: updateError } = await supabase.auth.updateUser({ password })
      if (updateError) {
        await supabase.auth.signOut()
        throw new Error(/different from the old/i.test(updateError.message) ? 'Choose a password different from your old one.' : updateError.message)
      }
      await disablePushForThisDevice()
      await supabase.auth.signOut({ scope: 'global' })
      this.session = null
      this.profile = null
    },

    async signOut() {
      clearPendingLink()
      await disablePushForThisDevice()
      await supabase.auth.signOut()
      this.session = null
      this.profile = null
    },
  },
})

// Dev only: reload the page when this file changes (hot reload would keep the old store, and initPromise above)
if (import.meta.hot) import.meta.hot.accept(() => window.location.reload())
