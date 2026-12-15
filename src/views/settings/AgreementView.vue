<script setup>
import { ScrollText } from '@lucide/vue'
import { useTenant } from '@/composables/useTenant'
import SettingsSubpage from '@/components/SettingsSubpage.vue'
import AgreementsPanel from '@/components/AgreementsPanel.vue'
import EmptyState from '@/components/EmptyState.vue'

// Tenant: Settings → Tenancy agreement. The tenancy agreement their landlord uploaded (a PDF; older ones: photos)
// as a document card: tapping it opens it inside the app, page by page. It covers their whole stay. Only they and
// their landlord can open it (database/65). Settings pages also open before a tenant is in a room:
// then there is nothing to show yet.
const { tenant } = useTenant()
</script>

<template>
  <SettingsSubpage title="Tenancy agreement" subtitle="The tenancy agreement your landlord uploaded." :icon="ScrollText">
    <AgreementsPanel v-if="tenant?.propertyId" :tenant-id="tenant.id" inline />
    <div v-else class="sheet">
      <EmptyState kind="places" title="No house or room yet" text="Once you are connected to your landlord's house or room, your tenancy agreement shows here." />
    </div>
  </SettingsSubpage>
</template>
