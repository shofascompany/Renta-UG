<script setup>
import ConfirmDialog from '@/components/ConfirmDialog.vue'
import InstallBanner from '@/components/InstallBanner.vue'
</script>

<template>
  <RouterView />
  <ConfirmDialog />
  <InstallBanner />
</template>
