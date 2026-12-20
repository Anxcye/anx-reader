import test from 'node:test'
import assert from 'node:assert/strict'
import { chapterPreviewPage, loadSectionInOrder } from '../src/chapter-curl.js'

test('incoming preview crops the first or last content page, never a gutter', () => {
  assert.equal(chapterPreviewPage(396, 396 * 21, 1), 1)
  assert.equal(chapterPreviewPage(396, 396 * 21, -1), 21)
  assert.equal(chapterPreviewPage(396, 395.5, -1), 1)
  assert.equal(chapterPreviewPage(396, 0, 1), undefined)
  assert.equal(chapterPreviewPage(0, 396, 1), undefined)
  assert.equal(chapterPreviewPage(396, Infinity, 1), undefined)
  assert.equal(chapterPreviewPage(396, 396, 0), undefined)
})

test('same-section loads are serialized, but each obtains its own reference', async () => {
  const pending = new Map()
  const starts = []
  let finish
  const section = {
    load() {
      const ref = starts.length + 1
      starts.push(ref)
      if (ref === 1) return new Promise(resolve => { finish = () => resolve(ref) })
      return ref
    },
  }
  const preview = loadSectionInOrder(pending, section)
  const navigation = loadSectionInOrder(pending, section)
  const other = loadSectionInOrder(pending, { load: () => 'other chapter' })
  assert.equal(await other, 'other chapter')
  assert.deepEqual(starts, [1])
  finish()
  assert.deepEqual(await Promise.all([preview, navigation]), [1, 2])
  assert.equal(pending.size, 0)
})

test('a failed preview does not block the ordinary chapter loader', async () => {
  const pending = new Map()
  let n = 0
  const section = { load: () => {
    if (++n === 1) throw new Error('broken preview')
    return 'live reference'
  } }
  const preview = loadSectionInOrder(pending, section)
  const navigation = loadSectionInOrder(pending, section)
  await assert.rejects(preview, /broken preview/)
  assert.equal(await navigation, 'live reference')
  assert.equal(pending.size, 0)
})
