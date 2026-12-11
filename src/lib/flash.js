// A short message for the next page, e.g. "Water added." after saving a form that then opens another page.
//   flashOn('/landlord/utilities/abc', 'Water added.')   then on that page:   takeFlash('/landlord/utilities/abc') → the text, once
// It is kept for 15 seconds and only for that page, so it never shows up somewhere else later.
let note = null

export function flashOn(path, text) {
  note = { path, text, at: Date.now() }
}

export function takeFlash(path) {
  const n = note
  if (!n || n.path !== path || Date.now() - n.at > 15_000) return ''
  note = null
  return n.text
}
