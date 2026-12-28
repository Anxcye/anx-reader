import test from 'node:test'
import assert from 'node:assert/strict'

// Import the custom element without creating a layout engine in Node.
globalThis.NodeFilter = { SHOW_ELEMENT: 1, SHOW_TEXT: 4 }
globalThis.HTMLElement = class {}
globalThis.customElements = { define() {} }
const { View } = await import('../src/view.js')

const open = async ({ fixed = false, location, resolved } = {}) => {
  const calls = []
  await View.prototype.init.call({
    isFixedLayout: fixed,
    history: { pushState: value => calls.push(['history', value]) },
    resolveNavigation: () => resolved,
    renderer: {
      firstSection: () => calls.push(['firstSection']),
      goTo: target => calls.push(['goTo', target]),
    },
  }, { lastLocation: location })
  return calls
}

test('a new reflowable book opens the first linear section without turning a page', async () => {
  assert.deepEqual(await open(), [['history', 0], ['firstSection']])
})

test('a fixed-layout book opens the first page exactly once', async () => {
  assert.deepEqual(await open({ fixed: true }), [['history', 0], ['goTo', { index: 0 }]])
})

test('saved positions take precedence over initial navigation', async () => {
  const location = 'epubcfi(/6/40!/4)'
  const resolved = { index: 19, anchor: 0 }
  for (const fixed of [true, false])
    assert.deepEqual(await open({ fixed, location, resolved }), [['goTo', resolved], ['history', location]])
})
