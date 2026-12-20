import test from 'node:test'
import assert from 'node:assert/strict'
import { flatPageOffsets } from '../src/flat-turn.js'

const width = 400

for (const direction of [1, -1]) {
  test(`slide moves both viewport layers together (${direction})`, () => {
    assert.deepEqual(flatPageOffsets('slide', direction, width, -20),
      { current: 0, target: 400 * direction })
    assert.deepEqual(flatPageOffsets('slide', direction, width, 150),
      { current: -150 * direction, target: 250 * direction })
    assert.deepEqual(flatPageOffsets('slide', direction, width, 600),
      { current: -400 * direction, target: 0 })
  })
}

test('cover next uncovers a stationary destination', () => {
  assert.deepEqual(flatPageOffsets('cover', 1, width, -1), { current: 0, target: 0 })
  assert.deepEqual(flatPageOffsets('cover', 1, width, 153), { current: -153, target: 0 })
  assert.deepEqual(flatPageOffsets('cover', 1, width, 900), { current: -400, target: 0 })
})

test('cover previous retraces the same moving sheet and leaves the original beneath', () => {
  for (const drag of [0, 80, 185, 240, 400]) {
    const next = flatPageOffsets('cover', 1, width, width - drag)
    const prev = flatPageOffsets('cover', -1, width, drag)
    assert.equal(prev.target, next.current)
    assert.equal(prev.current, next.target)
  }
  assert.deepEqual(flatPageOffsets('cover', -1, width, 600), { current: 0, target: 0 })
})
