// A photo of a document (a tenancy agreement, a receipt) made easy to read, right after it is taken:
//   • HD: portrait 1440 × 1920 (3:4, the shape of a page), whatever the camera sends
//   • the paper turns white and the ink dark (levels from the photo itself, so dim rooms and yellow light read well)
//   • the letters are sharpened (an unsharp mask), so thin writing and stamps stand out
// Colours stay (a blue signature stays blue). Pure functions on RGBA pixels, so they also run in the tests.

export const HD_WIDTH = 1440
export const HD_HEIGHT = 1920
export const PAGE_ASPECT = HD_WIDTH / HD_HEIGHT // 3:4, portrait

const clamp = (v) => (v < 0 ? 0 : v > 255 ? 255 : v)

// Brightness (0–255) of every 3rd pixel: enough to read the photo's light, quick on a phone
export function histogram(data) {
  const h = new Uint32Array(256)
  for (let i = 0; i < data.length; i += 12) h[(data[i] * 77 + data[i + 1] * 150 + data[i + 2] * 29) >> 8]++
  return h
}

// The value below which `share` of the counted pixels lie
function percentile(h, share) {
  let total = 0
  for (let i = 0; i < 256; i++) total += h[i]
  if (!total) return null
  const goal = total * share
  let seen = 0
  for (let i = 0; i < 256; i++) {
    seen += h[i]
    if (seen >= goal) return i
  }
  return 255
}

// Black and white points: the darkest 1.5 % becomes black (ink), everything brighter than the paper (the brightest
// ~5 %) white. A photo with little contrast is left as it is (nothing to stretch, and noise would grow).
export function levelsOf(h) {
  const lo = percentile(h, 0.015)
  const hi = percentile(h, 0.95)
  if (lo === null || hi === null || hi - lo < 40) return null
  return { black: Math.min(lo, 90), white: Math.max(hi, 140) }
}

// 256 values: stretch between the black and white points, mid-tones a little darker (bolder ink)
export function levelsTable(levels, gamma = 1.15) {
  const lut = new Uint8ClampedArray(256)
  for (let v = 0; v < 256; v++) {
    if (!levels) {
      lut[v] = v
      continue
    }
    const t = Math.min(1, Math.max(0, (v - levels.black) / (levels.white - levels.black)))
    lut[v] = Math.round(255 * t ** gamma)
  }
  return lut
}

// Unsharp mask: each colour minus a soft blur of itself (a 3 × 3 [1 2 1] blur, done in two passes), times `amount`.
// The outermost pixels are kept as they are.
export function sharpen(data, width, height, amount = 0.85) {
  if (width < 3 || height < 3) return data
  const src = new Uint8ClampedArray(data) // the unsharpened picture
  const row = width * 4
  const blurH = new Uint16Array(data.length) // left-right blur ×4
  for (let y = 0; y < height; y++) {
    const o = y * row
    for (let x = 1; x < width - 1; x++) {
      const i = o + x * 4
      for (let c = 0; c < 3; c++) blurH[i + c] = src[i + c - 4] + 2 * src[i + c] + src[i + c + 4]
    }
  }
  for (let y = 1; y < height - 1; y++) {
    const o = y * row
    for (let x = 1; x < width - 1; x++) {
      const i = o + x * 4
      for (let c = 0; c < 3; c++) {
        const blur = (blurH[i + c - row] + 2 * blurH[i + c] + blurH[i + c + row]) / 16
        data[i + c] = clamp(Math.round(src[i + c] + amount * (src[i + c] - blur)))
      }
    }
  }
  return data
}

// The whole clean-up on RGBA pixels (changed in place, also returned)
export function enhancePixels(data, width, height) {
  const lut = levelsTable(levelsOf(histogram(data)))
  for (let i = 0; i < data.length; i += 4) {
    data[i] = lut[data[i]]
    data[i + 1] = lut[data[i + 1]]
    data[i + 2] = lut[data[i + 2]]
  }
  return sharpen(data, width, height)
}

// Where the page frame sits inside a picture shown "object-fit: cover" in a box: the part of the picture
// (sx, sy, sw, sh, in the picture's own pixels) that is inside the frame (fx, fy, fw, fh, in the box).
export function frameInPicture({ picW, picH, boxW, boxH, frame }) {
  const scale = Math.max(boxW / picW, boxH / picH)
  const ox = (boxW - picW * scale) / 2
  const oy = (boxH - picH * scale) / 2
  let sx = (frame.x - ox) / scale
  let sy = (frame.y - oy) / scale
  let sw = frame.w / scale
  let sh = frame.h / scale
  // Never outside the picture
  sx = Math.max(0, sx)
  sy = Math.max(0, sy)
  sw = Math.min(sw, picW - sx)
  sh = Math.min(sh, picH - sy)
  return { sx, sy, sw, sh }
}

// The same part of a still photo of another size (a sharper photo the camera took at the same moment). The live
// picture is taken to be the largest centred cut of the photo in its own shape, as phone cameras do.
export function sameInPhoto(cut, { picW, picH, photoW, photoH }) {
  const picAspect = picW / picH
  let cw = photoW
  let ch = photoH
  if (photoW / photoH > picAspect) cw = photoH * picAspect
  else ch = photoW / picAspect
  const k = cw / picW
  return { sx: (photoW - cw) / 2 + cut.sx * k, sy: (photoH - ch) / 2 + cut.sy * k, sw: cut.sw * k, sh: cut.sh * k }
}
