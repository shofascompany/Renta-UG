// Password rules for every NEW password (sign up, first sign-in, reset, change): at least 8 characters, with a letter,
// a number and a special character. The same rules are checked again by the server (server/password.js).
// The permanent landlord account (ngumisiriza@gmail.com) keeps its own fixed password: the rules don't apply to it.
export const PERMANENT_EMAIL = 'ngumisiriza@gmail.com'

export const PASSWORD_RULES = [
  { id: 'len', label: 'At least 8 characters', test: (p) => p.length >= 8 },
  { id: 'letter', label: 'A letter', test: (p) => /[A-Za-z]/.test(p) },
  { id: 'number', label: 'A number', test: (p) => /\d/.test(p) },
  { id: 'special', label: 'A special character, e.g. ! @ # ?', test: (p) => /[^A-Za-z0-9\s]/.test(p) },
]

export const PASSWORD_HINT = 'At least 8 characters, with letters, numbers and a special character (e.g. ! @ # ?).'

export const isPermanentEmail = (email) => String(email ?? '').trim().toLowerCase() === PERMANENT_EMAIL

// '' when the password is fine, otherwise what is missing
export function passwordProblem(password, email = '') {
  if (isPermanentEmail(email)) return ''
  const p = String(password ?? '')
  return PASSWORD_RULES.every((r) => r.test(p)) ? '' : `Your password needs ${PASSWORD_HINT.charAt(0).toLowerCase()}${PASSWORD_HINT.slice(1)}`
}
