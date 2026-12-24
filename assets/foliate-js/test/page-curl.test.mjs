import test from 'node:test'
import assert from 'node:assert/strict'
import { backWallpaperMatrix, curledPaperOutline, curlGeometry, fitCurlWallpaper, pageCurlFrame, spreadCurlFrame, shouldCommitCurl } from '../src/page-curl.js'

for (const direction of [-1, 1]) {
  for (const bottom of [false, true]) {
    test(`curl tip follows the drag (${direction}, bottom: ${bottom})`, () => {
      const shape = curlGeometry(400, 600, direction, bottom, 160, 70)
      assert.ok(Math.abs(shape.tip.x - (direction > 0 ? 240 : 160)) < 0.01)
      assert.ok(Math.abs(shape.tip.y - (bottom ? 530 : 70)) < 0.01)
      assert.ok(shape.front.length >= 3 && shape.back.length >= 4)
      assert.ok(shape.radius > 0)
      assert.ok(curlGeometry(400, 600, direction, bottom, 801, 0).front.length === 0)
    })
  }
}

test('settling considers distance and flick direction', () => {
  assert.equal(shouldCommitCurl(5, 400, 1), false)
  assert.equal(shouldCommitCurl(40, 400, -1), false)
  assert.equal(shouldCommitCurl(40, 400, 0.8), true)
  assert.equal(shouldCommitCurl(160, 400, 0), true)
  assert.equal(shouldCommitCurl(160, 400, -0.8), false)
})


for (const bottom of [false, true]) {
  test(`reverse turn retraces the same fold, exposure and shadow (bottom: ${bottom})`, () => {
    const width = 400
    const height = 600
    const travel = 2 * width + 2
    for (const [distance, lift] of [[0, 0], [98, 24], [300, 62], [630, 88], [travel, 0]]) {
      assert.deepEqual(
        pageCurlFrame(width, height, true, bottom, travel - distance, lift),
        pageCurlFrame(width, height, false, bottom, distance, lift),
      )
    }
    assert.equal(pageCurlFrame(width, height, true, bottom, 0, 0).front.length, 0)
    assert.deepEqual(
      pageCurlFrame(width, height, true, bottom, travel, 0).front,
      pageCurlFrame(width, height, false, bottom, 0, 0).front,
    )
  })
}


const transformPoint = ([a, b, c, d, e, f], x, y) =>
  [a * x + c * y + e, b * x + d * y + f]

test('the curled wallpaper mirrors only the page texture across a straight crease', () => {
  const matrix = backWallpaperMatrix(400, 600, 0, { x: 300, y: 220 }, 0)
  assert.deepEqual(transformPoint(matrix, 370, 100), [230, 100])
  assert.deepEqual(transformPoint(matrix, 300, 275), [300, 275])
})

test('the wallpaper tracks a diagonal crease with the same reverse projection as the paper', () => {
  const width = 400
  const height = 600
  const angle = 0.37
  const nx = Math.cos(angle)
  const ny = Math.sin(angle)
  const crease = { x: 281, y: 430 }
  const radius = 20
  const s = 100
  const u = 22
  const arc = Math.PI * radius
  const tangent = u * 1200 / (1200 - 2 * radius)
  const matrix = backWallpaperMatrix(width, height, angle, crease, radius)
  const [x, y] = transformPoint(matrix, crease.x + s * nx - u * ny, crease.y + s * ny + u * nx)
  assert.ok(Math.abs(x - (crease.x + (arc - s) * nx - tangent * ny)) < 1e-9)
  assert.ok(Math.abs(y - (crease.y + (arc - s) * ny + tangent * nx)) < 1e-9)
})


const rect = (left, top, right, bottom) => [
  { x: left, y: top }, { x: right, y: top },
  { x: right, y: bottom }, { x: left, y: bottom },
]
const winding = (outline, x, y) => outline.reduce((count, a, i) => {
  const b = outline[(i + 1) % outline.length]
  const side = (b.x - a.x) * (y - a.y) - (x - a.x) * (b.y - a.y)
  if (a.y <= y && b.y > y && side > 0) return count + 1
  if (a.y > y && b.y <= y && side < 0) return count - 1
  return count
}, 0)

test('the textured bend and back form a union instead of a clipped seam', () => {
  const bend = rect(2, 1, 12, 9)
  const back = rect(8, 4, 16, 14).reverse()
  const union = curledPaperOutline(bend, back)
  assert.equal(winding(union, 3, 3), 1)
  assert.equal(winding(union, 14, 11), 1)
  assert.equal(winding(union, 10, 6), 2)
  assert.equal(winding(union, 6, 12), 0)
  assert.equal(winding(union, 20, 12), 0)
  assert.deepEqual(curledPaperOutline([], back), back)
  assert.deepEqual(curledPaperOutline(bend, []), bend)
})


const samplePoint = ([a, b, c, d, e, f], { x, y }) => {
  const det = a * d - b * c
  return [(d * (x - e) - c * (y - f)) / det, (-b * (x - e) + a * (y - f)) / det]
}

test('a fold fully inside the wallpaper keeps the original projection', () => {
  const reflection = [-1, 0, 0, 1, 400, 0]
  assert.equal(fitCurlWallpaper(reflection, rect(80, 90, 160, 410), 400, 600), reflection)
})

test('wallpaper fills the top and side of the mixed curl outline without gaps', () => {
  for (const bottom of [true, false]) {
    for (const reverse of [true, false]) {
      for (const drag of [80, 160, 275, 350]) {
        const { bend, back, angle, crease, radius } = pageCurlFrame(396, 820, reverse, bottom, drag, 23)
        const outline = curledPaperOutline(bend, back)
        const fit = fitCurlWallpaper(backWallpaperMatrix(396, 820, angle, crease, radius),
          outline, 396, 820)
        assert.ok(fit[0] * fit[3] - fit[1] * fit[2] < 0)
        for (const point of outline) {
          const [x, y] = samplePoint(fit, point)
          assert.ok(x >= 0.999 && x <= 395.001 && y >= 0.999 && y <= 819.001,
            `wallpaper gap at sample ${x},${y}`)
        }
      }
    }
  }
})

test('wide projected contours are scaled only enough to keep the wallpaper filled', () => {
  const outline = rect(-160, -90, 160, 660)
  const fit = fitCurlWallpaper([-1, 0, 0, 1, 80, 0], outline, 200, 560)
  for (const point of outline) {
    const [x, y] = samplePoint(fit, point)
    assert.ok(x >= 0.999 && x <= 199.001 && y >= 0.999 && y <= 559.001)
  }
})

for (const bottom of [true, false]) {
  test(`spread leaves share a fixed spine and mirror in both directions (bottom: ${bottom})`, () => {
    for (const [width, height] of [[801, 601], [600, 960], [1320, 480]]) {
      const half = width / 2
      for (const fraction of [0, .05, .2, .45, .5, .76, .94, 1]) {
        for (const lift of [-140, 0, 65, 1200]) {
          const dist = fraction * width
          const right = spreadCurlFrame(width, height, false, bottom, dist, lift)
          const left = spreadCurlFrame(width, height, true, bottom, dist, lift)
          assert.ok(Math.abs(left.tip.x - dist) < .02)
          assert.ok(Math.abs(right.tip.x - width + dist) < .02)
          for (const key of ['front', 'back', 'exposed', 'bend']) {
            for (const [i, point] of right[key].entries()) {
              assert.ok(Math.abs(point.x + left[key][i].x - width) < .01)
              assert.equal(point.y, left[key][i].y)
            }
          }
          assert.ok(right.exposed.every(p => p.x >= half - .001))
          if (fraction <= .5) {
            for (const y of [1, height / 2, height - 1]) {
              assert.ok(winding(right.front, half - 1, y))
              assert.ok(winding(left.front, half + 1, y))
            }
          }
          if (fraction === 1) {
            assert.deepEqual(right.front, [])
            assert.equal(right.opacity, 0)
          }
        }
      }
    }
  })
}
