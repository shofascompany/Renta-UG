<script setup>
// Soft animated gradient backdrop shared by the sign-in and sign-up pages.
// Sits behind the page content and never takes clicks.
</script>

<template>
  <div class="auth-bg" aria-hidden="true">
    <span class="blob blob-1" />
    <span class="blob blob-2" />
    <span class="blob blob-3" />
  </div>
</template>

<style scoped>
.auth-bg {
  position: fixed;
  inset: 0;
  z-index: 0;
  overflow: hidden;
  pointer-events: none;
  /* Still (an animated background redrew the whole screen on every frame) */
  background: linear-gradient(135deg, var(--color-white), color-mix(in srgb, var(--color-brand-50) 45%, white) 50%, var(--color-white));
}
/* Soft blobs drawn as gradients and only moved (a blur filter on moving shapes was heavy for phones) */
.blob {
  position: absolute;
  border-radius: 9999px;
  opacity: 0.18;
  will-change: transform;
}
.blob-1 {
  width: 36rem; height: 36rem; top: -13rem; right: -11rem;
  background: radial-gradient(closest-side, var(--color-brand-100) 45%, transparent);
  animation: float-a 16s ease-in-out infinite;
}
.blob-2 {
  width: 32rem; height: 32rem; bottom: -12rem; left: -11rem;
  background: radial-gradient(closest-side, var(--color-sky-100) 45%, transparent);
  animation: float-b 20s ease-in-out infinite;
}
.blob-3 {
  width: 26rem; height: 26rem; top: calc(40% - 5rem); left: calc(55% - 5rem);
  background: radial-gradient(closest-side, var(--color-brand-50) 45%, transparent);
  animation: float-c 24s ease-in-out infinite;
}
@keyframes float-a { 50% { transform: translate(-60px, 70px) scale(1.12); } }
@keyframes float-b { 50% { transform: translate(80px, -60px) scale(1.15); } }
@keyframes float-c { 50% { transform: translate(-90px, -50px) scale(0.9); } }
@media (prefers-reduced-motion: reduce) {
  .auth-bg, .blob { animation: none; }
}
/* Dark mode: black, with a soft neutral light from the top (no colour wash) */
html.dark .auth-bg {
  animation: none;
  background:
    radial-gradient(60rem 34rem at 50% -12%, rgb(var(--glass) / 0.07), transparent 62%),
    radial-gradient(40rem 30rem at 50% 115%, rgb(var(--glass) / 0.03), transparent 60%),
    #000;
}
html.dark .blob { display: none; }
</style>
