<script setup>
import { computed } from 'vue'

// A link that opens a social / mail app straight in the app on phones, not in the browser.
//  WhatsApp (app="whatsapp", phone, text)
//   Android: an intent link → opens WhatsApp (or WhatsApp Business) directly; the browser only as a
//            fallback when WhatsApp isn't installed.
//   iPhone:  the whatsapp:// link opens the app; if nothing opens within a moment, the web page does.
//   Computer: wa.me, which hands over to WhatsApp Desktop when it's installed.
//  Gmail (app="gmail", email, subject, text)
//   Android: opens the Gmail app with a new email ready; Gmail on the web when the app isn't installed.
//   iPhone:  the Gmail app (googlegmail://); Gmail on the web if it isn't installed.
//   Computer: Gmail's "new email" page in a new tab.
// Usage: <AppLink app="whatsapp" phone="256772123456" text="Hello" class="…">WhatsApp</AppLink>
//        <AppLink app="gmail" email="landlord@gmail.com" subject="Rent" class="…">Email</AppLink>
const props = defineProps({
  app: { type: String, default: 'whatsapp' },
  phone: { type: String, default: '' }, // international digits, e.g. 256772123456 (empty = choose a chat)
  email: { type: String, default: '' },
  subject: { type: String, default: '' },
  text: { type: String, default: '' },
})

const ua = typeof navigator !== 'undefined' ? navigator.userAgent : ''
const isAndroid = /Android/i.test(ua)
const isIOS = /iP(hone|ad|od)/.test(ua) || (typeof navigator !== 'undefined' && navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)
const gmail = computed(() => props.app === 'gmail')
const enc = encodeURIComponent

// WhatsApp
const digits = computed(() => String(props.phone ?? '').replace(/\D/g, ''))
const query = computed(() => [digits.value && `phone=${digits.value}`, props.text && `text=${enc(props.text)}`].filter(Boolean).join('&'))

// Gmail
const to = computed(() => String(props.email ?? '').trim())
const mailQuery = computed(() => [props.subject && `subject=${enc(props.subject)}`, props.text && `body=${enc(props.text)}`].filter(Boolean).join('&'))

const web = computed(() =>
  gmail.value
    ? `https://mail.google.com/mail/?view=cm&fs=1&to=${enc(to.value)}${props.subject ? `&su=${enc(props.subject)}` : ''}${props.text ? `&body=${enc(props.text)}` : ''}`
    : `https://wa.me/${digits.value}${props.text ? `?text=${enc(props.text)}` : ''}`,
)

const href = computed(() => {
  if (gmail.value) {
    const q = mailQuery.value ? `?${mailQuery.value}` : ''
    if (isAndroid) return `intent:${to.value}${q}#Intent;scheme=mailto;package=com.google.android.gm;S.browser_fallback_url=${enc(web.value)};end`
    if (isIOS) return `googlegmail:///co?to=${enc(to.value)}${mailQuery.value ? `&${mailQuery.value}` : ''}`
    return web.value
  }
  if (isAndroid) return `intent://send?${query.value}#Intent;scheme=whatsapp;S.browser_fallback_url=${enc(web.value)};end`
  if (isIOS) return `whatsapp://send?${query.value}`
  return web.value
})
const opensApp = computed(() => isAndroid || isIOS)

// iPhone: if the app isn't installed the app link does nothing, so fall back to the web page
function onClick() {
  if (!isIOS) return
  const started = Date.now()
  const timer = setTimeout(() => {
    if (document.visibilityState === 'visible' && Date.now() - started < 2500) window.location.href = web.value
  }, 1500)
  const left = () => {
    if (document.visibilityState === 'hidden') clearTimeout(timer)
  }
  document.addEventListener('visibilitychange', left, { once: true })
}
</script>

<template>
  <a :href="href" :target="opensApp ? undefined : '_blank'" :rel="opensApp ? undefined : 'noopener'" @click="onClick"><slot /></a>
</template>
