// zip.js reads the end directory and individual entries through BlobReader.
// Group its small reads into blocks and share in-flight requests across entries.
const blockSize = 256 * 1024
const maxBlocks = 8

const asFile = async (response, name) => {
  if (response.status !== 200) throw new Error(`Book request failed: ${response.status}`)
  return new File([await response.blob()], name)
}

const readBlock = async (response, start, size, etag) => {
  const end = Math.min(start + blockSize, size)
  if (response.status !== 206 || response.headers.get('ETag') !== etag ||
      response.headers.get('Content-Range') !== `bytes ${start}-${end - 1}/${size}`)
    throw new Error('Invalid book range')
  const buffer = await response.arrayBuffer()
  if (buffer.byteLength !== end - start) throw new Error('Incomplete book range')
  return buffer
}

const rangedBook = (url, name, size, etag, first) => {
  const blocks = new Map([[0, Promise.resolve(first)]])
  let full
  const load = async start => {
    const headers = { 'If-Match': etag }
    try {
      const response = await fetch(url, {
        headers: { ...headers, Range: `bytes=${start}-${start + blockSize - 1}` }
      })
      return await readBlock(response, start, size, etag)
    } catch {
      // Retry once without Range, keeping the same version of the archive.
      if (!full) full = fetch(url, { headers }).then(async response => {
        if (response.headers.get('ETag') !== etag) throw new Error('Book changed')
        const file = await asFile(response, name)
        if (file.size !== size) throw new Error('Book size changed')
        return file
      })
      return (await full).slice(start, start + blockSize).arrayBuffer()
    }
  }
  const block = start => {
    const pending = blocks.get(start) ?? load(start)
    blocks.delete(start)
    blocks.set(start, pending)
    if (blocks.size > maxBlocks) blocks.delete(blocks.keys().next().value)
    return pending
  }
  const read = async (start, end) => {
    if (full) return (await full).slice(start, end).arrayBuffer()
    const bytes = new Uint8Array(end - start)
    for (let offset = start; offset < end;) {
      const base = offset - offset % blockSize
      const data = await block(base)
      const count = Math.min(end - offset, base + data.byteLength - offset)
      bytes.set(new Uint8Array(data, offset - base, count), offset - start)
      offset += count
    }
    return bytes.buffer
  }
  // Match Blob.slice at EOF, including a ZIP probe longer than the file.
  const bound = offset => offset < 0 ? Math.max(size + offset, 0) : Math.min(offset, size)
  return {
    name, size,
    slice(start = 0, end = size) {
      const from = bound(start)
      return { arrayBuffer: () => read(from, Math.max(from, bound(end))) }
    },
    arrayBuffer: () => read(0, size)
  }
}

export const fetchBook = async url => {
  const { pathname: name, origin } = new URL(url, window.location.origin)
  if (origin !== window.location.origin || !/^\/book\/.*\.epub$/i.test(name))
    return asFile(await fetch(url), name)

  try {
    const response = await fetch(url, { headers: { Range: `bytes=0-${blockSize - 1}` } })
    if (response.status === 200) return asFile(response, name)
    const size = Number(response.headers.get('Content-Range')?.split('/')[1])
    const etag = response.headers.get('ETag')
    if (etag && Number.isSafeInteger(size) && size > 0) {
      const first = await readBlock(response, 0, size, etag)
      if (size <= blockSize) return new File([first], name)
      // A mislabeled PDF or MOBI still needs a real File.
      if (new DataView(first).getUint32(0) === 0x504b0304)
        return rangedBook(url, name, size, etag, first)
    }
  } catch {
    // Older WebViews can reject a Range request before it reaches the server.
  }
  return asFile(await fetch(url), name)
}
