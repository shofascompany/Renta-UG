// Public facts about the app, used on the landing site and the store pages.
export const SITE = {
  name: 'Renta UG',
  url: 'https://rentaug.store',
  // Social accounts (shown in the website footer and on all marketing)
  social: {
    tiktok: { handle: '@rentaug', url: 'https://www.tiktok.com/@rentaug' },
    instagram: { handle: '@renta_ug', url: 'https://www.instagram.com/renta_ug/' },
  },
  // Shown on the Privacy and Delete-account pages when set (add VITE_SUPPORT_EMAIL in Netlify)
  supportEmail: import.meta.env?.VITE_SUPPORT_EMAIL || '',
  updated: '25 November 2026', // date of the current Privacy policy and Terms
}
