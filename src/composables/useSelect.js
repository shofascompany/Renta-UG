import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { useLongPress } from './useLongPress'

// Choosing several rows (e.g. notifications to delete):
//   • press and hold a row (phone) or right-click it (computer) → it is selected
//   • while any row is selected, a tap selects / unselects a row instead of opening it
//   • Escape, or clear(), unselects everything. Rows that leave the list leave the selection too.
//
//   const pick = useSelect(() => list.value.map((n) => n.id))
//   <button v-bind="pick.row(n.id)" :class="pick.has(n.id) && 'nt-picked'" @click="pick.tap(n.id) || open(n)">
export function useSelect(allIds) {
  const picked = ref(new Set())
  const count = computed(() => picked.value.size)
  const active = computed(() => picked.value.size > 0)
  const has = (id) => picked.value.has(id)
  const ids = () => [...picked.value]

  function toggle(id) {
    const next = new Set(picked.value)
    if (!next.delete(id)) next.add(id)
    picked.value = next
  }
  function clear() {
    if (picked.value.size) picked.value = new Set()
  }

  // Phones send a "contextmenu" as well while a finger is held down, before or after our own timer.
  // A hold only ever selects, and the second signal of the same hold is ignored, so it never undoes itself.
  let last = { id: null, at: 0 }
  const justPicked = (id) => last.id === id && Date.now() - last.at < 900
  const lp = useLongPress((_, id) => {
    if (!has(id)) toggle(id)
    last = { id, at: Date.now() }
  })

  // For the row's @click: true when the click was used for selecting (so the row must not open)
  function tap(id) {
    if (lp.consumed() || justPicked(id)) return true
    if (!active.value) return false
    toggle(id)
    return true
  }

  const row = (id) => ({
    class: 'press-row',
    onPointerdown: (e) => lp.start(e, id),
    onPointermove: lp.move,
    onPointerup: lp.cancel,
    onPointerleave: lp.cancel,
    onPointercancel: lp.cancel,
    onContextmenu: (e) => {
      e.preventDefault() // not the browser's own menu
      lp.cancel()
      if (justPicked(id)) return
      toggle(id) // right-click a selected row again to unselect it
      last = { id, at: Date.now() }
    },
  })

  // Deleted elsewhere (another device, live update): drop it from the selection
  watch(allIds, (list) => {
    if (!picked.value.size) return
    const still = new Set(list)
    const kept = ids().filter((id) => still.has(id))
    if (kept.length !== picked.value.size) picked.value = new Set(kept)
  })

  const onKey = (e) => e.key === 'Escape' && clear()
  watch(active, (on) => window[on ? 'addEventListener' : 'removeEventListener']('keydown', onKey))
  onBeforeUnmount(() => window.removeEventListener('keydown', onKey))

  return { count, active, has, ids, toggle, clear, tap, row }
}
