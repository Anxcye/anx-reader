import test from 'node:test'
import assert from 'node:assert/strict'
import { readableWallpaperUrl, sampleWallpaper, wallpaperFoldColor } from '../src/turn-paper.js'

const channels = color => color.match(/\d+/g).map(Number)

test('a bright wallpaper gives dark-theme curl paper a warm, visible reverse face', () => {
  const [r, g, b] = channels(wallpaperFoldColor('rgb(18, 18, 18)', true, [233, 202, 144], 1))
  assert.ok(r > g && g > b && b > 100)
})

test('a blue wallpaper gives its tint to the paper without rendering another image', () => {
  const [r, g, b] = channels(wallpaperFoldColor('rgb(18, 18, 18)', true, [31, 53, 104], 1))
  assert.ok(b > g && g > r && r > 55)
})

test('the unsampled and transparent wallpaper cases retain a useful fallback', () => {
  const dark = 'rgb(18, 18, 18)'
  assert.equal(wallpaperFoldColor(dark, true, null, 0), dark)
  assert.deepEqual(channels(wallpaperFoldColor(dark, true, null, 0.001)), [18, 18, 18])
  assert.ok(channels(wallpaperFoldColor(dark, true, null, 1)).every(x => x > 90))
  assert.ok(channels(wallpaperFoldColor('#ffffff', false, null, 1)).every(x => x > 200))
})

test('wallpaper sampling reads only supported image URLs from the reader origin', () => {
  const base = 'http://127.0.0.1:1234/index.html'
  assert.equal(readableWallpaperUrl('/bgimg/local/1.png', base), 'http://127.0.0.1:1234/bgimg/local/1.png')
  assert.equal(readableWallpaperUrl('https://other.example/wall.png', base), null)
  assert.equal(readableWallpaperUrl('http://127.0.0.1:1235/wall.png', base), null)
  assert.equal(readableWallpaperUrl('file:///wall.png', base), null)
  assert.equal(readableWallpaperUrl('blob:http://127.0.0.1:1234/id', base), 'blob:http://127.0.0.1:1234/id')
  assert.equal(readableWallpaperUrl('data:image/png;base64,AAAA', base), 'data:image/png;base64,AAAA')
  assert.equal(readableWallpaperUrl('data:text/html,foo', base), null)
})

test('the single tiny canvas samples only the opaque contribution', async () => {
  const image = { decode: () => Promise.resolve() }
  const canvas = {
    getContext: () => ({
      drawImage: (img, x, y, width, height) => {
        assert.equal(img, image)
        assert.deepEqual([x, y, width, height], [0, 0, 12, 12])
      },
      getImageData: () => ({ data: [200, 120, 80, 255, 35, 10, 5, 0] }),
    }),
  }
  const doc = { location: { href: 'http://127.0.0.1:1234/index.html' },
    createElement: type => type === 'img' ? image : canvas }
  assert.deepEqual(await sampleWallpaper('/book.png', doc), [200, 120, 80])
  assert.equal(await sampleWallpaper('https://other.example/wall.png', doc), null)
})
