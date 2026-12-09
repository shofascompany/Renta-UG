// Rules for every new password, the same as src/lib/password.js: at least 8 characters, with a letter, a number and
// a special character. The permanent landlord account (ngumisiriza@gmail.com) keeps its own fixed password.
export const PASSWORD_MESSAGE = 'Your password needs at least 8 characters, with letters, numbers and a special character (e.g. ! @ # ?).'

export function strongPassword(password, email = '') {
  if (String(email ?? '').trim().toLowerCase() === 'ngumisiriza@gmail.com') return true
  const p = String(password ?? '')
  return p.length >= 8 && /[A-Za-z]/.test(p) && /\d/.test(p) && /[^A-Za-z0-9\s]/.test(p)
}
