<script setup>
import LogoMark from './LogoMark.vue'

// `link` (default): the logo is a link to the home page.
// `:link="false"`: a plain picture, for when the logo sits inside a button (e.g. the one that opens the side menu),
// so tapping it does that job instead of following a link.
defineProps({ link: { type: Boolean, default: true } })
</script>

<template>
  <component :is="link ? 'RouterLink' : 'span'" :to="link ? '/' : undefined" class="flex items-center gap-2">
    <LogoMark class="size-7" />
    <span class="text-[17px] font-semibold tracking-tight text-slate-900">Renta<span class="logo-ug text-brand-600"> UG</span></span>
  </component>
</template>

<!-- Not scoped: it must follow the .dark class on <html>. The house icon itself is never changed by dark mode. -->
<style>
/* Dark mode: "UG" in the same teal as the icon (not the bright aqua the dark theme gives brand colours) */
html.dark .logo-ug {
  color: transparent;
  background: linear-gradient(135deg, #5eead4 0%, #2dd4bf 55%, #14b8a6 100%);
  -webkit-background-clip: text;
  background-clip: text;
}
</style>
