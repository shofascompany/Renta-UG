// The photo clean-up after "Take a photo" (src/lib/docEnhance.js): HD page size, white paper, dark ink, sharp edges,
// and the part of the picture inside the page frame.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  HD_WIDTH, HD_HEIGHT, PAGE_ASPECT, histogram, levelsOf, levelsTable, sharpen, enhancePixels, frameInPicture, sameInPhoto,
} from '../src/lib/docEnhance.js'

// A grey picture: `fill(i)` gives the brightness of pixel i
function picture(width, height, fill) {
  const data = new Uint8ClampedArray(width * height * 4)
  for (let i = 0; i < width * height; i++) {
    const v = fill(i)
    data.set([v, v, v, 255], i * 4)
  }
  return data
}

test('the photo is an HD portrait page: 1440 × 1920, 3:4', () => {
  assert.equal(HD_WIDTH, 1440)
  assert.equal(HD_HEIGHT, 1920)
  assert.equal(PAGE_ASPECT, 0.75)
})

test('a dim photo of a page: the paper turns white and the ink black', () => {
  // grey paper (150) with a little dark ink (60), as in a dim room
  const data = picture(60, 60, (i) => (i % 10 === 0 ? 60 : 150))
  const lv = levelsOf(histogram(data))
  assert.ok(lv, 'levels found')
  assert.ok(lv.black <= 60 && lv.white >= 140)
  const lut = levelsTable(lv)
  assert.equal(lut[150], 255, 'paper → white')
  assert.equal(lut[60], 0, 'ink → black')
  assert.ok(lut[105] > 0 && lut[105] < 128, 'mid-tones a little darker')
})

test('a photo with no contrast is left as it is', () => {
  const flat = picture(20, 20, () => 120)
  assert.equal(levelsOf(histogram(flat)), null)
  const lut = levelsTable(null)
  for (let v = 0; v < 256; v++) assert.equal(lut[v], v)
  const copy = new Uint8ClampedArray(flat)
  enhancePixels(flat, 20, 20)
  assert.deepEqual(flat, copy, 'nothing to stretch or sharpen on a flat picture')
})

test('sharpening makes an edge stronger and keeps the outer pixels', () => {
  const w = 8
  const h = 5
  const data = picture(w, h, (i) => (i % w < 4 ? 80 : 180)) // dark left half, light right half
  const before = new Uint8ClampedArray(data)
  sharpen(data, w, h)
  const at = (x, y) => data[(y * w + x) * 4]
  assert.ok(at(3, 2) < 80, 'the dark side of the edge gets darker')
  assert.ok(at(4, 2) > 180, 'the light side gets lighter')
  assert.equal(at(1, 2), 80, 'flat areas stay')
  assert.equal(at(0, 0), before[0], 'outermost pixels are kept')
  assert.equal(data[3], 255, 'see-through stays the same')
})

test('the page frame is cut from the live picture exactly as it is shown', () => {
  // 1080 × 1920 portrait camera on a 390 × 844 phone screen (shown cut to fit), frame 300 × 400 in the middle
  const box = { boxW: 390, boxH: 844 }
  const frame = { x: 45, y: 222, w: 300, h: 400 }
  const cut = frameInPicture({ picW: 1080, picH: 1920, ...box, frame })
  assert.ok(Math.abs(cut.sw / cut.sh - 0.75) < 1e-9, 'still 3:4')
  assert.ok(cut.sx >= 0 && cut.sy >= 0 && cut.sx + cut.sw <= 1080 && cut.sy + cut.sh <= 1920)
  // centred frame → centred cut
  assert.ok(Math.abs(cut.sx + cut.sw / 2 - 540) < 1e-6)
  assert.ok(Math.abs(cut.sy + cut.sh / 2 - 960) < 1e-6)
})

test('a landscape webcam on a computer: the portrait frame comes from the middle', () => {
  const cut = frameInPicture({ picW: 1920, picH: 1080, boxW: 1280, boxH: 800, frame: { x: 365, y: 100, w: 450, h: 600 } })
  assert.ok(Math.abs(cut.sw / cut.sh - 0.75) < 1e-9)
  assert.ok(cut.sh <= 1080 && cut.sy >= 0)
})

test('the same part of a sharper still photo of another shape', () => {
  // live picture 9:16, still photo 3:4 (the live picture is the middle of it, full height)
  const cut = { sx: 135, sy: 420, sw: 810, sh: 1080 }
  const part = sameInPhoto(cut, { picW: 1080, picH: 1920, photoW: 3000, photoH: 4000 })
  assert.ok(Math.abs(part.sw / part.sh - 0.75) < 1e-9, 'still 3:4')
  assert.ok(part.sw > cut.sw, 'more pixels: sharper writing')
  assert.ok(part.sx >= 0 && part.sx + part.sw <= 3000 && part.sy >= 0 && part.sy + part.sh <= 4000)
  assert.ok(Math.abs(part.sx + part.sw / 2 - 1500) < 1e-6, 'centred')
})
