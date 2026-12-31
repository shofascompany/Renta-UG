<script setup>
import { Smartphone, UserCog, ChevronRight } from '@lucide/vue'

// Add a tenant, the first question: with a smartphone (they join with a connection code and use the app) or without
// (the landlord manages them). Emits choose(managed). Used on a house's or room's page and on a rental's room list;
// the slot adds anything else under the two cards.
defineEmits(['choose'])
</script>

<template>
  <div class="space-y-3" data-add-kind>
    <p class="text-sm text-slate-500">Does the tenant have a smartphone?</p>
    <button type="button" class="kind-card kind-phone" data-add-kind-choice="phone" @click="$emit('choose', false)">
      <span class="kind-ico"><Smartphone class="size-6" /></span>
      <span class="min-w-0 flex-1 text-left">
        <span class="block text-base font-semibold">With a smartphone</span>
        <span class="block text-xs opacity-80">They join with a connection code and use the app</span>
      </span>
      <ChevronRight class="size-5 shrink-0 opacity-70" />
    </button>
    <button type="button" class="kind-card kind-managed" data-add-kind-choice="managed" @click="$emit('choose', true)">
      <span class="kind-ico"><UserCog class="size-6" /></span>
      <span class="min-w-0 flex-1 text-left">
        <span class="block text-base font-semibold">Without a smartphone</span>
        <span class="block text-xs opacity-80">You manage them and record their payments</span>
      </span>
      <ChevronRight class="size-5 shrink-0 opacity-70" />
    </button>
    <slot />
  </div>
</template>

<style scoped>
/* The same cards as Record a payment */
.kind-card {
  display: flex;
  width: 100%;
  align-items: center;
  gap: 0.9rem;
  border-radius: 1.25rem;
  padding: 1rem;
  color: #fff;
  transition: transform 0.15s ease, box-shadow 0.15s ease;
}
.kind-card:hover { transform: translateY(-2px); }
.kind-card:active { transform: scale(0.98); }
.kind-phone { background: linear-gradient(135deg, #14b8a6 0%, #0f766e 55%, #0a3b38 100%); box-shadow: 0 14px 28px -16px rgb(15 118 110 / 0.9); }
.kind-managed { background: linear-gradient(135deg, #a78bfa 0%, #7c3aed 50%, #4c1d95 100%); box-shadow: 0 14px 28px -16px rgb(109 40 217 / 0.9); }
.kind-ico {
  display: flex;
  width: 3rem;
  height: 3rem;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  border-radius: 0.95rem;
  background: rgb(var(--glass) / 0.18);
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.25);
}
</style>
