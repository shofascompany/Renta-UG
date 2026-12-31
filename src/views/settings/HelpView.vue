<script setup>
import { computed, ref } from 'vue'
import { searcher } from '@/lib/search'
import { LifeBuoy, Search, Phone, Mail, MessageCircle, ChevronDown, ChevronRight, Compass, Rocket, Wallet, Building2, Users, CalendarClock, UserCog, Wrench, Crown, Home, ShieldCheck } from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import { useBillingStore } from '@/stores/billing'
import { useRentalStore } from '@/stores/rental'
import { formatUGX } from '@/utils/format'
import { replayOnboarding } from '@/lib/onboarding'
import SettingsSubpage from '@/components/SettingsSubpage.vue'
import AppLink from '@/components/AppLink.vue'
import EmptyState from '@/components/EmptyState.vue'

// Help & support: step-by-step guides and answers for the signed-in kind of account, with a search
// box, plus the ways to reach Renta UG. "Take the tour again" replays the welcome screens and guided tour.
const auth = useAuthStore()
const billing = useBillingStore()
const rental = useRentalStore()
const CONTACT = { phone: '0726 128782', phoneIntl: '+256726128782', email: 'rentaugcompany@gmail.com' }

// The tour shows the app's pages, so it's offered once the account is open: a landlord's subscription is
// active, a tenant is connected to their house
const canTour = computed(() =>
  auth.isLandlord ? !(billing.loaded && !billing.unavailable && !billing.mine.active) : Boolean(rental.tenantForUser(auth.user?.id)?.propertyId),
)
const p = computed(() => billing.settings.prices)
const max = computed(() => billing.settings.smallMaxUnits)

// Each topic: { title, icon, tile, items: [{ q, a: [paragraphs] or steps: [..] }] }
const landlordTopics = computed(() => [
  {
    title: 'Getting started',
    icon: Rocket,
    tile: 'tile-teal',
    items: [
      {
        q: 'How do I sign in the first time?',
        steps: [
          'Open Renta UG and tap Sign in.',
          'Type the email (or phone number) that Renta UG registered for you and tap Continue.',
          'Create your own password. You will use it every time after that.',
        ],
      },
      {
        q: 'What should I do first?',
        steps: [
          'Say how many houses and rooms you will register. Renta UG picks the package that fits.',
          'Pay your subscription (by mobile money, or in cash to Renta UG). Your account opens as soon as Renta UG confirms it.',
          'Add your properties: houses, or a rental with its rooms, and the monthly rent of each.',
          'Add your MTN and Airtel numbers and your bank accounts under Payments → Mobile money & bank, so tenants can pay you.',
          'Add your tenants and give each one their connection code.',
        ],
      },
      {
        q: 'Why can I only see Subscription, Inbox and Settings?',
        a: ['Your subscription is not active yet, or it has ended. Pay or renew on the Subscription page. Everything opens again as soon as Renta UG confirms the payment. Nothing you entered is lost.'],
      },
    ],
  },
  {
    title: 'Your subscription',
    icon: Crown,
    tile: 'tile-amber',
    items: [
      {
        q: 'What are the packages and prices?',
        a: [
          `Small scale: up to ${max.value} houses and rooms. ${formatUGX(p.value.small.monthly)} a month or ${formatUGX(p.value.small.yearly)} a year.`,
          `Big scale: any number of houses and rooms. ${formatUGX(p.value.big.monthly)} a month or ${formatUGX(p.value.big.yearly)} a year.`,
          'Paying for a year costs less than paying month by month.',
        ],
      },
      {
        q: 'How do I pay?',
        steps: [
          'Open Subscription and choose your package (Small or Big) and monthly or yearly.',
          'Choose the line to pay to: MTN or Airtel.',
          'Follow the instructions on screen to send the exact amount from your phone.',
          'Enter the full names registered on the line you paid from, and submit.',
          'Wait for Renta UG to check the money and confirm. You get a message in your Inbox.',
        ],
      },
      {
        q: 'What happens when I renew early?',
        a: ['The new period is added on top of the time you still have, so you never lose days. You get reminders 7, 3 and 1 days before the end, and on the last day.'],
      },
      {
        q: 'I have more houses and rooms than Small scale allows.',
        a: [`Small scale stops at ${max.value} houses and rooms. To add more, choose Big scale on the Subscription page.`],
      },
      {
        q: 'My payment was not confirmed.',
        a: ['Check you sent the exact amount to the number shown, and that the names you entered match the line you paid from. Then submit again, or contact Renta UG (details below) with the date and amount.'],
      },
    ],
  },
  {
    title: 'Properties and tenants',
    icon: Building2,
    tile: 'tile-sky',
    items: [
      {
        q: 'How do I add a property?',
        steps: [
          'Open Properties and tap Add property.',
          'Choose a single house, or a rental with several rooms.',
          'Give it a name, location and the monthly rent. Each room can have its own name and rent.',
        ],
      },
      {
        q: 'How do I add a tenant?',
        steps: [
          'Open the house or room (or Tenants) and tap Add tenant.',
          'Type the tenant’s phone number or email, then tap Add tenant.',
          'Renta asks: do you want to connect them to their app? Now: they can sign in straight away with that phone number or email, and the first time they add their details and choose a password. Later: connect them any time from their page. No need: a tenant without a smartphone, you record their payments for them.',
          'Or tap Get connection code instead and give the tenant the 6-character code. It works for 20 minutes.',
        ],
      },
      {
        q: 'The connection code does not work.',
        a: ['Codes expire after 20 minutes: create a new one. The tenant must sign in with the same email or phone number you typed for them.'],
      },
      {
        q: 'My tenant has no smartphone.',
        a: ['Add them and choose No need when asked about connecting them to the app. They appear under Tenants with everyone else: you record their payments and send them receipts. If they get a smartphone later, open their page and tap Connect tenant: they sign in with their phone number or email and create a password.'],
      },
      {
        q: 'How do I keep a tenant’s tenancy agreement?',
        steps: [
          'Open the tenant’s page (Tenants → the tenant).',
          'Under Tenancy agreement tap Upload: the camera opens. Take a photo of each page (up to 10), or tap the photos icon at the bottom right to choose them from the phone. Then tap the stack of photos at the bottom left.',
          'Check each page is clear (swipe to see the next one), then tap Upload: the pages are saved as one PDF. Only you and that tenant can open it, for their whole stay.',
          'To change or delete it later, open the agreement and tap ⋮ next to the zoom buttons.',
        ],
      },
      {
        q: 'Can one tenancy agreement be for a whole house or rental?',
        a: [
          'Yes. Open the house (or the rental) under Properties and upload it under Tenancy agreement, the same way. Every tenant of that house, or of every room in that rental, then sees it, including tenants you add later.',
          'A tenant who needs a different one: open their page and tap Change for them. Only that tenant gets the new one. Delete theirs to give them the house’s agreement again.',
        ],
      },
      {
        q: 'How do I move a tenant to another room?',
        steps: [
          'Open the tenant’s page (Tenants → the tenant) and tap Change next to Lives in.',
          'The card shows the room they live in now. Choose the empty house or room to move them to: you see its rent next to it.',
          'Tap Confirm move. The old room becomes empty and the tenant gets a notification.',
        ],
        a: ['It stays the same tenancy: their paid time, payments and receipts stay with them. Rent months already recorded keep their rent; the next ones are the new room’s rent.'],
      },
      {
        q: 'A tenant wants to leave.',
        a: ['Their request appears under Requests to leave with their reason and rating. Approve it to end the tenancy: the room becomes empty and the tenant moves to Records with all their history kept. Or decline it with a short note.'],
      },
    ],
  },
  {
    title: 'Payments and rent',
    icon: Wallet,
    tile: 'tile-violet',
    items: [
      {
        q: 'How do tenants pay me?',
        a: ['Tenants send mobile money straight to your MTN or Airtel number: Renta UG never holds the money. In the app they enter the amount and the names registered on the line they paid from. You then see it under Payments, waiting for you.'],
      },
      {
        q: 'How do I confirm a payment?',
        steps: [
          'Check on your phone that the money arrived.',
          'Open Payments and find it under Payments to confirm.',
          'Tap Confirm (you can correct the amount), or Reject with a reason.',
          'The tenant gets a notification, and their rental time extends straight away.',
        ],
      },
      {
        q: 'How do I record a payment?',
        a: [
          'Open Payments → Record payment (or Record payment on the tenant’s page), choose how it was paid: cash, mobile money or bank. Then choose the tenant, the amount and the date. It counts at once and the tenant is told.',
          'It works for every tenant, with the app or without a smartphone. If the tenant already sent that payment in the app, confirm it under Payments to confirm instead, so it is not counted twice.',
        ],
      },
      {
        q: 'How does rental time work?',
        a: [
          'You choose the date of the first payment: the tenant’s first month starts that day. Each month paid adds one month from where the last one ended.',
          'A month runs to the same date of the next month, from the day the tenant pays or from the day their last paid month ended: paid on 1 January for 1 month, it runs to 1 February; paid on 30 November, to 30 December. A month that starts on a date the next month does not have ends on that month’s last day (31 March → 30 April), and the month after is back on the 31st.',
          'A month is never shorter than 30 days: a month through February is 30 days and runs into March (from 10 February to 12 March), and the months after run on from there (to 12 April, then 12 May).',
          'Each month starts the day after the one before it ended: after a month that ends on 10 February, the next starts on 11 February. The first month starts on the day of the first payment.',
          'A tenant’s page shows their current payment: money that paid two months is one payment, from the day its first month starts to the day its last month ends. A payment made while days are still left shows below it as Paid ahead: it starts the day after the current one ends, then it becomes the current payment, and the tenant gets a notification that day.',
          'If a tenant pays late, the late days are “debt days”: the new month still ends one month after the old end.',
          'Part payments buy days: half a month’s rent gives half the days of that month. The rest stays as a balance; once the month is paid in full it counts as the whole month.',
        ],
      },
      {
        q: 'Where do I see what I collected?',
        a: ['Your dashboard shows this month. Transactions lists every amount received, and Reports shows charts month by month.'],
      },
      {
        q: 'How do I send a notice to tenants?',
        a: ['Open Notifications (or the send button) and write to one tenant or all of them. They get it in the app at once.'],
      },
    ],
  },
])

const tenantTopics = computed(() => [
  {
    title: 'Getting started',
    icon: Rocket,
    tile: 'tile-teal',
    items: [
      {
        q: 'How do I create my account?',
        steps: [
          'Tap Get started and enter your email.',
          'Choose a password and type it again to confirm. Your account is ready straight away.',
          'Or tap Continue with Google instead: no password needed. If your email already has a Renta account, enter its password once and Google is linked to it.',
          'Change your name and add your phone number any time in Settings → Account.',
        ],
      },
      {
        q: 'My landlord gave me app access with my phone number or email.',
        steps: [
          'On the sign-in page, type that phone number or email and tap Continue.',
          'Add your email: type it, or tap Continue with Google to use your Google email (you can then log in with Google too).',
          'Create your password. That’s it.',
        ],
      },
      {
        q: 'How do I connect to my house?',
        steps: [
          'Ask your landlord for your 6-character connection code.',
          'Enter it in the app. You only do this once.',
          'Codes work for 20 minutes, and only for the email or phone number your landlord registered for you.',
        ],
      },
    ],
  },
  {
    title: 'Paying rent',
    icon: Wallet,
    tile: 'tile-violet',
    items: [
      {
        q: 'How do I pay with mobile money?',
        steps: [
          'Tap Pay now and choose MTN or Airtel.',
          'Enter the amount you are paying.',
          'Follow the steps on screen to send the money to your landlord’s number.',
          'Enter the full names registered on the line you paid from, then submit.',
          'Your landlord checks the money and confirms. You get a notification.',
        ],
      },
      {
        q: 'Can I pay for several months at once?',
        a: [
          'Yes. Use Recharge to pay any unpaid rent plus up to 12 months ahead. Each month adds a full month to your rental time.',
          'If you pay while you still have days left, your new payment starts the day after your current one ends. You get a notification the day it starts.',
        ],
      },
      {
        q: 'Can I pay part of my rent?',
        a: [
          'Yes, any amount. Part of the rent buys part of the month in days: half the rent gives half the days of that month. The pay page shows exactly how many days your money lasts.',
          'The rest stays as your balance. On the Payments page tap Complete payment to top it up whenever you can; once the month is paid in full it counts as the whole month.',
        ],
      },
      {
        q: 'I paid in cash.',
        a: ['Ask your landlord to record it. It appears in your payment history as soon as they do.'],
      },
      {
        q: 'My payment is still waiting.',
        a: ['Your landlord has not confirmed it yet. If it takes long, call them from your dashboard. If it was rejected, the message tells you why.'],
      },
    ],
  },
  {
    title: 'Your rental time',
    icon: CalendarClock,
    tile: 'tile-sky',
    items: [
      {
        q: 'What is rental time?',
        a: [
          'The period your rent covers. It starts on the day of your first payment and grows by one month for every month you pay. Your dashboard shows the days left.',
          'Your month runs to the same date of the next month, from the day you pay or from the day your last paid month ended: paid on 1 December for 1 month, your rent runs to 1 January; paid on 30 November, to 30 December.',
        ],
      },
      {
        q: 'What are debt days?',
        a: ['If you pay after your month ended, the days in between are debt days. They are taken from your new month, so it still ends one month after the old end.'],
      },
      {
        q: 'Where are my receipts?',
        a: ['On the Payments page. Every confirmed payment has a receipt you can open and save as an image.', 'On a tenant’s page, tap Payments (or Recent months), then the payment: its page opens with the receipt to download or send on WhatsApp.'],
      },
    ],
  },
  {
    title: 'Your home',
    icon: Home,
    tile: 'tile-teal',
    items: [
      {
        q: 'How do I contact my landlord?',
        a: ['Your landlord’s phone number is on your dashboard: tap it to call or message.'],
      },
      {
        q: 'Where is my tenancy agreement?',
        a: ['Open Settings → Tenancy agreement (it is also on My home). It shows the tenancy agreement your landlord uploaded for you, or the one for your whole house: tap it to open it. Only your landlord and the tenants it is for can open it.'],
      },
      {
        q: 'How do I move out?',
        steps: [
          'Open My home and tap the request to leave.',
          'Rate the place, write a short review and say why you are leaving.',
          'Your landlord approves or declines. Once approved, your history is kept and your account is free to join a new house.',
        ],
      },
    ],
  },
])

const commonTopics = [
  {
    title: 'Your account',
    icon: UserCog,
    tile: 'tile-slate',
    items: [
      { q: 'I forgot my password.', steps: ['On the sign-in page, tap Forgot password.', 'Enter your email. We send you a link to choose a new password.'] },
      { q: 'How do I change my password or details?', a: ['Settings → tap your name at the top. Change your details or your password there.'] },
      {
        q: 'How do I get notifications on my phone?',
        a: [
          'Settings → Notifications → turn them on and allow them when your phone asks.',
          'On an iPhone, first add Renta UG to your Home Screen (Share → Add to Home Screen), then open it from there.',
        ],
      },
      {
        q: 'How do I delete my account?',
        a: [
          'Contact Renta UG (details below) from the email or phone number on your account. Say “Delete my account” and give your full name. We check it is really you, then delete it, normally within 30 days.',
          'Rent and payment records a landlord needs, or that the law requires, may be kept. A landlord’s properties and tenant records are deleted with the account, so download any reports first.',
        ],
      },
    ],
  },
  {
    title: 'Something is not working',
    icon: Wrench,
    tile: 'tile-amber',
    items: [
      { q: 'A page shows old information.', a: ['Pull the page down or reopen the app. Check that your phone has internet: without it you see an offline page.'] },
      { q: 'I did not get the email.', a: ['Look in your Spam, Junk or Promotions folder and mark it as “Not spam”. Wait a minute, then try again.'] },
      { q: 'The app says my account is suspended.', a: ['Only Renta UG can suspend an account. Contact us using the details below.'] },
    ],
  },
]

const topics = computed(() => [...(auth.isLandlord ? landlordTopics.value : tenantTopics.value), ...commonTopics])

// Search across questions and answers
const query = ref('')
const shown = computed(() => {
  if (!query.value.trim()) return topics.value
  const hit = searcher(query.value)
  return topics.value
    .map((t) => ({ ...t, items: t.items.filter((i) => hit(t.title, i.q, i.a, i.steps)) }))
    .filter((t) => t.items.length)
})
</script>

<template>
  <SettingsSubpage title="Help & support" :subtitle="auth.isLandlord ? 'Guides for landlords: subscription, properties, tenants and payments.' : 'Guides for tenants: your account, paying rent and your rental time.'" :icon="LifeBuoy">
    <div class="relative">
      <Search class="pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2 text-slate-400" />
      <input v-model="query" type="search" class="input pl-10" placeholder="Search help, e.g. “pay”, “code”, “password”" />
    </div>

    <!-- The welcome screens and guided tour, again -->
    <button v-if="canTour && !query.trim()" type="button" class="sheet flex w-full items-center gap-4 px-5 py-4 text-left transition-colors hover:bg-slate-50" @click="replayOnboarding">
      <span class="icon-tile tile-teal size-10! shrink-0 rounded-xl!"><Compass class="size-5" /></span>
      <span class="min-w-0 flex-1">
        <span class="block text-[15px] font-medium text-slate-900">Take the tour again</span>
        <span class="block text-sm text-slate-500">A quick walk through the app, screen by screen.</span>
      </span>
      <ChevronRight class="size-5 shrink-0 text-slate-400" />
    </button>

    <section v-for="t in shown" :key="t.title">
      <h2 class="section-title flex items-center gap-2.5">
        <span class="icon-tile size-8! rounded-xl!" :class="t.tile"><component :is="t.icon" class="size-4" /></span>
        {{ t.title }}
      </h2>
      <div class="sheet divide-y divide-slate-100">
        <details v-for="i in t.items" :key="i.q" class="qa group" :open="Boolean(query.trim())">
          <summary class="flex cursor-pointer list-none items-center justify-between gap-3 px-5 py-4 text-[15px] font-medium text-slate-900">
            {{ i.q }}
            <ChevronDown class="size-4.5 shrink-0 text-slate-400 transition-transform group-open:rotate-180" />
          </summary>
          <div class="px-5 pb-5 text-sm leading-relaxed text-slate-600">
            <ol v-if="i.steps" class="space-y-2">
              <li v-for="(s, n) in i.steps" :key="n" class="flex gap-3">
                <span class="step-num">{{ n + 1 }}</span><span>{{ s }}</span>
              </li>
            </ol>
            <p v-for="(para, n) in i.a ?? []" :key="n" :class="(n || i.steps) && 'mt-2'">{{ para }}</p>
          </div>
        </details>
      </div>
    </section>

    <div v-if="!shown.length" class="sheet"><EmptyState kind="search" :title="`Nothing matches “${query}”`" text="Try another word, or contact us below." /></div>

    <!-- Contact -->
    <section>
      <h2 class="section-title">Still need help?</h2>
      <div class="sheet p-5">
        <p class="text-sm text-slate-600">Talk to the Renta UG team by phone, WhatsApp or email. Tell us your name, the email or phone on your account, and what happened.</p>
        <div class="mt-4 grid gap-2 sm:grid-cols-3">
          <a :href="`tel:${CONTACT.phoneIntl}`" class="contact"><Phone class="size-4.5" /> Call {{ CONTACT.phone }}</a>
          <AppLink :phone="CONTACT.phoneIntl" class="contact"><MessageCircle class="size-4.5" /> WhatsApp</AppLink>
          <a :href="`mailto:${CONTACT.email}`" class="contact"><Mail class="size-4.5" /> Email us</a>
        </div>
        <p class="mt-4 flex items-start gap-2 text-xs text-slate-500">
          <ShieldCheck class="mt-px size-4 shrink-0 text-brand-600" />
          Renta UG will never ask for your password or your mobile money PIN. Never share them with anyone.
        </p>
      </div>
    </section>

    <p class="text-center text-xs text-slate-400">
      <Users class="mr-1 inline size-3.5" /> Looking for app information?
      <RouterLink :to="`${auth.home}/settings/about`" class="font-medium text-brand-700 hover:underline">About Renta UG</RouterLink>
    </p>
  </SettingsSubpage>
</template>

<style scoped>
.qa summary::-webkit-details-marker { display: none; }
.qa[open] summary { color: var(--color-brand-700); }
.step-num {
  display: inline-flex;
  width: 1.4rem;
  height: 1.4rem;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  border-radius: 9999px;
  font-size: 0.72rem;
  font-weight: 700;
  color: var(--color-brand-700);
  background: var(--color-brand-50);
}
.contact {
  display: inline-flex;
  height: 2.75rem;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  border-radius: 0.9rem;
  font-size: 0.875rem;
  font-weight: 600;
  color: var(--color-brand-700);
  background: var(--color-brand-50);
  transition: background-color 0.15s ease;
}
.contact:hover { background: var(--color-brand-100); }
</style>
