import test from 'node:test'
import assert from 'node:assert/strict'
import { normalizePreviewBlob } from '../src/image-preview-data.js'

test('preserves explicitly image MIME blobs and rejects empty blobs', async () => {
  const blob = new Blob(['example'], { type: 'image/png' })
  assert.equal(await normalizePreviewBlob(blob), blob)
  assert.equal(await normalizePreviewBlob(new Blob([], { type: 'image/png' })), null)
})
test('normalizes generic/empty MIME for known raster signatures', async () => {
  for (const [header, expected] of [
    [[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], 'image/png'],
    [[0xff, 0xd8, 0xff], 'image/jpeg'],
    ['GIF89a', 'image/gif'],
    ['RIFFxxxxWEBP', 'image/webp'],
    ['BM............', 'image/bmp'],
    [[0, 0, 1, 0, 1, 0], 'image/x-icon'],
    ['....ftypavif', 'image/avif'],
    ['....ftypheic', 'image/heic'],
  ]) {
    for (const type of ['', 'application/octet-stream']) {
      const input = new Blob([typeof header === 'string' ? header : new Uint8Array(header)], { type })
      const actual = await normalizePreviewBlob(input)
      assert.equal(actual.type, expected)
      assert.deepEqual(await actual.arrayBuffer(), await input.arrayBuffer())
    }
  }
})
test('rejects arbitrary generic or non-image data rather than guessing', async () => {
  for (const type of ['', 'application/octet-stream', 'text/html', 'application/pdf']) {
    assert.equal(await normalizePreviewBlob(new Blob(['<html>not an image'], { type })), null)
  }
})
