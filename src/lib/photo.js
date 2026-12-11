// Phone photos for upload (e.g. a signed tenancy agreement): made smaller before they are sent, so a 6–12 MB camera
// picture uploads fast on mobile data and fits the storage limit, while the writing stays sharp enough to read.
//   shrinkPhoto(file) → a JPEG File (longest side at most 2400 px), or the original file when it cannot be read here
//                        (the upload then checks its type and size as usual)
const MAX_SIDE = 2400
const QUALITY = 0.86
const KEEP = ['image/jpeg', 'image/png', 'image/webp']

function loadImage(file) {
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(file)
    const img = new Image()
    img.onload = () => {
      URL.revokeObjectURL(url)
      resolve(img)
    }
    img.onerror = () => {
      URL.revokeObjectURL(url)
      reject(new Error('This photo could not be read.'))
    }
    img.src = url
  })
}

export async function shrinkPhoto(file) {
  if (!file || !/^image\//.test(file.type)) return file
  let img
  try {
    img = await loadImage(file) // browsers turn the picture the right way up (EXIF) when drawing it
  } catch {
    return file
  }
  const w = img.naturalWidth
  const h = img.naturalHeight
  if (!w || !h) return file
  const scale = Math.min(1, MAX_SIDE / Math.max(w, h))
  // Already small, in a type that is kept: send it as it is
  if (scale === 1 && file.size <= 2.5 * 1024 * 1024 && KEEP.includes(file.type)) return file
  const canvas = document.createElement('canvas')
  canvas.width = Math.round(w * scale)
  canvas.height = Math.round(h * scale)
  const ctx = canvas.getContext('2d')
  if (!ctx) return file
  ctx.fillStyle = '#ffffff' // a see-through PNG gets a white page, not a black one
  ctx.fillRect(0, 0, canvas.width, canvas.height)
  ctx.drawImage(img, 0, 0, canvas.width, canvas.height)
  const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', QUALITY))
  if (!blob) return file
  const base = String(file.name || 'photo').replace(/\.[^.]*$/, '') || 'photo'
  return new File([blob], `${base}.jpg`, { type: 'image/jpeg', lastModified: Date.now() })
}
