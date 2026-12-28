import test from 'node:test'
import assert from 'node:assert/strict'
import { fetchBook } from '../src/book-source.js'

const origin = 'http://127.0.0.1:5000'
const url = origin + '/book/%2Fbook.EPUB'
const block = 256 * 1024
const bytes = new Uint8Array(block * 11 + 7)
bytes.set([0x50, 0x4b, 3, 4])
for (let i = 4; i < bytes.length; i++) bytes[i] = i % 251
globalThis.window = { location: { origin } }

const serve = (t, data = bytes, override) => {
  const requests = []
  t.mock.method(globalThis, 'fetch', async (_, { headers = {} } = {}) => {
    requests.push(headers)
    const response = override?.(headers)
    if (response) return response
    const tag = { ETag: '"v1"' }
    if (!headers.Range) return new Response(data, { headers: tag })
    const [start, last] = headers.Range.slice(6).split('-').map(Number)
    const end = Math.min(last + 1, data.length)
    return new Response(data.slice(start, end), { status: 206, headers: {
      ...tag, 'Content-Range': `bytes ${start}-${end - 1}/${data.length}`
    } })
  })
  return requests
}

const check = async (file, start, end) => {
  const result = await file.slice(start, end).arrayBuffer()
  assert.deepEqual(new Uint8Array(result), bytes.slice(start, end))
}

test('coalesces concurrent, overlapping ZIP reads and handles a short final block', async t => {
  const requests = serve(t)
  const file = await fetchBook(url)
  assert.equal(file.size, bytes.length)
  assert.equal(requests.length, 1)
  await Promise.all([check(file, block - 4, block + 20), check(file, block + 1, block + 8)])
  assert.equal(requests.length, 2)
  await check(file, bytes.length - 6, bytes.length)
  await check(file, -6, bytes.length + 200)
  await check(file, bytes.length + 1, bytes.length + 50)
  await check(file, 1100, 1000)
  assert.equal(requests.length, 3)
  assert.equal(requests[2]['If-Match'], '"v1"')
})

test('evicts older blocks and reads them again on backward navigation', async t => {
  const requests = serve(t)
  const file = await fetchBook(url)
  for (let i = 1; i <= 10; i++) await check(file, block * i, block * i + 1)
  await check(file, 0, 4)
  assert.equal(requests.length, 12)
  assert.deepEqual(new Uint8Array(await file.arrayBuffer()), bytes)
})

test('small EPUBs need one request and yield a normal File', async t => {
  const requests = serve(t, bytes.slice(0, 128))
  const file = await fetchBook(url)
  assert.ok(file instanceof File)
  await check(file, 0, 128)
  assert.equal(requests.length, 1)
})

test('does not range-fetch imports, foreign hosts or non-EPUB formats', async t => {
  const requests = serve(t, bytes.slice(0, 4))
  for (const path of ['/123.epub', '/book/a.pdf', '/book/a.cbz', '/book/a.mobi', 'https://example.org/book/a.epub']) {
    const file = await fetchBook(path)
    assert.ok(file instanceof File)
    assert.equal(requests.at(-1).Range, undefined)
  }
})

test('uses a full response directly when the server ignores Range', async t => {
  const requests = serve(t, bytes, () => new Response(bytes))
  await check(await fetchBook(url), block - 1, block + 1)
  assert.equal(requests.length, 1)
})

test('non-ZIP content with an epub extension is passed to format detection as a File', async t => {
  const data = bytes.slice()
  data.set(new TextEncoder().encode('%PDF-'))
  serve(t, data)
  const file = await fetchBook(url)
  assert.ok(file instanceof File)
  assert.equal(await file.slice(0, 5).text(), '%PDF-')
})

test('a truncated range triggers only one full retry with a matching version', async t => {
  const requests = serve(t, bytes, headers => {
    if (headers.Range && headers['If-Match']) return new Response('x', {
      status: 206, headers: { ETag: '"v1"', 'Content-Range': `bytes ${block}-${block * 2 - 1}/${bytes.length}` }
    })
  })
  const file = await fetchBook(url)
  await check(file, block, block + 100)
  await check(file, block * 2, block * 2 + 1)
  assert.deepEqual(requests.at(-1), { 'If-Match': '"v1"' })
  assert.equal(requests.length, 3)
})

test('never combines two versions of a book, even during fallback', async t => {
  serve(t, bytes, headers => {
    if (headers['If-Match']) return new Response(bytes, { headers: { ETag: '"v2"' } })
  })
  const file = await fetchBook(url)
  await assert.rejects(file.slice(block, block + 1).arrayBuffer(), /changed/)
})
