import { createRouter, createWebHistory } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import AppShell from '@/layouts/AppShell.vue'
import { isInstalledApp } from '@/lib/runtime'
import { updateThemeForPath } from '@/lib/theme'
import { innerScroller } from '@/lib/pageScroll'
import { watchBack } from '@/composables/useFilter'

// Settings: same screens for landlords and tenants; each option is its own page.
const settingsRoutes = (role) => [
  { path: 'settings', name: `${role}-settings`, component: () => import('@/views/settings/SettingsView.vue') },
  { path: 'settings/account', name: `${role}-settings-account`, component: () => import('@/views/settings/AccountView.vue') },
  { path: 'settings/password', name: `${role}-settings-password`, component: () => import('@/views/settings/PasswordView.vue') },
  { path: 'settings/notifications', name: `${role}-settings-notifications`, component: () => import('@/views/settings/NotificationsSettingsView.vue') },
  { path: 'settings/about', name: `${role}-settings-about`, component: () => import('@/views/settings/AboutView.vue') },
  { path: 'settings/help', name: `${role}-settings-help`, component: () => import('@/views/settings/HelpView.vue') },
  { path: 'settings/terms', name: `${role}-settings-terms`, component: () => import('@/views/settings/TermsView.vue') },
]

const routes = [
  // In a browser the first page is the landing site. Inside the installed app (home-screen app, Play Store /
  // App Store app) people go straight to the app.
  {
    path: '/',
    name: 'landing',
    component: () => import('@/views/LandingView.vue'),
    meta: { public: true },
    beforeEnter: () => {
      if (!isInstalledApp()) return true
      const auth = useAuthStore()
      return auth.isAuthenticated ? auth.home : { name: 'login' }
    },
  },

  // Public pages the app stores ask for
  { path: '/privacy', name: 'privacy', component: () => import('@/views/PublicInfoView.vue'), meta: { public: true, page: 'privacy' } },
  { path: '/terms', name: 'terms', component: () => import('@/views/PublicInfoView.vue'), meta: { public: true, page: 'terms' } },
  { path: '/delete-account', name: 'delete-account', component: () => import('@/views/PublicInfoView.vue'), meta: { public: true, page: 'delete-account' } },

  // Landlords and tenants sign in here; the app sends each to their own area.
  { path: '/login', name: 'login', component: () => import('@/views/LoginView.vue'), meta: { guest: true } },
  // New account: email, then a password (typed twice). No emailed code: straight to the dashboard and its tour
  { path: '/signup', name: 'signup', component: () => import('@/views/SignupView.vue'), meta: { guest: true } },
  { path: '/verify-email', redirect: '/signup' }, // old links

  // Forgot password: enter the email → the app emails a link → choose a new password → back to sign in
  { path: '/forgot-password', name: 'forgot-password', component: () => import('@/views/ForgotPasswordView.vue'), meta: { guest: true } },
  { path: '/reset-password', name: 'reset-password', component: () => import('@/views/ResetPasswordView.vue'), meta: { public: true } },

  // The one-time link a landlord sends on WhatsApp → the landing site. After it, signing in on Android needs the app.
  { path: '/i/:token', name: 'invite-link', component: () => import('@/views/InviteLinkView.vue'), meta: { public: true } },
  // The QR code on a house / room (database/70): a welcome to that room, then "Log in". /r: scan or type a code
  { path: '/r/:code?', name: 'room', component: () => import('@/views/RoomWelcomeView.vue'), meta: { public: true } },
  // "Log in" from a room: email → password (has an account) or a new password (new), then into the room
  { path: '/r/:code/join', name: 'room-join', component: () => import('@/views/RoomJoinView.vue'), meta: { public: true } },
  // A room that already has a tenant with an account: "Sign in" → their account's email shown, its password → their dashboard
  { path: '/r/:code/sign-in', name: 'room-sign-in', component: () => import('@/views/RoomSignInView.vue'), meta: { public: true } },
  // Android: install the app, then open it (everyone else goes straight to sign-in)
  { path: '/join', redirect: '/' }, // old links: no phone has to install the app any more

  // Landlord's first sign-in: choose their own password (shown only until they do).
  { path: '/set-password', name: 'set-password', component: () => import('@/views/SetPasswordView.vue'), meta: { role: 'landlord' } },

  // Tenant's first sign-in after their landlord gave them app access: add email + password.
  { path: '/complete-account', name: 'complete-account', component: () => import('@/views/CompleteAccountView.vue'), meta: { role: 'tenant' } },

  // Main admin (superadmin) only.
  { path: '/admin2026', name: 'admin-login', component: () => import('@/views/AdminLoginView.vue'), meta: { guest: true } },

  {
    path: '/tenant',
    component: AppShell,
    meta: { role: 'tenant' },
    children: [
      { path: '', name: 'tenant-dashboard', component: () => import('@/views/tenant/DashboardView.vue') },
      { path: 'home', name: 'tenant-home', component: () => import('@/views/tenant/MyHomeView.vue') },
      { path: 'payments', name: 'tenant-payments', component: () => import('@/views/tenant/PaymentsView.vue') },
      { path: 'recharge', redirect: { name: 'tenant-pay' } }, // Recharge goes straight to paying (old links too)
      // Mobile money straight to the landlord: choose the SIM, then the steps (?sim=mtn)
      { path: 'pay', name: 'tenant-pay', component: () => import('@/views/tenant/PayView.vue'), meta: { focus: true } },
      { path: 'leave', name: 'tenant-leave', component: () => import('@/views/tenant/LeaveView.vue'), meta: { focus: true } },
      { path: 'notifications', name: 'tenant-notifications', component: () => import('@/views/tenant/NotificationsView.vue') },
      // Utilities their landlord charges (database/79): the list and their payments (?tab=payments), one utility as a
      // full page, and paying it (as rent)
      { path: 'utilities', name: 'tenant-utilities', component: () => import('@/views/tenant/UtilitiesView.vue') },
      { path: 'utilities/payment/:id', name: 'tenant-utility-payment', component: () => import('@/views/UtilityPaymentView.vue'), props: true, meta: { focus: true } },
      { path: 'utilities/:id', name: 'tenant-utility', component: () => import('@/views/tenant/UtilityDetailView.vue'), props: true, meta: { focus: true } },
      { path: 'utilities/:id/pay', name: 'tenant-utility-pay', component: () => import('@/views/tenant/UtilityPayView.vue'), props: true, meta: { focus: true } },
      ...settingsRoutes('tenant'),
      // Settings → Tenancy agreement: the signed agreement their landlord uploaded
      { path: 'settings/agreement', name: 'tenant-settings-agreement', component: () => import('@/views/settings/AgreementView.vue') },
    ],
  },

  {
    path: '/landlord',
    component: AppShell,
    meta: { role: 'landlord' },
    children: [
      { path: '', name: 'landlord-dashboard', component: () => import('@/views/landlord/DashboardView.vue') },
      { path: 'reports', name: 'landlord-reports', component: () => import('@/views/landlord/ReportsView.vue') },
      { path: 'properties', name: 'landlord-properties', component: () => import('@/views/landlord/PropertiesView.vue') },
      { path: 'properties/:id', name: 'landlord-property', component: () => import('@/views/landlord/PropertyDetailView.vue'), props: true },
      { path: 'rentals/:id', name: 'landlord-rental', component: () => import('@/views/landlord/RentalDetailView.vue'), props: true },
      { path: 'earnings', name: 'landlord-earnings', component: () => import('@/views/landlord/EarningsView.vue') },
      { path: 'revenue', name: 'landlord-revenue', component: () => import('@/views/landlord/RevenueView.vue') },
      // Tenants without a smartphone are on the Tenants pages with everyone else (older links still work)
      { path: 'managed', redirect: (to) => ({ path: '/landlord/tenants', query: { ...to.query, show: 'managed' } }) },
      { path: 'managed/:id', redirect: (to) => ({ path: `/landlord/tenants/${to.params.id}`, query: to.query }) },
      { path: 'tenants', name: 'landlord-tenants', component: () => import('@/views/landlord/TenantsView.vue') },
      { path: 'tenants/:id', name: 'landlord-tenant', component: () => import('@/views/landlord/TenantView.vue'), props: true, meta: { focus: true } },
      // A tenant's Recent months and Payments, every one, each opening its own page (the two buttons on their page)
      { path: 'tenants/:id/months', name: 'landlord-tenant-months', component: () => import('@/views/landlord/TenantHistoryView.vue'), props: (to) => ({ id: to.params.id, kind: 'months' }), meta: { focus: true } },
      { path: 'tenants/:id/payments', name: 'landlord-tenant-payments', component: () => import('@/views/landlord/TenantHistoryView.vue'), props: (to) => ({ id: to.params.id, kind: 'payments' }), meta: { focus: true } },
      { path: 'records', name: 'landlord-records', component: () => import('@/views/landlord/RecordsView.vue') },
      { path: 'payments', name: 'landlord-payments', component: () => import('@/views/landlord/PaymentsView.vue') },
      // One rent month and the payments towards it, as a full page (receipt, WhatsApp, Reverse payment)
      { path: 'payments/:id', name: 'landlord-payment', component: () => import('@/views/landlord/PaymentDetailView.vue'), props: true, meta: { focus: true } },
      // Utilities tenants pay on top of rent (database/79): ?tab=record | records, one payment as a full page
      // (?reject=1 opens on "why"), and one utility's own page. Add a utility (?name=Water starts with that name)
      // and change one, as a full page
      { path: 'utilities', name: 'landlord-utilities', component: () => import('@/views/landlord/UtilitiesView.vue') },
      { path: 'utilities/new', name: 'landlord-utility-new', component: () => import('@/views/landlord/UtilityFormView.vue'), meta: { focus: true } },
      { path: 'utilities/payment/:id', name: 'landlord-utility-payment', component: () => import('@/views/UtilityPaymentView.vue'), props: true, meta: { focus: true } },
      { path: 'utilities/:id/edit', name: 'landlord-utility-edit', component: () => import('@/views/landlord/UtilityFormView.vue'), props: true, meta: { focus: true } },
      { path: 'utilities/:id', name: 'landlord-utility', component: () => import('@/views/landlord/UtilityDetailView.vue'), props: true },
      { path: 'notifications', name: 'landlord-notifications', component: () => import('@/views/landlord/NotificationsView.vue') },
      { path: 'inbox', name: 'landlord-inbox', component: () => import('@/views/InboxView.vue') },
      { path: 'move-outs', name: 'landlord-move-outs', component: () => import('@/views/MoveOutsView.vue') },
      // Monthly / yearly subscription to Renta UG: status, plans, pay with mobile money, billing history
      { path: 'subscription', name: 'landlord-subscription', component: () => import('@/views/landlord/SubscriptionView.vue') },
      { path: 'messages', redirect: '/landlord/notifications' },
      ...settingsRoutes('landlord'),
    ],
  },

  {
    // Children use absolute paths so /admin2026 itself stays the login page.
    path: '/_admin',
    component: AppShell,
    meta: { role: 'superadmin' },
    children: [
      { path: '/admin2026/overview', name: 'super-overview', component: () => import('@/views/super/OverviewView.vue') },
      { path: '/admin2026/landlords', name: 'super-landlords', component: () => import('@/views/super/LandlordsView.vue') },
      { path: '/admin2026/landlords/:id', name: 'super-landlord', component: () => import('@/views/super/LandlordDetailView.vue'), props: true },
      { path: '/admin2026/tenants', name: 'super-tenants', component: () => import('@/views/super/TenantsView.vue') },
      { path: '/admin2026/tenants/:id', name: 'super-tenant', component: () => import('@/views/super/TenantDetailView.vue'), props: true },
      { path: '/admin2026/properties', name: 'super-properties', component: () => import('@/views/super/PropertiesView.vue') },
      { path: '/admin2026/room-codes', name: 'super-room-codes', component: () => import('@/views/super/RoomCodesView.vue') },
      { path: '/admin2026/room-codes/sticker/:code', name: 'super-sticker', component: () => import('@/views/super/StickerSetupView.vue'), props: true },
      { path: '/admin2026/transactions', name: 'super-transactions', component: () => import('@/views/super/TransactionsView.vue') },
      { path: '/admin2026/reports', name: 'super-reports', component: () => import('@/views/super/ReportsView.vue') },
      { path: '/admin2026/subscriptions', name: 'super-subscriptions', component: () => import('@/views/super/SubscriptionsView.vue') },
      // Utilities: every landlord → their utilities → one utility in full (database/79)
      { path: '/admin2026/utilities', name: 'super-utilities', component: () => import('@/views/super/UtilitiesView.vue') },
      { path: '/admin2026/utilities/payment/:id', name: 'super-utility-payment', component: () => import('@/views/UtilityPaymentView.vue'), props: true, meta: { focus: true } },
      { path: '/admin2026/utilities/:landlordId', name: 'super-landlord-utilities', component: () => import('@/views/super/LandlordUtilitiesView.vue'), props: true },
      { path: '/admin2026/utilities/:landlordId/:id', name: 'super-utility', component: () => import('@/views/super/UtilityView.vue'), props: true },
      { path: '/admin2026/broadcast', name: 'super-broadcast', component: () => import('@/views/super/BroadcastView.vue') },
      { path: '/admin2026/activity', name: 'super-activity', component: () => import('@/views/super/ActivityView.vue') },
      { path: '/admin2026/archives', name: 'super-archives', component: () => import('@/views/super/ArchivesView.vue') },
      { path: '/admin2026/archives/:id', name: 'super-archive', component: () => import('@/views/super/ArchivesView.vue'), props: true },
      { path: '/admin2026/downloads', name: 'super-downloads', component: () => import('@/views/super/DownloadsView.vue') },
      { path: '/admin2026/ratings', name: 'super-ratings', component: () => import('@/views/super/RatingsView.vue') },
      { path: '/admin2026/system', name: 'super-system', component: () => import('@/views/super/SystemView.vue') },
      // Cash and requests to leave are handled by landlords; old links go to the activity timeline
      { path: '/admin2026/cash', redirect: '/admin2026/activity' },
      { path: '/admin2026/inbox', name: 'super-inbox', component: () => import('@/views/InboxView.vue') },
      { path: '/admin2026/move-outs', redirect: '/admin2026/activity' },
    ],
  },

  { path: '/:pathMatch(.*)*', redirect: '/' },
]

const router = createRouter({
  history: createWebHistory(),
  routes,
  // A link to "#some-section" opens the page right at that section (below the sticky top bar).
  // The section can take a few frames to render, so wait for it briefly; otherwise start at the top.
  // Phones inside the app scroll <body>, not the page (lib/pageScroll.js): that is moved here, by hand.
  scrollBehavior: (to) => {
    const inner = innerScroller()
    if (!to.hash) {
      if (inner) inner.scrollTop = 0
      return { top: 0 }
    }
    return new Promise((resolve) => {
      let tries = 0
      const find = () => {
        const el = document.getElementById(decodeURIComponent(to.hash.slice(1)))
        const body = innerScroller()
        if (el && body) {
          body.scrollTop += el.getBoundingClientRect().top - 84
          resolve(false)
        } else if (el) resolve({ el, top: 84 })
        else if (tries++ > 60) {
          if (body) body.scrollTop = 0
          resolve({ top: 0 })
        } else requestAnimationFrame(find)
      }
      find()
    })
  },
})

router.beforeEach(async (to) => {
  const auth = useAuthStore()
  await auth.init()
  if (to.meta.public) return true
  if (to.meta.guest) return auth.isAuthenticated ? auth.home : true
  if (!auth.isAuthenticated) {
    const area = to.matched.find((r) => r.meta.role)?.meta.role
    return area === 'superadmin' ? { name: 'admin-login' } : { name: 'login', query: { redirect: to.fullPath } }
  }
  // Signed in but the profile didn't load: try again, never guess "tenant" (that sent new landlords to
  // the tenant connection-code screen). Still nothing → sign out with a clear message.
  if (!auth.profile) {
    await auth.loadProfile()
    if (!auth.profile) {
      await auth.signOut().catch(() => {})
      return { name: 'login', query: { why: 'profile' } }
    }
  }

  const role = to.matched.find((r) => r.meta.role)?.meta.role
  if (role && role !== auth.role) return auth.home

  // Landlord on a temporary password → must set their own before anything else
  if (auth.needsPassword && to.name !== 'set-password') return { name: 'set-password' }
  if (!auth.needsPassword && to.name === 'set-password') return auth.home

  // Tenant given app access by their landlord → add email + password before anything else
  if (auth.needsSetup && to.name !== 'complete-account') return { name: 'complete-account' }
  if (!auth.needsSetup && to.name === 'complete-account') return auth.home
  return true
})

// Public pages stay light; dark mode (when the device uses it) applies inside the app
// (a cancelled or redirected-away navigation keeps the page that is actually on screen)
router.afterEach((to, from, failure) => updateThemeForPath(failure ? router.currentRoute.value.path : to.path))

watchBack(router) // filters come back as they were when someone goes Back

export default router
