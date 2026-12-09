<script setup>
import { computed, ref, watch } from 'vue'
import { Unlink, CheckCircle2, Trash2, Recycle, ShieldCheck } from '@lucide/vue'
import EmailCodeModal from '@/components/super/EmailCodeModal.vue'
import ReasonPicker from '@/components/super/ReasonPicker.vue'
import { api } from '@/lib/api'
import { useRentalStore } from '@/stores/rental'

// Main admin: take the room off a registered sticker (server/roomStickers.js · database/74 + 76).
//   1. the 6-digit code emailed to the owner is checked first (nothing changes yet)
//   2. WHY: a dropdown with a search box; "Other reason" to type one that isn't listed (it joins the list)
//   3. can the sticker still be used?  yes → it is blank again, ready for any room · no → it is deleted for good
// The room itself is NOT deleted: it keeps its tenants and payments, it just has no sticker.
const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  sticker: { type: String, required: true }, // its 8-digit code
  room: { type: Object, default: null }, // { id, title }: the room it is on now
})
const emit = defineEmits(['removed'])
const rental = useRentalStore()

const checked = ref(null) // after the code: { pass, place, reasons }
const reason = ref('')
const usable = ref('') // '' (not chosen yet) | 'yes' | 'no'
const busy = ref(false)
const error = ref('')
const result = ref(null) // what was done: { kept, place, reason }

watch(open, (v) => {
  if (!v || busy.value) return
  checked.value = null
  reason.value = ''
  usable.value = ''
  error.value = ''
  result.value = null
})

const place = computed(() => checked.value?.place || props.room?.title || 'the room')
const doneTitle = computed(() => (result.value ? (result.value.kept ? 'Sticker is blank again' : 'Sticker deleted') : 'Why is the room coming off?'))
const ready = computed(() => Boolean(reason.value) && Boolean(usable.value))

const request = () => api('/api/admin/room-codes/unassign-request', { sticker: props.sticker })
// The code is checked; nothing changes until the reason and the choice are given below
async function verify(code) {
  checked.value = await api('/api/admin/room-codes/unassign-verify', { sticker: props.sticker, code })
  return checked.value
}

async function finish() {
  if (!ready.value || busy.value) return
  busy.value = true
  error.value = ''
  try {
    const res = await api('/api/admin/room-codes/unassign-confirm', {
      sticker: props.sticker,
      pass: checked.value.pass,
      reason: reason.value,
      keep: usable.value === 'yes',
    })
    rental.setRoomCode(res.fromId, null, null)
    result.value = res
    emit('removed', res)
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <EmailCodeModal
    v-model="open"
    title="Remove room"
    :done-title="doneTitle"
    :digits="6"
    :request="request"
    :confirm="verify"
    confirm-label="Check the code"
    busy-text="Checking the code…"
    :icon="Unlink"
  >
    <template #intro>
      <p class="mt-4 text-lg font-semibold text-slate-900">Take {{ room?.title || 'the room' }} off this sticker?</p>
      <ul class="facts mt-4 space-y-2 rounded-2xl p-3 text-left text-sm leading-relaxed text-slate-600">
        <li>A <b>6-digit code</b> is emailed to the owner first.</li>
        <li>Then you say <b>why</b>, and whether the sticker <b>can still be used</b>: kept as a blank sticker, or deleted for good.</li>
        <li>{{ room?.title || 'The room' }} is <b>not deleted</b>. Its tenants and payments stay; it just has no sticker.</li>
      </ul>
    </template>

    <template #done="{ close }">
      <!-- What was done -->
      <div v-if="result" class="text-center">
        <span class="icon-disc mx-auto size-14 rounded-2xl" :class="result.kept ? 'disc-emerald' : 'disc-slate'">
          <CheckCircle2 v-if="result.kept" class="size-7" /><Trash2 v-else class="size-7" />
        </span>
        <p class="mt-4 text-lg font-semibold text-slate-900">{{ result.kept ? 'The sticker is blank' : 'The sticker was deleted' }}</p>
        <p class="mt-2 text-sm leading-relaxed text-slate-600">
          {{ result.place }} no longer has a sticker.
          <template v-if="result.kept">Register this one for a room whenever you're ready.</template>
          <template v-else>This sticker never works again: scanning it says so. Throw it away.</template>
        </p>
        <p class="reason-note mt-3 rounded-xl px-3 py-2 text-xs text-slate-600">Reason: <b class="text-slate-800">{{ result.reason }}</b></p>
        <button type="button" class="btn-primary mt-5 h-12 w-full" @click="close">{{ result.kept ? 'Register it for a room' : 'Done' }}</button>
      </div>

      <!-- The code was right: why, and can the sticker still be used? -->
      <div v-else>
        <div class="flex items-start gap-3 rounded-2xl bg-brand-50 p-3.5">
          <ShieldCheck class="mt-0.5 size-5 shrink-0 text-brand-700" />
          <p class="text-sm text-slate-700">Code accepted. Nothing has changed yet: say why {{ place }} is coming off this sticker.</p>
        </div>

        <ReasonPicker
          v-model="reason"
          class="mt-5"
          :reasons="checked?.reasons ?? []"
          label="Why is the room coming off?"
          placeholder="Choose a reason"
          other-placeholder="What happened to the sticker?"
          input-id="remove-reason"
        />

        <label for="sticker-usable" class="mt-5 block text-sm font-medium text-slate-700">Can the sticker still be used?</label>
        <select id="sticker-usable" v-model="usable" class="input mt-1.5 h-12 text-base">
          <option value="" disabled>Choose</option>
          <option value="yes">Yes: keep it as a blank sticker</option>
          <option value="no">No: delete the sticker</option>
        </select>
        <div v-if="usable" class="choice mt-2.5 flex items-start gap-2.5 rounded-xl p-3 text-sm leading-relaxed" :class="usable === 'no' ? 'choice-delete' : 'choice-keep'">
          <Recycle v-if="usable === 'yes'" class="mt-0.5 size-4.5 shrink-0" /><Trash2 v-else class="mt-0.5 size-4.5 shrink-0" />
          <p v-if="usable === 'yes'">Only the room comes off. The sticker stays, blank: scan it to register it for any room.</p>
          <p v-else>The room comes off and the sticker is <b>deleted</b>. It never works again, even if it is found, and its code is never given to another sticker.</p>
        </div>

        <p v-if="error" class="form-error mt-4" role="alert">{{ error }}</p>
        <button
          type="button"
          class="mt-5 h-12 w-full"
          :class="usable === 'no' ? 'btn btn-delete rounded-[0.875rem] font-semibold' : 'btn-primary'"
          :disabled="!ready || busy"
          :data-busy="busy"
          @click="finish"
        >
          <template v-if="busy">{{ usable === 'no' ? 'Deleting the sticker…' : 'Removing the room…' }}</template>
          <template v-else-if="!reason">Choose a reason first</template>
          <template v-else-if="!usable">Say if the sticker can still be used</template>
          <template v-else-if="usable === 'no'"><Trash2 class="size-4.5" /> Remove the room and delete the sticker</template>
          <template v-else><Unlink class="size-4.5" /> Remove the room, keep the sticker</template>
        </button>
      </div>
    </template>
  </EmailCodeModal>
</template>

<style scoped>
.facts { background: var(--color-slate-50); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.facts li { position: relative; padding-left: 1rem; }
.facts li::before { content: ''; position: absolute; left: 0.2rem; top: 0.6em; width: 0.3rem; height: 0.3rem; border-radius: 99px; background: var(--color-slate-400); }
.reason-note { background: var(--color-slate-50); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.choice-keep { color: #115e59; background: rgb(20 184 166 / 0.1); }
.choice-delete { color: #9f1239; background: rgb(244 63 94 / 0.1); }
.btn-delete { color: #fff; background: #e11d48; }
.btn-delete:hover:not(:disabled) { background: #be123c; }
</style>

<!-- Not scoped on purpose: :global(html.dark) inside a scoped block would hit the whole page -->
<style>
html.dark .choice-keep { color: #99f6e4; }
html.dark .choice-delete { color: #fecdd3; }
</style>
