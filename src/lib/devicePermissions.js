// The "Allow a few things" checklist in the welcome screens (components/OnboardingTour.vue).
// Each one is 'granted' | 'prompt' (can be asked) | 'denied' | 'unsupported' | 'needs-install' (iPhone: notifications
// only work once Renta is on the Home Screen). Asking must come from a tap: browsers ignore it otherwise.
//   camera         scanning room QR codes. Asking opens the camera for a moment and closes it again.
//   storage        "persistent storage": the browser won't clear Renta's data (sign-in, saved pages) when space runs
//                  low. Chrome decides by itself, without a question: usually yes once the app is installed or
//                  notifications are on. Firefox asks.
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
  if (!navigator.storage?.persist) return 'unsupported'
  try {
    return (await navigator.storage.persisted()) ? 'granted' : 'prompt'
  } catch {
    return 'prompt'
  }
}

async function allowStorage() {
  try {
    return (await navigator.storage.persist()) ? 'granted' : 'denied'
  } catch {
    return 'denied'
  }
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
