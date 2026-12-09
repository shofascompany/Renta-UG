// Continue with Google, browser side. Loads Google's own sign-in button (Google Identity Services) and hands the
// Google ID token ("credential") to the Renta server, which checks it (server/googleAuth.js) before anyone is signed in.
// Nothing from Google is saved on the device: the session is the normal Supabase one. A pending "link" ticket (an
// existing account must be logged in to with its password before Google is linked to it) lives in memory only.

export const GOOGLE_CLIENT_ID = String(import.meta.env.VITE_GOOGLE_CLIENT_ID ?? '').trim()
const SCRIPT = 'https://accounts.google.com/gsi/client'
const LOAD_TIMEOUT_MS = 15_000

// Inside the store app built with Capacitor, Google refuses sign-in from embedded browsers ("disallowed_useragent"),
// so there is no Google button there at all (email sign-in still works).
function nativeApp() {
  try {
    return Boolean(window.Capacitor?.isNativePlatform?.())
  } catch {
    return false // not Capacitor
  }
}

// The sign-in pages show the "Continue with Google" button everywhere except the store app
export function googleButtonShown() {
  return typeof window !== 'undefined' && !nativeApp()
}

// Google sign-in really works: the Client ID is set. Without it the button is a placeholder that says Google
// sign-in isn't switched on yet.
export function googleAvailable() {
  return Boolean(GOOGLE_CLIENT_ID) && googleButtonShown()
}

let loading = null
function loadScript() {
  if (window.google?.accounts?.id) return Promise.resolve(window.google.accounts.id)
  loading ??= new Promise((resolve, reject) => {
    const s = document.createElement('script')
    s.src = SCRIPT
    s.async = true
    const fail = () => {
      clearTimeout(timer)
      s.remove()
      loading = null // try again next time
      reject(new Error("Google sign-in couldn't load. Check your internet connection, or use your email."))
    }
    const timer = setTimeout(fail, LOAD_TIMEOUT_MS)
    s.onload = () => {
      clearTimeout(timer)
      if (window.google?.accounts?.id) resolve(window.google.accounts.id)
      else fail()
    }
    s.onerror = fail
    document.head.appendChild(s)
  })
  return loading
}

// Google is set up once for the whole app; the button on screen decides who receives the next sign-in.
let handler = null
let initialized = false
export async function prepareGoogle(onCredential) {
  const id = await loadScript()
  handler = onCredential
  if (!initialized) {
    id.initialize({
      client_id: GOOGLE_CLIENT_ID,
      callback: (response) => handler?.(response?.credential),
      ux_mode: 'popup', // a popup, then back here: no redirect page needed
      auto_select: false,
      cancel_on_tap_outside: true,
      itp_support: true,
    })
    initialized = true
  }
  return id
}
export function releaseGoogle(onCredential) {
  if (handler === onCredential) handler = null
}

// ── An existing account found by its email: Google is linked after the password login ──
const LINK_MINUTES = 9 // the server's ticket lasts 10
let pending = null
export function setPendingLink(email, ticket) {
  pending = { email: String(email).toLowerCase(), ticket, at: Date.now() }
}
export function pendingLink(email) {
  if (!pending || Date.now() - pending.at > LINK_MINUTES * 60_000) return (pending = null)
  return !email || pending.email === String(email).toLowerCase() ? pending : null
}
export function clearPendingLink() {
  pending = null
}
