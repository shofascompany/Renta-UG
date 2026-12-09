// Email designs. Built for email apps (Gmail, Outlook, Apple Mail, Yahoo): tables + inline styles,
// a fluid 100% width that stops at 480px, and a few media queries that tighten spacing on small phones.
// Gradients have a solid colour behind them for the email apps that can't show gradients (Outlook).

const SITE = 'https://rentaug.store'
// Who sent this: a real contact in every email helps spam filters (and people) trust it
export const CONTACT = { phone: '0726 128782', phoneIntl: '+256726128782', email: 'rentaugcompany@gmail.com' }
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c])

// A landlord's one-time setup code for their first sign-in (registered or reset by the main admin)
export function setupCodeEmail({ name, code }) {
  const first = String(name ?? '').trim().split(/\s+/)[0] || 'there'
  const F = "'Segoe UI',Roboto,Helvetica,Arial,sans-serif"
  const html = `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Your Renta UG setup code</title></head>
<body style="margin:0;padding:0;background:#eef4f3">
<div style="display:none;max-height:0;overflow:hidden;opacity:0">Your setup code is ${esc(code)}. It works for 7 days.</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#eef4f3"><tr><td align="center" style="padding:28px 12px">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:480px;width:100%;background:#ffffff;border-radius:24px">
    <tr><td bgcolor="#0f766e" style="padding:28px 32px;background:#0f766e;border-radius:24px 24px 0 0;font-family:${F};color:#ffffff">
      <div style="font-size:16px;font-weight:700">Renta UG</div>
      <div style="margin-top:18px;font-size:24px;font-weight:800">Your landlord account is ready</div>
    </td></tr>
    <tr><td style="padding:26px 32px 8px;font-family:${F};font-size:15px;line-height:1.6;color:#334155">
      Hi ${esc(first)},<br>Sign in at <a href="${SITE}/login" style="color:#0f766e">${SITE.replace('https://', '')}/login</a> with this email and the setup code below, then choose your own password.
    </td></tr>
    <tr><td align="center" style="padding:18px 24px">
      <div style="display:inline-block;padding:14px 22px;border-radius:16px;background:#effaf7;border:1px solid #d3f0ea;font-family:Consolas,'SF Mono',Menlo,monospace;font-size:30px;font-weight:700;letter-spacing:6px;color:#0f766e">${esc(code)}</div>
      <div style="margin-top:10px;font-family:${F};font-size:13px;color:#9a3412">Works for 7 days, once.</div>
    </td></tr>
    <tr><td style="padding:8px 32px 28px;font-family:${F};font-size:12.5px;line-height:1.55;color:#64748b">
      Renta UG will never ask you for this code by phone or SMS. Didn't expect this email? Ignore it.
    </td></tr>
  </table>
  <div style="padding:18px 16px;font-family:${F};font-size:12px;line-height:1.6;color:#94a3b8">Renta UG &middot; Questions? Call or WhatsApp ${CONTACT.phone} &middot; ${CONTACT.email}</div>
</td></tr></table></body></html>`
  const text =
    `Hi ${first},\n\nYour Renta UG landlord account is ready.\n\n` +
    `Setup code: ${code}\n\nSign in at ${SITE}/login with this email and the code, then choose your own password. ` +
    `The code works for 7 days, once.\n\nRenta UG will never ask you for this code by phone or SMS.\n\n` +
    `Questions? Call or WhatsApp ${CONTACT.phone} · ${CONTACT.email}`
  return { subject: `${code} is your Renta UG setup code`, html, text }
}

// One design for the codes the main admin must type to do something that can't be undone (sent to the owner)
function adminCodeEmail({ title, subtitle, request, groups, rule, warning, subject }) {
  const F = "'Segoe UI',Roboto,Helvetica,Arial,sans-serif"
  const html = `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light only"><title>${esc(subject)}</title></head>
<body style="margin:0;padding:0;background:#eef4f3">
<div style="display:none;max-height:0;overflow:hidden;opacity:0">${esc(title)}. Code: ${esc(groups)}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#eef4f3"><tr><td align="center" style="padding:28px 12px">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:520px;width:100%;background:#ffffff;border-radius:24px">
    <tr><td bgcolor="#0a3b38" style="padding:28px 32px;background:#0a3b38;background-image:linear-gradient(135deg,#0b1324 0%,#0a3b38 45%,#0f766e 100%);border-radius:24px 24px 0 0;font-family:${F};color:#ffffff">
      <div style="font-size:16px;font-weight:700">Renta UG</div>
      <div style="margin-top:18px;font-size:23px;line-height:1.3;font-weight:800">${esc(title)}</div>
      ${subtitle ? `<div style="margin-top:6px;font-size:14px;color:#d5f5ef">${esc(subtitle)}</div>` : ''}
    </td></tr>
    <tr><td style="padding:26px 32px 6px;font-family:${F};font-size:15px;line-height:1.6;color:#334155">${request.html}</td></tr>
    <tr><td align="center" style="padding:16px 18px">
      <div style="display:inline-block;padding:14px 18px;border-radius:16px;background:#effaf7;border:1px solid #d3f0ea;font-family:Consolas,'SF Mono',Menlo,monospace;font-size:24px;font-weight:700;letter-spacing:3px;color:#0f766e;white-space:nowrap">${esc(groups)}</div>
      <div style="margin-top:10px;font-family:${F};font-size:13px;color:#9a3412">${esc(rule)}</div>
    </td></tr>
    <tr><td style="padding:8px 32px 28px;font-family:${F};font-size:12.5px;line-height:1.55;color:#64748b">
      ${esc(warning)} Didn't ask for this? Don't share the code, and nothing changes.
    </td></tr>
  </table>
  <div style="padding:18px 16px;font-family:${F};font-size:12px;line-height:1.6;color:#94a3b8">Renta UG &middot; ${SITE.replace('https://', '')}</div>
</td></tr></table></body></html>`
  const text = `${request.text}\n\nCode: ${groups}\n\n${rule}\n${warning}\n\nDidn't ask for this? Don't share the code, and nothing changes.`
  return { subject, html, text }
}

const who = (admin) => (admin ? `${admin} (main admin)` : 'The main admin')

// The 20-digit code that lets the main admin take a room's QR sticker off, so it can get a new one (server/roomCodes.js)
export function roomCodeChangeEmail({ code, place, landlord, admin, minutes }) {
  return adminCodeEmail({
    subject: `Code to replace the QR sticker of ${place}`,
    title: "Replace a room's QR sticker",
    subtitle: `${place}${landlord ? ` · ${landlord}` : ''}`,
    request: {
      html: `${esc(who(admin))} asked to replace the QR sticker of <strong style="color:#0f172a">${esc(place)}</strong>. Enter this code on the QR stickers page to do it:`,
      text: `${who(admin)} asked to replace the QR sticker of ${place}${landlord ? ` (${landlord})` : ''}. Enter this code on the QR stickers page to do it.`,
    },
    groups: String(code).match(/.{1,4}/g).join(' '),
    rule: `Works for ${minutes} minutes, once, for this place only.`,
    warning: 'The sticker on this place stops working for good as soon as the code is entered.',
  })
}

// The 10-digit code that lets the main admin make a new batch of blank QR stickers (server/roomStickers.js)
export function stickerBatchEmail({ code, count, admin, minutes }) {
  return adminCodeEmail({
    subject: `Code to make ${count} new QR stickers`,
    title: `Make ${count} new QR stickers`,
    subtitle: 'Blank stickers, ready to print',
    request: {
      html: `${esc(who(admin))} asked to make <strong style="color:#0f172a">${count} new blank QR stickers</strong>. Enter this code on the QR stickers page to make them:`,
      text: `${who(admin)} asked to make ${count} new blank QR stickers. Enter this code on the QR stickers page to make them.`,
    },
    groups: String(code).match(/.{1,5}/g).join(' '),
    rule: `Works for ${minutes} minutes, once.`,
    warning: 'The stickers download as soon as the code is entered.',
  })
}

const groupsOf = (code, n) => String(code).match(new RegExp(`.{1,${n}}`, 'g')).join(' ')

// The 10-digit code that lets the main admin download one registered sticker (server/roomStickers.js)
export function stickerDownloadEmail({ code, sticker, place, admin, minutes }) {
  return adminCodeEmail({
    subject: `Code to download the QR sticker of ${place}`,
    title: 'Download a QR sticker',
    subtitle: `${place} · sticker ${groupsOf(sticker, 4)}`,
    request: {
      html: `${esc(who(admin))} asked to download the QR sticker of <strong style="color:#0f172a">${esc(place)}</strong> (code ${esc(groupsOf(sticker, 4))}). Enter this code on the sticker's page to download it:`,
      text: `${who(admin)} asked to download the QR sticker of ${place} (code ${groupsOf(sticker, 4)}). Enter this code on the sticker's page to download it.`,
    },
    groups: groupsOf(code, 5),
    rule: `Works for ${minutes} minutes, once, for this sticker only.`,
    warning: 'The sticker downloads as soon as the code is entered. Anyone with a print of it can join this room.',
  })
}

// The 8-digit code that lets the main admin move a sticker to another room (server/roomStickers.js)
export function stickerMoveEmail({ code, sticker, from, to, admin, minutes }) {
  return adminCodeEmail({
    subject: `Code to move a QR sticker to ${to}`,
    title: "Change a QR sticker's room",
    subtitle: `${from} → ${to}`,
    request: {
      html: `${esc(who(admin))} asked to move the QR sticker ${esc(groupsOf(sticker, 4))} from <strong style="color:#0f172a">${esc(from)}</strong> to <strong style="color:#0f172a">${esc(to)}</strong>. Enter this code on the sticker's page to move it:`,
      text: `${who(admin)} asked to move the QR sticker ${groupsOf(sticker, 4)} from ${from} to ${to}. Enter this code on the sticker's page to move it.`,
    },
    groups: groupsOf(code, 4),
    rule: `Works for ${minutes} minutes, once, for this move only.`,
    warning: `As soon as the code is entered the sticker opens ${to}, and ${from} no longer has a sticker.`,
  })
}

// The 6-digit code that lets the main admin take the room off a sticker: the sticker becomes blank again
export function stickerUnassignEmail({ code, sticker, place, admin, minutes }) {
  return adminCodeEmail({
    subject: `Code to remove ${place} from its QR sticker`,
    title: 'Remove the room from a QR sticker',
    subtitle: place,
    request: {
      html: `${esc(who(admin))} asked to take <strong style="color:#0f172a">${esc(place)}</strong> off the QR sticker ${esc(groupsOf(sticker, 4))}. Enter this code on the sticker's page to do it:`,
      text: `${who(admin)} asked to take ${place} off the QR sticker ${groupsOf(sticker, 4)}. Enter this code on the sticker's page to do it.`,
    },
    groups: groupsOf(code, 3),
    rule: `Works for ${minutes} minutes, once, for this sticker only.`,
    warning: `After the code, you say why the room is coming off and whether the sticker can still be used. Yes: it is blank again and can be registered for any room. No: it is deleted and never works again. ${place} keeps its tenants and payments, but has no sticker.`,
  })
}
