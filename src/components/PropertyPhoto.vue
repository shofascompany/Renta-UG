<script setup>
// The photo of one house or room (database/65). The landlord adds, changes or removes it; it is private
// (a link that works for an hour), seen only by the landlord and the tenant living there.
import { ref, watch } from 'vue'
import { Camera, Trash2, Loader2, ImagePlus } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { askConfirm } from '@/composables/useConfirm'

const props = defineProps({ property: { type: Object, required: true } })
const rental = useRentalStore()
const url = ref(null)
const busy = ref(false)
const error = ref('')
const input = ref(null)

watch(
  () => props.property.photoPath,
  async (p) => (url.value = p ? await rental.fileUrl('property-photos', p) : null),
  { immediate: true },
)

async function pick(e) {
  const file = e.target.files?.[0]
  e.target.value = ''
  if (!file) return
  error.value = ''
  busy.value = true
  try {
    await rental.uploadPropertyPhoto(props.property.id, file)
  } catch (err) {
    error.value = err.message
  } finally {
    busy.value = false
  }
}
const remove = () =>
  askConfirm({ title: 'Remove this photo?', text: 'You can add another one any time.', confirm: 'Remove', action: () => rental.removePropertyPhoto(props.property.id) })
</script>

<template>
  <div>
    <div class="relative overflow-hidden rounded-3xl bg-slate-100">
      <img v-if="url" :src="url" :alt="`Photo of ${property.name}`" class="aspect-[16/7] w-full object-cover" />
      <button v-else type="button" class="flex aspect-[16/7] w-full flex-col items-center justify-center gap-2 text-sm font-semibold text-slate-500 hover:text-brand-700" :disabled="busy" @click="input.click()">
        <Loader2 v-if="busy" class="size-7 animate-spin" /><ImagePlus v-else class="size-7" />
        {{ busy ? 'Uploading…' : 'Add a photo of this house' }}
      </button>
      <div v-if="url" class="absolute right-3 bottom-3 flex gap-2">
        <button type="button" class="inline-flex h-9 items-center gap-1.5 rounded-xl bg-white/95 px-3 text-sm font-semibold text-slate-800 shadow" :disabled="busy" @click="input.click()">
          <Loader2 v-if="busy" class="size-4 animate-spin" /><Camera v-else class="size-4" /> Change
        </button>
        <button type="button" class="grid size-9 place-items-center rounded-xl bg-white/95 text-red-600 shadow" aria-label="Remove photo" @click="remove"><Trash2 class="size-4" /></button>
      </div>
    </div>
    <input ref="input" type="file" accept="image/jpeg,image/png,image/webp" class="hidden" @change="pick" />
    <p v-if="error" class="form-error mt-2" role="alert">{{ error }}</p>
  </div>
</template>
