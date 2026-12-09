// The ways a tenant can pay rent, and how a payment's method is written everywhere (database/68).
import { Smartphone, Landmark, Banknote } from '@lucide/vue'

export const PAY_METHODS = [
  { id: 'mobile_money', label: 'Mobile money', hint: 'MTN or Airtel, from your phone', icon: Smartphone },
  { id: 'bank', label: 'Bank payment', hint: 'Transfer or deposit into the landlord\'s bank account', icon: Landmark },
  { id: 'cash', label: 'Cash', hint: 'Hand the money to your landlord', icon: Banknote },
]
export const PAY_METHOD_IDS = PAY_METHODS.map((m) => m.id)
// What a tenant can choose in the app: mobile money or bank (cash is recorded by the landlord)
export const TENANT_PAY_METHODS = PAY_METHODS.filter((m) => m.id !== 'cash')
export const TENANT_PAY_METHOD_IDS = TENANT_PAY_METHODS.map((m) => m.id)
export const payMethod = (id) => PAY_METHODS.find((m) => m.id === id) ?? null

const NET = { mtn: 'MTN', airtel: 'Airtel' }
// A payment waiting for / confirmed by the landlord (cash_payments): "Mobile money · MTN", "Bank", "Cash"
export function methodText(c) {
  if (c?.method === 'mobile_money') return `Mobile money${c.network ? ` · ${NET[c.network] ?? c.network}` : ''}`
  if (c?.method === 'bank') return `Bank${c.payerBank ? ` · ${c.payerBank}` : ''}`
  return 'Cash'
}
// The method saved on receipts and rent months
export function receiptMethod(c) {
  if (c?.method === 'mobile_money') return { mtn: 'MTN Mobile Money', airtel: 'Airtel Money' }[c.network] ?? 'Mobile money'
  if (c?.method === 'bank') return 'Bank transfer'
  return 'Cash'
}
