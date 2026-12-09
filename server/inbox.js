// Delete messages from a landlord's (or the main admin's) own inbox. Shared by Express and Netlify Functions.
//   { id }               one message
//   { ids: [...] }       several (chosen on the Inbox page), at most MAX_IDS per call
//   { all: true, before } every message up to `before` (created_at of the newest one they could see), so a
//                        message that arrived while they were deciding is kept
import { HttpError } from './admin.js'

const UUID = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i
const MAX_IDS = 200

export async function deleteInboxItem(db, user, body) {
  // Only ever their own: the owner is part of every delete below
  const mine = () => db.from('staff_notifications').delete().eq('user_id', user.id)

  if (body?.all === true) {
    // Kept as sent (not re-written through Date), so the database compares it to the microsecond
    const before = String(body.before ?? '')
    if (!before || Number.isNaN(Date.parse(before))) throw new HttpError(400, 'Refresh the page and try again.')
    const { data, error } = await mine().lte('created_at', before).select('id')
    if (error) throw new HttpError(500, error.message)
    return { ok: true, deleted: data?.length ?? 0 }
  }

  if (Array.isArray(body?.ids)) {
    const ids = [...new Set(body.ids.map(String))]
    if (!ids.length || ids.length > MAX_IDS || !ids.every((id) => UUID.test(id))) throw new HttpError(400, 'Notification not found.')
    const { data, error } = await mine().in('id', ids).select('id')
    if (error) throw new HttpError(500, error.message)
    // Some may already be gone (deleted on another device): that is fine
    return { ok: true, deleted: data?.length ?? 0 }
  }

  const id = String(body?.id ?? '')
  if (!UUID.test(id)) throw new HttpError(400, 'Notification not found.')
  const { data, error } = await mine().eq('id', id).select('id')
  if (error) throw new HttpError(500, error.message)
  if (!data?.length) throw new HttpError(404, 'Notification not found.')
  return { ok: true, deleted: 1 }
}
