<script setup>
import { Lock, ArrowRight } from '@lucide/vue'

// A landlord page opened without an active subscription (layouts/AppShell.vue): only these words and the way
// to the subscription page. The overview, Subscription, Inbox and Settings stay open.
defineProps({ expired: Boolean })
</script>

<template>
  <div class="sheet mx-auto flex max-w-lg flex-col items-center px-6 py-14 text-center" role="status">
    <span class="icon-disc disc-brand size-16 rounded-2xl"><Lock class="size-7" /></span>
    <h1 class="mt-5 text-xl font-bold tracking-tight text-slate-900">{{ expired ? 'Renew your subscription' : 'Subscribe to use this page' }}</h1>
    <p class="mt-2 max-w-sm text-sm leading-relaxed text-slate-500">
      {{
        expired
          ? 'Your subscription has ended. Renew it to access all the features of Renta UG again.'
          : 'Subscribe to Renta UG to access all the features of this web application.'
      }}
    </p>
    <RouterLink to="/landlord/subscription" class="btn-primary mt-7 h-12 rounded-2xl px-6 text-base">
      {{ expired ? 'Renew subscription' : 'Subscribe now' }} <ArrowRight class="size-4.5" />
    </RouterLink>
  </div>
</template>
