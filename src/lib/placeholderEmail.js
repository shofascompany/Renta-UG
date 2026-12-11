// A tenant given app access by their landlord signs in with their phone number. Until they add their own email
// (CompleteAccountView), their login has a stand-in address on this domain. It is never shown and never emailed.
// Shared by the browser and the server (server/admin.js).
export const PHONE_ONLY_EMAIL_DOMAIN = 'phone-signin.example.com'
export const isPlaceholderEmail = (email) => String(email ?? '').trim().toLowerCase().endsWith(`@${PHONE_ONLY_EMAIL_DOMAIN}`)
