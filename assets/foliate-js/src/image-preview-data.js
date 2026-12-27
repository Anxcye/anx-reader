// Some books store raster images as application/octet-stream (or no MIME).
// Recover the image type by its actual header, not by an untrusted filename.
// A loaded <img> is still checked by the caller before sending any data.
export const normalizePreviewBlob = async blob => {
  if (!blob.size) return null
  const type = blob.type.split(';')[0].trim().toLowerCase()
  if (type.startsWith('image/')) return blob
  if (type && type !== 'application/octet-stream' &&
      type !== 'binary/octet-stream') return null

  const bytes = new Uint8Array(await blob.slice(0, 24).arrayBuffer())
  const starts = signature => signature.every((byte, i) => bytes[i] === byte)
  const str = (offset, length) => String.fromCharCode(...bytes.slice(offset, offset + length))
  let imageType
  if (starts([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))
    imageType = 'image/png'
  else if (starts([0xff, 0xd8, 0xff]))
    imageType = 'image/jpeg'
  else if (str(0, 6) === 'GIF87a' || str(0, 6) === 'GIF89a')
    imageType = 'image/gif'
  else if (str(0, 4) === 'RIFF' && str(8, 4) === 'WEBP')
    imageType = 'image/webp'
  else if (str(0, 2) === 'BM' && bytes.length >= 14)
    imageType = 'image/bmp'
  else if (starts([0, 0, 1, 0]) && bytes.length >= 6 && (bytes[4] || bytes[5]))
    imageType = 'image/x-icon'
  else if (str(4, 4) === 'ftyp' && ['avif', 'avis'].includes(str(8, 4)))
    imageType = 'image/avif'
  else if (str(4, 4) === 'ftyp' && ['heic', 'heix', 'hevc', 'hevx'].includes(str(8, 4)))
    imageType = 'image/heic'
  return imageType ? new Blob([blob], { type: imageType }) : null
}
