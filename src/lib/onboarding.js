// The welcome screens and the guided tour after a sign-in (components/OnboardingTour.vue).
// Shown the first time an account signs in on each kind of device: once in the installed app, once in a
// web browser (they keep separate marks, even where they share storage). Help & support shows it again.
import { reactive } from 'vue'
import { Building2, Wallet, BarChart3, Home, CalendarClock } from '@lucide/vue'
import { isInstalledApp } from './runtime.js'

const kind = () => (isInstalledApp() ? 'app' : 'web')
const seenKey = (id) => `renta:tour-seen:${kind()}:${id}`
const dueKey = (id) => `renta:tour-due:${kind()}:${id}`
const welcomedKey = (id) => `renta:tour-welcomed:${kind()}:${id}`

// Called by every kind of sign-in (stores/auth.js): the tour becomes due if this account hasn't seen it here.
// It waits until the account can be used (a new landlord sets a password and pays first; a new tenant connects).
export function markSignedIn(profile) {
  if (!profile?.id || !['landlord', 'tenant'].includes(profile.role)) return
  try {
    if (localStorage.getItem(seenKey(profile.id)) !== '1') localStorage.setItem(dueKey(profile.id), '1')
  } catch {
    /* storage blocked: no tour */
  }
}
export function isOnboardingDue(id) {
  try {
    return Boolean(id) && localStorage.getItem(dueKey(id)) === '1' && localStorage.getItem(seenKey(id)) !== '1'
  } catch {
    return false
  }
}
// Finished or skipped: not shown again on this kind of device
export function markOnboarded(id) {
  try {
    localStorage.removeItem(dueKey(id))
    localStorage.removeItem(welcomedKey(id))
    localStorage.setItem(seenKey(id), '1')
  } catch {
    /* storage blocked */
  }
}
// A landlord who hasn't subscribed yet sees the welcome screens first; the guided tour waits for the subscription
// (its pages are locked until then). welcomed = the welcome screens are done, the tour is still to come.
export function markWelcomed(id) {
  try {
    localStorage.setItem(welcomedKey(id), '1')
  } catch {
    /* storage blocked */
  }
}
export function isWelcomed(id) {
  try {
    return Boolean(id) && localStorage.getItem(welcomedKey(id)) === '1'
  } catch {
    return false
  }
}

// active: on screen (other pop-ups wait). replay: bumped by Help & support's "Show me around".
// askedPayment: the welcome screens already asked how they prefer to pay (PreferredPaymentPrompt waits until
// the app is opened again). askedPhone: an account made with Google was asked for its phone number (asked again
// next time the app is opened while it is still missing)
export const onboarding = reactive({ active: false, replay: 0, askedPayment: false, askedPhone: false })
export const replayOnboarding = () => onboarding.replay++

// ── The welcome screens ──
export function welcomeSlides(role, firstName) {
  const hello = `Welcome to Renta UG${firstName ? `, ${firstName}` : ''}`
  if (role === 'landlord')
    return [
      { icon: Building2, title: hello, text: 'Your houses, tenants and rent, all in one place.' },
      { icon: Wallet, title: 'Rent comes straight to you', text: 'Tenants pay to your mobile money number or bank account. You confirm each payment, and Renta UG keeps the record and the receipt.' },
      { icon: BarChart3, title: 'Know where you stand', text: 'See who has paid, who owes and which rooms are empty. Send a notice to your tenants in seconds.' },
    ]
  return [
    { icon: Home, title: hello, text: 'Your rent, your home and your landlord, all in one app.' },
    { icon: Wallet, title: 'Pay rent from your phone', text: 'Pay with mobile money or into your landlord’s bank account. Once your landlord confirms it, you get a receipt.' },
    { icon: CalendarClock, title: 'Always know your rental time', text: 'See how many days your rent still covers, and get a reminder before it runs out.' },
  ]
}

// ── The guided tour ──
// Each step: to = the page it is on (none: stays on the current page), target = data-tour names, the first
// one visible on this screen is lit up (none visible → the step is skipped). No target: a card in the middle.
export function tourSteps(role) {
  if (role === 'landlord')
    return [
      { to: '/landlord', target: ['ll-hero'], title: 'Your overview', text: 'Money collected and empty rooms at a glance. Tap a figure to see more.' },
      { to: '/landlord', target: ['ll-transactions'], title: 'Transactions', text: 'Every amount you have received, newest first.' },
      { to: '/landlord/properties', target: ['add-property'], title: 'Add your properties', text: 'Add a house, or a rental with its rooms, and the monthly rent of each.' },
      { to: '/landlord/tenants', target: ['add-tenant'], title: 'Add your tenants', text: 'Put a tenant in a house or room, then give them their connection code. They enter it once to link their account.' },
      { to: '/landlord/payments', target: ['pay-numbers'], title: 'Where tenants pay you', text: 'Add your MTN and Airtel numbers and your bank accounts. Tenants see them when they pay.' },
      { to: '/landlord/payments', target: ['record-payment'], title: 'Record a payment', text: 'Received cash, mobile money or a bank payment? Record it here, for any tenant. Payments tenants send in the app also wait here for you to confirm.' },
      { target: ['quick-send', 'nav-notifications'], title: 'Send a notice', text: 'Write to one tenant or to all of them. They get it in the app at once.' },
      { target: ['bell', 'nav-inbox'], title: 'Your inbox', text: 'Messages from Renta UG about your account and your subscription.' },
      { target: ['menu'], title: 'Every page', text: 'Tap the Renta UG logo to open the menu: reports, records, requests to leave and more.' },
      { target: ['nav-settings'], title: 'Settings and help', text: 'Your account, notifications, and Help & support with step-by-step guides.' },
      { to: '/landlord', title: 'You’re all set', text: 'Start by adding your first property. You can take this tour again from Settings → Help & support.' },
    ]
  return [
    { to: '/tenant', target: ['t-account'], title: 'Your rent account', text: 'What you have paid and what is due right now.' },
    { to: '/tenant', target: ['pay-now', 'recharge'], title: 'Pay rent', text: 'Pay with mobile money or into your landlord’s bank account. Your landlord confirms it and your rental time grows.' },
    { to: '/tenant', target: ['rental-time'], title: 'Your rental time', text: 'How many days your rent still covers. Tap it to see your home.' },
    { to: '/tenant', target: ['landlord-contact'], title: 'Your landlord', text: 'Call or message your landlord straight from here.' },
    { to: '/tenant/payments', target: ['pay-history', 'receipts'], title: 'Payments and receipts', text: 'Every payment you have made. Open one to save its receipt.' },
    { target: ['bell'], title: 'Notifications', text: 'Reminders before your rent is due, and messages from your landlord.' },
    { target: ['nav-settings'], title: 'Settings', text: 'Your details, how you prefer to pay, notifications and help.' },
    { to: '/tenant', title: 'You’re all set', text: 'You can take this tour again from Settings → Help & support.' },
  ]
}
