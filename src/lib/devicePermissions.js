// The "Allow a few things" checklist in the welcome screens (components/OnboardingTour.vue).
// Each one is 'granted' | 'prompt' (can be asked) | 'denied' | 'unsupported' | 'needs-install' (iPhone: notifications
// only work once Renta is on the Home Screen). Asking must come from a tap: browsers ignore it otherwise.
//   camera         scanning room QR codes. Asking opens the camera for a moment and closes it again.
//   storage        the phone's storage for Renta: receipts and reports saved on the phone, and Renta's own data
//                  (sign-in, saved pages). A website has no "phone storage" question on Android: saving files
//                  needs none. Allow asks the browser to keep Renta's data for good ("persistent storage": Chrome
//                  decides by itself, usually yes once the app is installed or notifications are on; Firefox asks),
//                  and if it doesn't, checks the storage really works here (free space, and a test save read back).
//                  'denied' then means the phone has no room or blocks storage for this site.
//   notifications  phone notifications (lib/push.js): asks, then saves this device for the signed-in account.
import { pushStatus, enablePush } from './push.js'

async function cameraState() {
  if (!navigator.mediaDevices?.getUserMedia) return 'unsupported'
  try {
    const p = await navigator.permissions?.query({ name: 'camera' })
    if (p?.state === 'granted' || p?.state === 'denied') return p.state
  } catch {
    /* Firefox can't tell before asking */
  }
  return 'prompt'
}

async function allowCamera() {
  try {
    const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' }, audio: false })
    stream.getTracks().forEach((t) => t.stop())
    return 'granted'
  } catch (e) {
    return e?.name === 'NotFoundError' || e?.name === 'OverconstrainedError' ? 'unsupported' : 'denied' // no camera at all
  }
}

async function storageState() {
  if (!navigator.storage?.persist) return (await storageWorks()) ? 'prompt' : 'unsupported'
  try {
    return (await navigator.storage.persisted()) ? 'granted' : 'prompt'
  } catch {
    return 'prompt'
  }
}

// Renta can really save on this phone: there is room, and a test entry is saved, read back and removed
async function storageWorks() {
  try {
    const est = await navigator.storage?.estimate?.()
    if (est && typeof est.quota === 'number' && est.quota - (est.usage ?? 0) < 2 * 1024 * 1024) return false // under 2 MB free
    const key = 'renta.storageCheck'
    localStorage.setItem(key, '1')
    const ok = localStorage.getItem(key) === '1'
    localStorage.removeItem(key)
    if (!ok) return false
    if (typeof caches === 'undefined') return true
    const name = 'renta-storage-check'
    const box = await caches.open(name)
    await box.put('/__renta-storage-check', new Response('1'))
    const back = await box.match('/__renta-storage-check')
    await caches.delete(name)
    return Boolean(back) && (await back.text()) === '1'
  } catch {
    return false
  }
}

async function allowStorage() {
  try {
    if (await navigator.storage?.persist?.()) return 'granted'
  } catch {
    /* the browser said no: check the storage itself */
  }
  return (await storageWorks()) ? 'granted' : 'denied'
}

const PUSH = { on: 'granted', off: 'prompt', denied: 'denied', unsupported: 'unsupported', 'needs-install': 'needs-install' }

async function notificationState() {
  try {
    return PUSH[await pushStatus()] ?? 'unsupported'
  } catch {
    return 'unsupported'
  }
}

async function allowNotifications() {
  try {
    await enablePush()
    return 'granted'
  } catch {
    return typeof Notification !== 'undefined' && Notification.permission === 'denied' ? 'denied' : notificationState()
  }
}

const STATE = { camera: cameraState, storage: storageState, notifications: notificationState }
const ASK = { camera: allowCamera, storage: allowStorage, notifications: allowNotifications }

export const permissionState = (id) => (STATE[id]?.() ?? Promise.resolve('unsupported')).catch(() => 'unsupported')
export const askPermission = (id) => (ASK[id]?.() ?? Promise.resolve('unsupported')).catch(() => 'denied')
