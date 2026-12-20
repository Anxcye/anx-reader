import test from 'node:test'
import assert from 'node:assert/strict'
import { backWallpaperMatrix, curlGeometry, pageCurlFrame, shouldCommitCurl } from '../src/page-curl.js'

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
