<script setup>
import { ScrollText } from '@lucide/vue'
import { useTenant } from '@/composables/useTenant'
import SettingsSubpage from '@/components/SettingsSubpage.vue'
import AgreementsPanel from '@/components/AgreementsPanel.vue'
import EmptyState from '@/components/EmptyState.vue'

// Tenant: Settings → Tenancy agreement. The signed agreement their landlord uploaded, with the photo right on the page
// (tap it to open it full size), and the time it covers: their whole stay. Only they and their landlord can open it
// (database/65). Settings pages also open before a tenant is in a room: then there is nothing to show yet.
const { tenant } = useTenant()
</script>

<template>
  <SettingsSubpage title="Tenancy agreement" subtitle="The signed agreement your landlord uploaded." :icon="ScrollText">
    <AgreementsPanel v-if="tenant?.propertyId" :tenant-id="tenant.id" inline />
    <div v-else class="sheet">
      <EmptyState kind="places" title="No house or room yet" text="Once you are connected to your landlord's house or room, your tenancy agreement shows here." />
    </div>
  </SettingsSubpage>
</template>
