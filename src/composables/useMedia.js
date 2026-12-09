import { onBeforeUnmount, ref } from 'vue'

// True while a CSS media query matches, e.g. const laptop = useMedia('(min-width: 1024px)')
export function useMedia(query) {
  const mq = typeof window !== 'undefined' && window.matchMedia ? window.matchMedia(query) : null
  const on = ref(Boolean(mq?.matches))
  const update = (e) => (on.value = e.matches)
  mq?.addEventListener('change', update)
  onBeforeUnmount(() => mq?.removeEventListener('change', update))
  return on
}
