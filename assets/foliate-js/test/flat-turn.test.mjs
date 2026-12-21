import test from 'node:test'
import assert from 'node:assert/strict'
import { flatPageOffsets, flatTurnEdge, flatTurnPlan } from '../src/flat-turn.js'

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


test('same-section slide crops two contiguous pages from one snapshot', () => {
  assert.deepEqual(flatTurnPlan('slide', 1, false),
    { kind: 'strip', first: 0, left: 0, pages: 2, switchUnderlay: false })
  assert.deepEqual(flatTurnPlan('slide', -1, false),
    { kind: 'strip', first: -1, left: -1, pages: 2, switchUnderlay: false })
})

test('cross-section slide composes two one-page surfaces without moving the live scroller', () => {
  for (const direction of [1, -1]) {
    assert.deepEqual(flatTurnPlan('slide', direction, true),
      { kind: 'pair', first: 0, left: 0, pages: 1, switchUnderlay: false })
  }
})

test('only same-section forward cover switches the fixed underlay, once', () => {
  assert.deepEqual(flatTurnPlan('cover', 1, false),
    { kind: 'out', first: 0, left: 0, pages: 1, switchUnderlay: true })
  assert.deepEqual(flatTurnPlan('cover', 1, true),
    { kind: 'out', first: 0, left: 0, pages: 1, switchUnderlay: false })
  for (const crossing of [true, false]) {
    assert.deepEqual(flatTurnPlan('cover', -1, crossing),
      { kind: 'in', first: -1, left: 0, pages: 1, switchUnderlay: false })
  }
})

for (const mode of ['slide', 'cover']) {
  for (const direction of [1, -1]) {
    test(`${mode} edge tracks the left sheet and fades on either end (${direction})`, () => {
      const edge = distance => flatTurnEdge(direction, width, 12,
        flatPageOffsets(mode, direction, width, distance))
      assert.deepEqual(edge(-1), { x: direction > 0 ? width : 0, opacity: 0 })
      assert.deepEqual(edge(6), { x: direction > 0 ? width - 6 : 6, opacity: .5 })
      assert.deepEqual(edge(120), { x: direction > 0 ? width - 120 : 120, opacity: 1 })
      assert.deepEqual(edge(width - 6), { x: direction > 0 ? 6 : width - 6, opacity: .5 })
      assert.deepEqual(edge(width + 1), { x: direction > 0 ? 0 : width, opacity: 0 })
    })
  }
}
