import test from 'node:test'
import assert from 'node:assert/strict'
import { Loader } from '../src/epub.js'

globalThis.window = { location: {
  search: '?style=' + encodeURIComponent(JSON.stringify({ allowScript: false }))
}}

test('each top-level load holds a separate object URL reference', async () => {
  const item = { href: 'chapter.bin', mediaType: 'application/octet-stream' }
  const loader = new Loader({
    resources: { manifest: [item] },
    loadBlob: async () => new Blob(['synthetic book text'])
  })
  const a = await loader.loadItem(item)
  const b = await loader.loadItem(item)
  const c = await loader.loadItem(item)
  assert.equal(a, b)
  assert.equal(b, c)
  loader.unloadItem(item)
  loader.unloadItem(item)
  assert.equal(await (await fetch(a)).text(), 'synthetic book text')
  loader.unloadItem(item)
  await assert.rejects(fetch(a))
  // Reloading after release gives a new live URL, not a stale cache entry.
  const newUrl = await loader.loadItem(item)
  assert.notEqual(newUrl, a)
  assert.equal(await (await fetch(newUrl)).text(), 'synthetic book text')
  loader.unloadItem(item)
  await assert.rejects(fetch(newUrl))
})
