import test from 'node:test'
import assert from 'node:assert/strict'
import { installImageGestures } from '../src/image-gestures.js'

class Surface {
  listeners = new Map()
  addEventListener(type, fn) {
    const list = this.listeners.get(type) ?? []
    list.push(fn)
    this.listeners.set(type, list)
  }
  removeEventListener(type, fn) {
    this.listeners.set(type, this.listeners.get(type).filter(item => item !== fn))
  }
  emit(type, props = {}) {
    const e = {
      button: 0, detail: 1, pointerId: 1, isPrimary: true,
      pointerType: 'mouse', clientX: 50, clientY: 100,
      prevented: false, stopped: false,
      preventDefault() { this.prevented = true },
      stopPropagation() { this.stopped = true },
      ...props,
    }
    for (const fn of this.listeners.get(type) ?? []) fn(e)
    return e
  }
}
const setup = (pointer = true) => {
  const doc = new Surface()
  doc.defaultView = new Surface()
  if (pointer) doc.defaultView.PointerEvent = function() {}
  const img = { style: {}, isConnected: true,
    closest: selector => selector === 'img' ? img : null }
  const linked = { style: {}, isConnected: true,
    closest: selector => selector === 'img' ? linked : {} }
  const selection = { type: 'None', removeAllRanges() { this.type = 'None' } }
  doc.querySelectorAll = () => [img, linked]
  doc.getSelection = () => selection
  let opened = 0, current = true
  const dispose = installImageGestures(doc, () => opened++, () => current)
  const event = (type, props = {}) => doc.emit(type, { target: img, ...props })
  return { doc, img, linked, selection, event, dispose,
    count: () => opened, closeChapter: () => { current = false } }
}

test('hybrid pointer input selects mouse vs touch vs pen per gesture', t => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const h = setup()
  h.event('pointerdown')
  t.mock.timers.tick(600)
  assert.equal(h.count(), 0)
  h.event('pointerup')
  assert.equal(h.event('click').stopped, true)
  assert.equal(h.count(), 1)
  assert.equal(h.event('click').stopped, true)
  assert.equal(h.count(), 1)
  h.event('pointerdown')
  h.event('pointerup')
  h.event('click', { detail: 2 })
  assert.equal(h.count(), 1)
  const touch = { pointerType: 'touch' }
  h.event('pointerdown', touch)
  t.mock.timers.tick(100)
  h.event('pointerup', touch)
  assert.equal(h.event('click', touch).stopped, false)
  assert.equal(h.count(), 1)
  for (const kind of ['touch', 'pen']) {
    h.event('pointerdown', { pointerType: kind })
    t.mock.timers.tick(499)
    assert.equal(h.event('pointermove', { clientX: 51 }).prevented, false)
    t.mock.timers.tick(1)
    const n = h.count()
    h.event('pointerup', { pointerType: kind })
    assert.equal(h.event('click').stopped, true)
    assert.equal(h.count(), n)
  }
  assert.equal(h.count(), 3)
  h.dispose()
})

test('cancel on drag, second pointer, native cancellation, unload, blur and dispose', t => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const h = setup()
  const start = () => h.event('pointerdown', { pointerType: 'touch' })
  const end = () => h.event('pointerup', { pointerType: 'touch' })
  start()
  h.event('pointermove', { clientX: 56 })
  end()
  assert.equal(h.event('click').stopped, true)
  start()
  h.event('pointerdown', { pointerType: 'touch', pointerId: 2, isPrimary: false })
  t.mock.timers.tick(500)
  h.event('pointerup', { pointerId: 2 })
  end()
  start()
  h.event('pointercancel')
  t.mock.timers.tick(500)
  start()
  h.doc.defaultView.emit('blur')
  t.mock.timers.tick(500)
  start()
  h.doc.defaultView.emit('pagehide')
  t.mock.timers.tick(500)
  start()
  h.closeChapter()
  t.mock.timers.tick(500)
  h.dispose()
  h.event('pointerdown')
  h.event('pointerup')
  h.event('click')
  assert.equal(h.count(), 0)
})

test('selection dismiss, linked image and non-primary mouse buttons never preview', t => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const h = setup()
  h.selection.type = 'Range'
  h.event('pointerdown')
  h.selection.type = 'None' // Chromium collapses selection at pointerdown
  h.event('pointerup')
  assert.equal(h.event('click').stopped, true)
  h.event('pointerdown', { target: h.linked })
  h.event('pointerup', { target: h.linked })
  assert.equal(h.event('click', { target: h.linked }).stopped, false)
  h.event('pointerdown', { button: 2 })
  h.event('pointerup', { button: 2 })
  assert.equal(h.event('contextmenu', { button: 2 }).stopped, true)
  assert.equal(h.event('click', { button: 2 }).stopped, true)
  assert.equal(h.count(), 0)
  h.dispose()
})

test('legacy WebView fallback distinguishes touch and compatibility mouse', t => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] })
  const h = setup(false)
  const touch = { identifier: 1, clientX: 50, clientY: 100 }
  const start = () => h.event('touchstart', { touches: [touch], changedTouches: [touch] })
  const end = () => h.event('touchend', { touches: [], changedTouches: [touch] })
  const mouse = () => { h.event('mousedown'); h.event('mouseup'); return h.event('click') }
  start()
  t.mock.timers.tick(500)
  end()
  assert.equal(mouse().stopped, true)
  assert.equal(h.count(), 1)
  start()
  end()
  assert.equal(mouse().stopped, false)
  assert.equal(h.count(), 1)
  start()
  h.event('touchcancel', { changedTouches: [touch] })
  t.mock.timers.tick(500)
  assert.equal(h.count(), 1)
  t.mock.timers.tick(1100)
  assert.equal(mouse().stopped, true)
  assert.equal(h.count(), 2)
  h.dispose()
})
