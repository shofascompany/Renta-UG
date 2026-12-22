<script setup>
import { computed, reactive, ref, watch } from 'vue'
import { CheckCircle2, Trash2, Pencil, Plus, Smartphone, Landmark } from '@lucide/vue'
import { useRentalStore, BANK_SLOTS } from '@/stores/rental'
import { NETWORKS, NETWORK_IDS, prettyPhone, validUgPhone, sendSteps } from '@/lib/networks'
import BaseModal from './BaseModal.vue'
import { askConfirm } from '@/composables/useConfirm'

// Landlord (Payments → Mobile money & bank): the numbers they receive rent on (one per network) and the name the
// network shows, then up to four bank accounts. Tenants see these when they pay, with steps written for each network.
const open = defineModel({ type: Boolean, default: false })
const rental = useRentalStore()

const accounts = computed(() => rental.payAccountsOf())
const accountFor = (id) => accounts.value.find((a) => a.network === id)

const editing = ref(null) // network id being edited
const form = reactive({ phone: '', accountName: '', dialCode: '' })
const busy = ref(false)
const error = ref('')
const saved = ref('')

watch(open, (v) => {
  if (!v) return
  editing.value = accounts.value.length ? null : 'mtn'
  if (editing.value) start('mtn')
  saved.value = ''
})

function start(id) {
  const a = accountFor(id)
  editing.value = id
  error.value = ''
  Object.assign(form, { phone: a?.phone ?? '', accountName: a?.accountName ?? '', dialCode: a?.dialCode ?? NETWORKS[id].dial })
}
async function save() {
  error.value = ''
  if (!validUgPhone(form.phone)) return (error.value = 'Enter a valid number, e.g. 0772 123456.')
  if (form.accountName.trim().length < 3) return (error.value = 'Enter the name the network shows when money is sent to this number.')
  busy.value = true
  try {
    await rental.savePayAccount({ network: editing.value, ...form })
    saved.value = `${NETWORKS[editing.value].short} number saved.`
    editing.value = null
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}
async function remove(a) {
  await askConfirm({
    title: `Remove your ${NETWORKS[a.network].short} number?`,
    text: 'Tenants will no longer see it when they pay.',
    note: `${prettyPhone(a.phone)} · ${a.accountName}`,
    confirm: 'Remove',
    cancel: 'Keep it',
    working: 'Removing…',
    icon: Trash2,
    action: () => rental.deletePayAccount(a.id),
  })
}
// ── Bank accounts: optional, up to four ('bank', 'bank2', 'bank3', 'bank4', filled in that order; database/69, 83) ──
const banks = computed(() => rental.bankAccountsOf())
const BANK_TITLES = ['Bank account', 'Second bank account', 'Third bank account', 'Fourth bank account']
// The rows shown: each saved account (edited in its own place), then the first free place while fewer than four
const bankRows = computed(() => {
  const rows = banks.value.map((b) => ({ slot: b.network, account: b }))
  const free = BANK_SLOTS.find((s) => !banks.value.some((b) => b.network === s))
  if (free) rows.push({ slot: free, account: null })
  return rows
})
const bankForm = reactive({ bankName: '', accountName: '', number: '' })
function startBank(slot, account) {
  editing.value = slot
  error.value = ''
  Object.assign(bankForm, { bankName: account?.bankName ?? '', accountName: account?.accountName ?? '', number: account?.phone ?? '' })
}
async function saveBank() {
  const slot = editing.value
  error.value = ''
  const number = bankForm.number.replace(/\s+/g, '')
  if (bankForm.bankName.trim().length < 2) return (error.value = 'Enter the name of the bank.')
  if (bankForm.accountName.trim().length < 3) return (error.value = 'Enter the name on the account.')
  if (!/^[0-9A-Za-z-]{5,34}$/.test(number)) return (error.value = 'Enter the account number (5 to 34 digits or letters).')
  busy.value = true
  try {
    await rental.savePayAccount({ network: slot, phone: number, accountName: bankForm.accountName, bankName: bankForm.bankName })
    saved.value = 'Bank account saved.'
    editing.value = null
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}
async function removeBank(account) {
  const others = banks.value.length - 1
  await askConfirm({
    title: 'Remove this bank account?',
    text: !others ? 'Tenants will no longer be able to pay by bank.' : `Tenants will still see your other bank account${others === 1 ? '' : 's'}.`,
    note: `${account.bankName} · ${account.phone}`,
    confirm: 'Remove',
    cancel: 'Keep it',
    working: 'Removing…',
    icon: Trash2,
    action: () => rental.deletePayAccount(account.id),
  })
}

const preview = computed(() =>
  editing.value && form.phone && form.accountName
    ? sendSteps({ network: editing.value, phone: form.phone, accountName: form.accountName, dialCode: form.dialCode }, { amount: 300000, code: 'JOHN427' })
    : [],
)
</script>

<template>
  <BaseModal v-model="open" center width="max-w-md" title="Mobile money & bank">
    <p class="text-sm text-slate-500">Tenants send rent straight to these mobile money numbers or your bank accounts. Renta shows them the steps, and you confirm each payment.</p>
    <p v-if="saved" class="mt-3 flex items-center gap-2 rounded-xl bg-emerald-50 p-3 text-sm text-emerald-800"><CheckCircle2 class="size-4" /> {{ saved }}</p>

    <p class="pa-head mt-4"><Smartphone class="size-3.5" /> Mobile money</p>
    <ul class="mt-2 space-y-2.5">
      <li v-for="id in NETWORK_IDS" :key="id" class="overflow-hidden rounded-2xl ring-1" :class="editing === id ? 'ring-2 ring-brand-500' : 'ring-slate-200'">
        <div class="flex items-center gap-3 p-3">
          <span class="flex size-11 shrink-0 items-center justify-center rounded-xl text-[11px] font-extrabold" :style="{ background: NETWORKS[id].gradient, color: NETWORKS[id].ink }">
            {{ NETWORKS[id].short.toUpperCase() }}
          </span>
          <div class="min-w-0 flex-1">
            <p class="font-semibold text-slate-900">{{ NETWORKS[id].label }}</p>
            <p v-if="accountFor(id)" class="truncate text-xs text-slate-500">{{ prettyPhone(accountFor(id).phone) }} · {{ accountFor(id).accountName }}</p>
            <p v-else class="text-xs text-slate-400">Not added</p>
          </div>
          <template v-if="editing !== id">
            <button v-if="accountFor(id)" type="button" class="icon-btn" aria-label="Remove" @click="remove(accountFor(id))"><Trash2 class="size-4" /></button>
            <button type="button" class="icon-btn text-brand-700" :aria-label="accountFor(id) ? 'Edit' : 'Add'" @click="start(id)">
              <Pencil v-if="accountFor(id)" class="size-4" /><Plus v-else class="size-4.5" />
            </button>
          </template>
        </div>

        <form v-if="editing === id" class="space-y-3 border-t border-slate-100 bg-slate-50/60 p-3" @submit.prevent="save">
          <div>
            <label class="label" :for="`pa-phone-${id}`">Number you receive on</label>
            <div class="relative">
              <Smartphone class="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-slate-400" />
              <input :id="`pa-phone-${id}`" v-model="form.phone" type="tel" class="input pl-9" placeholder="0772 123456" data-cap="off" required />
            </div>
          </div>
          <div>
            <label class="label" :for="`pa-name-${id}`">Name the network shows</label>
            <input :id="`pa-name-${id}`" v-model="form.accountName" class="input" data-cap="words" placeholder="e.g. John Mukasa" required />
            <p class="mt-1 text-xs text-slate-500">Tenants check this name before they send.</p>
          </div>
          <div>
            <label class="label" :for="`pa-dial-${id}`">Dial code</label>
            <input :id="`pa-dial-${id}`" v-model="form.dialCode" class="input font-mono" :placeholder="NETWORKS[id].dial || 'e.g. *xxx#'" data-cap="off" />
            <p class="mt-1 text-xs text-slate-500">Usually {{ NETWORKS[id].dial }}.</p>
          </div>

          <details v-if="preview.length" class="disclosure rounded-xl bg-white p-3 text-xs text-slate-600 ring-1 ring-slate-200">
            <summary class="cursor-pointer font-medium text-slate-800">What tenants will see</summary>
            <ol class="mt-2 list-decimal space-y-1 pl-4">
              <li v-for="(s, i) in preview" :key="i">{{ s }}</li>
            </ol>
          </details>

          <p v-if="error" class="form-error" role="alert">{{ error }}</p>
          <div class="grid grid-cols-2 gap-2">
            <button type="button" class="btn-secondary h-10" @click="editing = null; error = ''">Cancel</button>
            <button type="submit" class="btn-primary h-10" :data-busy="busy" :disabled="busy">{{ busy ? 'Saving…' : 'Save' }}</button>
          </div>
        </form>
      </li>
    </ul>

    <!-- Bank accounts (optional, up to four): tenants pay into one and send you the receipt, you confirm it -->
    <p class="pa-head mt-5"><Landmark class="size-3.5" /> Bank accounts <span class="font-normal tracking-normal normal-case text-slate-400">· up to four</span></p>
    <div v-for="(r, i) in bankRows" :key="r.slot" class="mt-2.5 overflow-hidden rounded-2xl ring-1" :class="editing === r.slot ? 'ring-2 ring-brand-500' : 'ring-slate-200'">
      <div class="flex items-center gap-3 p-3">
        <span class="flex size-11 shrink-0 items-center justify-center rounded-xl bg-sky-100 text-sky-700"><Landmark class="size-5" /></span>
        <div class="min-w-0 flex-1">
          <p class="font-semibold text-slate-900">{{ BANK_TITLES[i] }}</p>
          <p v-if="r.account" class="truncate text-xs text-slate-500">{{ r.account.bankName }} · {{ r.account.phone }} · {{ r.account.accountName }}</p>
          <p v-else class="text-xs text-slate-400">{{ i ? 'Optional' : 'Not added' }}</p>
        </div>
        <template v-if="editing !== r.slot">
          <button v-if="r.account" type="button" class="icon-btn" aria-label="Remove" @click="removeBank(r.account)"><Trash2 class="size-4" /></button>
          <button type="button" class="icon-btn text-brand-700" :aria-label="r.account ? 'Edit' : 'Add'" @click="startBank(r.slot, r.account)">
            <Pencil v-if="r.account" class="size-4" /><Plus v-else class="size-4.5" />
          </button>
        </template>
      </div>
      <form v-if="editing === r.slot" class="space-y-3 border-t border-slate-100 bg-slate-50/60 p-3" @submit.prevent="saveBank">
        <div>
          <label class="label" for="pa-bank-name">Bank</label>
          <input id="pa-bank-name" v-model="bankForm.bankName" class="input" placeholder="e.g. Stanbic Bank" required />
        </div>
        <div>
          <label class="label" for="pa-bank-holder">Account name</label>
          <input id="pa-bank-holder" v-model="bankForm.accountName" class="input uppercase" placeholder="e.g. JOHN MUKASA" required />
        </div>
        <div>
          <label class="label" for="pa-bank-no">Account number</label>
          <input id="pa-bank-no" v-model="bankForm.number" class="input font-mono" inputmode="numeric" placeholder="e.g. 9030012345678" data-cap="off" required />
          <p class="mt-1 text-xs text-slate-500">Tenants pay into this account, then send you the photo of their receipt on WhatsApp.</p>
        </div>
        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <div class="grid grid-cols-2 gap-2">
          <button type="button" class="btn-secondary h-10" @click="editing = null; error = ''">Cancel</button>
          <button type="submit" class="btn-primary h-10" :data-busy="busy" :disabled="busy">{{ busy ? 'Saving…' : 'Save' }}</button>
        </div>
      </form>
    </div>
  </BaseModal>
</template>

<style scoped>
.icon-btn {
  display: flex;
  width: 2.25rem;
  height: 2.25rem;
  align-items: center;
  justify-content: center;
  border-radius: 0.7rem;
  color: var(--color-slate-500);
  transition: background-color 0.15s ease;
}
.icon-btn:hover { background: var(--color-slate-100); }
.pa-head {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  font-size: 0.6875rem;
  font-weight: 700;
  letter-spacing: 0.1em;
  text-transform: uppercase;
  color: var(--color-slate-500);
}
</style>
