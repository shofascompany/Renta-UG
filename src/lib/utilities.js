// Utilities a landlord charges on top of rent (database/79): the names suggested while typing, and an icon and colour
// for each. The sums (how often, the days a payment pays for, what is owed) are in utils/utilityMonths.js (re-exported).
import {
  Droplets,
  Zap,
  Trash2,
  Recycle,
  ShieldCheck,
  Wifi,
  Sparkles,
  Wrench,
  Droplet,
  Flame,
  Fuel,
  Car,
  Lightbulb,
  Tv,
  Shirt,
  Hammer,
  Bug,
  Leaf,
  ReceiptText,
} from '@lucide/vue'

export * from '../utils/utilityMonths.js'

// What landlords in Uganda usually charge. words: typed text that finds it (and gives a typed name its icon)
export const UTILITY_SUGGESTIONS = [
  { name: 'Water', words: ['water', 'nwsc', 'tap', 'maji'], icon: Droplets, tone: 'sky' },
  { name: 'Electricity', words: ['electric', 'power', 'umeme', 'yaka', 'uedcl', 'token'], icon: Zap, tone: 'amber' },
  { name: 'Garbage collection', words: ['garbage', 'rubbish', 'trash', 'bin', 'kasasiro', 'refuse'], icon: Trash2, tone: 'emerald' },
  { name: 'Waste management', words: ['waste', 'recycl'], icon: Recycle, tone: 'emerald' },
  { name: 'Security', words: ['security', 'guard', 'askari', 'watchman', 'gate'], icon: ShieldCheck, tone: 'indigo' },
  { name: 'Internet (Wi-Fi)', words: ['internet', 'wifi', 'wi-fi', 'wireless', 'fibre', 'fiber'], icon: Wifi, tone: 'violet' },
  { name: 'Cleaning', words: ['clean', 'sweep', 'janitor'], icon: Sparkles, tone: 'teal' },
  { name: 'Service charge', words: ['service', 'maintenance', 'upkeep'], icon: Wrench, tone: 'slate' },
  { name: 'Sewage and pit emptying', words: ['sewage', 'sewer', 'pit', 'latrine', 'toilet', 'septic', 'cesspool'], icon: Droplet, tone: 'stone' },
  { name: 'Cooking gas', words: ['gas', 'lpg'], icon: Flame, tone: 'red' },
  { name: 'Generator fuel', words: ['generator', 'fuel', 'diesel', 'petrol'], icon: Fuel, tone: 'orange' },
  { name: 'Parking', words: ['parking', 'garage', 'boda'], icon: Car, tone: 'slate' },
  { name: 'Compound lighting', words: ['lighting', 'bulb', 'lights'], icon: Lightbulb, tone: 'amber' },
  { name: 'TV subscription', words: ['tv', 'dstv', 'gotv', 'startimes', 'azam', 'cable', 'decoder'], icon: Tv, tone: 'rose' },
  { name: 'Laundry', words: ['laundry', 'washing', 'dhobi'], icon: Shirt, tone: 'sky' },
  { name: 'Repairs fund', words: ['repair', 'fix', 'renovat'], icon: Hammer, tone: 'orange' },
  { name: 'Pest control', words: ['pest', 'fumigat', 'insect', 'mosquito', 'cockroach'], icon: Bug, tone: 'lime' },
  { name: 'Compound and garden care', words: ['garden', 'compound', 'grass', 'slash', 'lawn'], icon: Leaf, tone: 'emerald' },
]

const OTHER = { icon: ReceiptText, tone: 'teal' }
const norm = (s) => String(s ?? '').toLowerCase().replace(/\s+/g, ' ').trim()

// The icon and colour of any utility name, even one the landlord typed: "NWSC water" → Water's
export function utilityLook(name) {
  const n = norm(name)
  if (!n) return OTHER
  return (
    UTILITY_SUGGESTIONS.find((s) => norm(s.name) === n) ??
    UTILITY_SUGGESTIONS.find((s) => s.words.some((w) => (w.length <= 3 ? n.split(/[^a-z0-9-]+/).includes(w) : n.includes(w)))) ??
    OTHER
  )
}

// The suggestions that match what is typed, best first; nothing typed = all of them. Names the landlord already
// uses are left out. No match = an empty list: the dropdown hides and the typed name is used as it is.
export function suggestUtilities(query, taken = []) {
  const q = norm(query)
  const used = new Set(taken.map(norm))
  const free = UTILITY_SUGGESTIONS.filter((s) => !used.has(norm(s.name)))
  if (!q) return free
  const score = (s) => {
    const name = norm(s.name)
    if (name === q) return 0
    if (name.startsWith(q)) return 1
    if (name.split(/[\s()/-]+/).some((w) => w.startsWith(q))) return 2
    if (s.words.some((w) => w.startsWith(q))) return 3
    if (name.includes(q)) return 4
    return -1
  }
  return free
    .map((s) => [score(s), s])
    .filter(([n]) => n >= 0)
    .sort((a, b) => a[0] - b[0])
    .map(([, s]) => s)
}

// The gradient tile class of a tone (assets/main.css)
export const toneTile = (tone) => `tile-${tone ?? 'teal'}`
