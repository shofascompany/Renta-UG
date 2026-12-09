import { computed } from 'vue'
import { useRentalStore } from '@/stores/rental'
import { monthOf } from '@/utils/format'

// Main admin: per-landlord figures computed from everything the store has loaded.
export function useLandlordStats() {
  const rental = useRentalStore()

  // Speed: this month's receipts and the unpaid rent are added up per landlord in one pass each
  // (they used to be searched in full once for every landlord on the list).
  const perLandlord = computed(() => {
    const month = monthOf(new Date())
    const collected = new Map()
    for (const r of rental.payment_receipts) {
      if (monthOf(r.receivedAt) === month) collected.set(r.landlordId, (collected.get(r.landlordId) ?? 0) + r.amount)
    }
    const outstanding = new Map()
    for (const m of rental.unpaidMonths) outstanding.set(m.landlordId, (outstanding.get(m.landlordId) ?? 0) + m.amount)
    return { collected, outstanding }
  })

  function statsFor(landlordId) {
    const properties = rental.propertiesByLandlord.get(landlordId) ?? []
    const tenants = (rental.tenantsByLandlord.get(landlordId) ?? []).filter((t) => t.propertyId)
    const occupied = new Set(tenants.map((t) => t.propertyId))
    const sums = perLandlord.value
    return {
      properties: properties.length,
      occupied: properties.filter((p) => occupied.has(p.id)).length,
      tenants: tenants.length,
      connected: tenants.filter((t) => t.usesApp).length,
      collected: sums.collected.get(landlordId) ?? 0, // received this calendar month
      outstanding: sums.outstanding.get(landlordId) ?? 0,
      overdue: tenants.filter((t) => rental.payStateFor(t.id)?.late).length, // tenants
    }
  }

  const rows = computed(() => rental.landlords.map((l) => ({ ...l, ...statsFor(l.id) })))
  const landlordIndex = computed(() => {
    const m = new Map()
    for (const l of rental.landlords) if (!m.has(l.id)) m.set(l.id, l)
    return m
  })
  const landlordName = (id) => landlordIndex.value.get(id)?.name ?? '—'

  return { rows, statsFor, landlordName }
}
