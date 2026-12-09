<script setup>
import { computed, ref } from 'vue'
import { Eye, EyeOff, Check, Circle } from '@lucide/vue'
import { PASSWORD_RULES } from '@/lib/password'

// A password box with a show / hide button. With `rules`, a checklist under it ticks off each password rule as it is typed.
const model = defineModel({ type: String, default: '' })
const props = defineProps({
  id: { type: String, required: true },
  autocomplete: { type: String, default: 'current-password' },
  placeholder: { type: String, default: '' },
  rules: { type: Boolean, default: false },
  autofocus: { type: Boolean, default: false },
  required: { type: Boolean, default: true },
})
const show = ref(false)
const checks = computed(() => PASSWORD_RULES.map((r) => ({ ...r, ok: r.test(model.value ?? '') })))
</script>

<template>
  <div>
    <div class="relative">
      <input
        :id="props.id"
        v-model="model"
        :type="show ? 'text' : 'password'"
        class="input pr-11"
        :placeholder="placeholder"
        :required="required"
        :autofocus="autofocus"
        :autocomplete="autocomplete"
        data-cap="off"
        autocapitalize="off"
        spellcheck="false"
      />
      <button type="button" class="absolute inset-y-0 right-0 flex w-11 items-center justify-center text-slate-400 hover:text-slate-600" :aria-label="show ? 'Hide password' : 'Show password'" :aria-pressed="show" @click="show = !show">
        <EyeOff v-if="show" class="size-4.5" /><Eye v-else class="size-4.5" />
      </button>
    </div>
    <ul v-if="rules" class="mt-2 grid grid-cols-2 gap-x-3 gap-y-1 text-xs">
      <li v-for="c in checks" :key="c.id" class="flex items-center gap-1.5" :class="c.ok ? 'text-emerald-700' : 'text-slate-500'">
        <Check v-if="c.ok" class="size-3.5 shrink-0" /><Circle v-else class="size-3 shrink-0" /> {{ c.label }}
      </li>
    </ul>
  </div>
</template>
