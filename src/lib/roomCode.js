// The 8-digit code of a house or room, and its QR code (database/70). The QR code holds a link to the room's welcome
// page, https://rentaug.store/r/<code>, so any phone camera can open it; the app's own scanner reads the same link.
// Printed codes always point to the live site (never to a test or preview address).
import { SITE } from './site.js'

export const ROOM_CODE_LENGTH = 8

export const cleanRoomCode = (v) => String(v ?? '').replace(/\D/g, '').slice(0, ROOM_CODE_LENGTH)
export const isRoomCode = (v) => /^[1-9]\d{7}$/.test(String(v ?? ''))
export const formatRoomCode = (c) => (c ? `${String(c).slice(0, 4)} ${String(c).slice(4)}` : '')
export const roomLink = (code) => `${SITE.url}/r/${code}`
export const siteHost = () => SITE.url.replace(/^https?:\/\//, '')

// What a scanned QR code says → the room code, if it is one of ours (a /r/<code> link or just the 8 digits)
export function codeFromScan(text) {
  const s = String(text ?? '').trim()
  const link = s.match(/\/r\/(\d{8})(?:[/?#]|$)/)
  if (link) return isRoomCode(link[1]) ? link[1] : null
  const digits = s.replace(/[\s-]/g, '')
  return isRoomCode(digits) ? digits : null
}

// The room someone is signing up for: kept on this device until their account is ready (they may leave the page
// to read the email code). Only the code and the names shown on the page, for one day.
const KEY = 'renta.join-room'
const DAY = 86_400_000

export function savePendingRoom(room) {
  try {
    localStorage.setItem(KEY, JSON.stringify({ ...room, at: Date.now() }))
  } catch {
    /* storage blocked: they can type the room code after signing up */
  }
}
export function loadPendingRoom() {
  try {
    const r = JSON.parse(localStorage.getItem(KEY) || 'null')
    return r && isRoomCode(r.code) && Date.now() - r.at < DAY ? r : null
  } catch {
    return null
  }
}
export function clearPendingRoom() {
  try {
    localStorage.removeItem(KEY)
  } catch {
    /* ignore */
  }
}

// "Room 3 · Kira Rentals"
export const roomTitle = (room) => (room?.house && room.house !== room.name ? `${room.name} · ${room.house}` : room?.name ?? '')

// Why a room code didn't work, in words a tenant understands (claim_room's answers)
export function claimProblem(res) {
  return (
    {
      invalid: 'That room code is not right. Check the 8 digits at the bottom of the QR sticker.',
      taken: 'This room already has a registered tenant. The code works again once they move out.',
      reserved: 'Your landlord has already added a tenant to this room. If that is you, ask your landlord for your connection code, or sign up with the email address you gave them.',
      already_renting: 'Your account is already connected to a house or room.',
      other_house: 'Your email or phone number is already used by a tenant in another house or room. A tenant can only be in one at a time.',
      locked: `Too many wrong room codes. Try again in ${res?.minutes ?? 15} minutes.`,
      not_tenant: 'Room codes are for tenants. Sign in with a tenant account.',
    }[res?.status] ?? 'The room code could not be used. Please try again.'
  )
}
