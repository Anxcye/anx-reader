const clamp = (n, min, max) => Math.max(min, Math.min(max, n))
const blend = (a, b, amount) => a.map((value, i) => value * (1 - amount) + b[i] * amount)
const brightness = ([r, g, b]) => 0.2126 * r + 0.7152 * g + 0.0722 * b

const colorChannels = color => {
  if (/^#[\da-f]{6}$/i.test(color))
    return [1, 3, 5].map(i => parseInt(color.slice(i, i + 2), 16))
  const match = /^rgba?\((\d+(?:\.\d+)?)[, ]+(\d+(?:\.\d+)?)[, ]+(\d+(?:\.\d+)?)/i.exec(color)
  return match?.slice(1, 4).map(Number)
}

// The front keeps its wallpaper. The reverse is opaque, softly tinted paper:
// translucent paper would let the stationary page's text show through.
export function wallpaperFoldColor(paper, dark, sampled, opacity) {
  if (!(opacity > 0)) return paper
  const base = colorChannels(paper) ?? (dark ? [32, 32, 32] : [255, 255, 255])
  const alpha = clamp(opacity, 0, 1)
  const fallback = brightness(base) < 128 ? [108, 103, 96] : [229, 223, 209]
  const visible = blend(base, sampled ?? fallback, alpha)
  const neutral = brightness(visible) < 142 ? [148, 142, 130] : [239, 231, 213]
  let tint = blend(visible, neutral, 0.22)
  const light = brightness(tint)
  // A black reading theme still has a visible folded edge when an image is
  // enabled. Lift only the very dark tints, retaining the image's hue.
  const minimum = 62 + 20 * alpha
  if (light < minimum)
    tint = blend(tint, neutral, (minimum - light) / (brightness(neutral) - light))
  // A wallpaper faded all the way out should converge on the plain paper.
  const result = blend(base, tint, Math.min(1, alpha * 4))
  return `rgb(${result.map(Math.round).join(', ')})`
}

export function readableWallpaperUrl(value, base) {
  try {
    const url = new URL(value, base)
    const origin = new URL(base).origin
    if (url.protocol === 'data:' && /^data:image\/[\w.+-]+[;,]/i.test(url.href)) return url.href
    if (origin !== 'null' && origin === url.origin
        && ['https:', 'http:', 'blob:'].includes(url.protocol)) return url.href
  } catch {
    // Stop at the theme-only tint if the renderer can't sample the image.
  }
  return null
}

export async function sampleWallpaper(url, doc) {
  const src = readableWallpaperUrl(url, doc.location.href)
  if (!src) return null
  try {
    const img = doc.createElement('img')
    img.decoding = 'async'
    img.src = src
    await img.decode()
    const canvas = doc.createElement('canvas')
    canvas.width = canvas.height = 12
    const context = canvas.getContext('2d')
    if (!context) return null
    context.drawImage(img, 0, 0, 12, 12)
    const { data } = context.getImageData(0, 0, 12, 12)
    const sum = [0, 0, 0]
    let weight = 0
    for (let i = 0; i < data.length; i += 4) {
      const alpha = data[i + 3]
      weight += alpha
      for (let channel = 0; channel < 3; channel++) sum[channel] += data[i + channel] * alpha
    }
    return weight ? sum.map(value => value / weight) : null
  } catch {
    // The background can still render normally even when it can't be read.
    return null
  }
}
