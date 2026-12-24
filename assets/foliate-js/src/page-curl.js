import { flatPageOffsets, flatTurnEdge } from './flat-turn.js'

const clamp = (value, min, max) => Math.min(max, Math.max(min, value))
const mix = (from, to, t) => from + (to - from) * t

// Clip a sheet against a line in fold coordinates (s is normal to the crease).
const clip = (points, distance, keepAbove) => {
  const inside = p => keepAbove ? p.s >= distance : p.s <= distance
  return points.flatMap((point, index) => {
    const prev = points[(index + points.length - 1) % points.length]
    const result = []
    if (inside(prev) !== inside(point)) {
      const t = (distance - prev.s) / (point.s - prev.s)
      result.push({ s: distance, u: mix(prev.u, point.u, t) })
    }
    if (inside(point)) result.push(point)
    return result
  })
}

export function curlGeometry(width, height, direction, bottom, distance, lift) {
  const corner = { x: direction > 0 ? width : 0, y: bottom ? height : 0 }
  const dx = direction * clamp(distance, 0.01, 2 * width + 2)
  const dy = (bottom ? 1 : -1) * clamp(lift, -height / 4, height)
  const length = Math.hypot(dx, dy)
  const nx = dx / length
  const ny = dy / length
  const progress = Math.min(1, Math.abs(dx) / (2 * width))
  const radius = Math.min(length / 8, width * 0.075, width * (1 - progress) * 0.35)
  const arc = Math.PI * radius
  const creaseDistance = (length + arc) / 2
  const cx = corner.x - nx * creaseDistance
  const cy = corner.y - ny * creaseDistance
  const sheet = [[0, 0], [width, 0], [width, height], [0, height]]
    .map(([x, y]) => ({
      s: (x - cx) * nx + (y - cy) * ny,
      u: (y - cy) * nx - (x - cx) * ny,
    }))

  // Wrap the sheet around a half cylinder, then extend the back tangentially.
  // Perspective scales along the fold, keeping the pulled corner under the finger.
  const perspective = Math.max(width, height) * 2
  const project = ({ s, u }) => {
    const curved = s > 0 && s < arc
    const angle = curved ? s / radius : 0
    const offset = curved ? radius * Math.sin(angle) : s <= 0 ? s : arc - s
    const depth = curved ? radius * (1 - Math.cos(angle)) : s > 0 ? 2 * radius : 0
    const tangent = u * perspective / (perspective - depth)
    return { x: cx + offset * nx - tangent * ny, y: cy + offset * ny + tangent * nx }
  }
  const bend = (points, cuts) => points.flatMap((point, index) => {
    const next = points[(index + 1) % points.length]
    const stops = cuts.filter(s => s > Math.min(point.s, next.s) && s < Math.max(point.s, next.s))
    if (next.s < point.s) stops.reverse()
    return [project(point), ...stops.map(s => project({
      s, u: mix(point.u, next.u, (s - point.s) / (next.s - point.s)),
    }))]
  })
  const crown = arc / 2
  return {
    tip: project({ s: creaseDistance, u: 0 }),
    front: clip(sheet, 0, false).map(project),
    bend: bend(clip(clip(sheet, 0, true), crown, false), [crown / 3, 2 * crown / 3]),
    back: bend(clip(sheet, crown, true), [4 * arc / 6, 5 * arc / 6, arc]),
    exposed: clip(sheet, 0, true).map(({ s, u }) => ({
      x: cx + nx * s - ny * u, y: cy + ny * s + nx * u,
    })),
    angle: Math.atan2(ny, nx),
    crease: { x: cx, y: cy },
    radius,
    progress,
  }
}

const curlTravel = width => 2 * width + 2

// A backward turn uses the same forward fold, but the previous page is
// the sheet and the current page stays underneath while it flattens out.
export function pageCurlFrame(width, height, reverse, bottom, distance, lift) {
  const travel = curlTravel(width)
  const dragged = clamp(distance, 0, travel)
  return curlGeometry(width, height, 1, bottom, reverse ? travel - dragged : dragged, lift)
}

// Work in the coordinates of one leaf. The fixed leaf is part of the
// outgoing snapshot, so neither the text nor the gutter moves when we lift
// the outer corner. Mirror the whole construction for a left-to-right drag.
export function spreadCurlFrame(width, height, reverse, bottom, distance, lift) {
  const half = width / 2
  const travel = clamp(distance, 0, width)
  const t = travel / width
  // Limit twist near either endpoint. In particular, lifting vertically
  // without horizontal travel must not pull the inner edge off the binding.
  const maxLift = Math.min(height * .28, travel * .5, (width - travel) * .45)
  const shape = curlGeometry(half, height, 1, bottom, travel, clamp(lift, 0, maxLift))
  const place = ({ x, y }) => ({ x: half + (reverse ? -x : x), y })
  const crease = place(shape.crease)
  const angle = reverse ? Math.PI - shape.angle : shape.angle

  // Intersect the projected free edge with the opposite page. As the leaf
  // lands, reveal the destination underneath exactly up to that edge.
  const [a, b, c, d, e, f] = backWallpaperMatrix(half, height,
    shape.angle, shape.crease, shape.radius)
  const edge = y => clamp(a * half + c * (y - b * half - f) / d + e,
    Math.min(0, half - travel), 0)
  const fixed = [{ x: -half, y: 0 }, { x: edge(0), y: 0 },
    { x: edge(height), y: height }, { x: -half, y: height }]
  const landing = clamp((t - .5) * 2, 0, 1)
  return {
    front: t === 1 ? [] : curledPaperOutline(fixed, shape.front).map(place),
    exposed: shape.exposed.map(place),
    bend: shape.bend.map(place),
    back: shape.back.map(place),
    tip: place(shape.tip), angle, crease, radius: shape.radius, progress: t,
    opacity: 1 - landing * landing * (3 - 2 * landing),
  }
}

// Connect the two consistently wound contours with an out-and-back bridge.
// Nonzero filling then paints their union, even where the bend and back
// overlap in the projection. One texture and one light pass cover both.
export function curledPaperOutline(bend, back) {
  if (bend.length < 3) return back
  if (back.length < 3) return bend
  const wound = points => points.reduce((area, point, i) => {
    const next = points[(i + 1) % points.length]
    return area + point.x * next.y - next.x * point.y
  }, 0) < 0 ? [...points].reverse() : points
  const a = wound(bend)
  const b = wound(back)
  return [...a, a[0], ...b, b[0], a[0]]
}

// The planar part of the curled back is a reflection across the crease
// (plus arc compensation and the same tangent perspective as curlGeometry).
export function backWallpaperMatrix(width, height, angle, crease, radius) {
  const nx = Math.cos(angle)
  const ny = Math.sin(angle)
  const perspective = Math.max(width, height) * 2
  const tangentScale = perspective / (perspective - 2 * radius)
  const xx = tangentScale * ny * ny - nx * nx
  const yy = tangentScale * nx * nx - ny * ny
  const xy = -(1 + tangentScale) * nx * ny
  const arc = Math.PI * radius
  return [xx, xy, xy, yy,
    crease.x * (1 - xx) - crease.y * xy + nx * arc,
    crease.y * (1 - yy) - crease.x * xy + ny * arc]
}

// At a curved edge the planar approximation can sample just beyond the
// wallpaper's rectangle. Nudge the source inward (and scale only if it
// cannot otherwise fit) so the thin clipped bend never exposes a flat strip.
export function fitCurlWallpaper(matrix, outline, width, height) {
  if (outline.length < 3) return matrix
  const [a, b, c, d, e, f] = matrix
  const det = a * d - b * c
  if (!det) return matrix
  let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity
  for (const { x, y } of outline) {
    const px = (d * (x - e) - c * (y - f)) / det
    const py = (-b * (x - e) + a * (y - f)) / det
    minX = Math.min(minX, px)
    maxX = Math.max(maxX, px)
    minY = Math.min(minY, py)
    maxY = Math.max(maxY, py)
  }
  const pad = 1
  const fitAxis = (start, end, size) => {
    const scale = Math.min(1, (size - 2 * pad) / (end - start || 1))
    const offset = clamp(0, pad - scale * start, size - pad - scale * end)
    return [scale, offset]
  }
  const [sx, dx] = fitAxis(minX, maxX, width)
  const [sy, dy] = fitAxis(minY, maxY, height)
  if (sx === 1 && sy === 1 && !dx && !dy) return matrix
  return [a / sx, b / sx, c / sy, d / sy,
    e - a * dx / sx - c * dy / sy, f - b * dx / sx - d * dy / sy]
}

export function shouldCommitCurl(distance, width, velocity) {
  return velocity > -0.35 && (distance >= width * 0.33
    || (distance >= Math.min(24, width * 0.08) && velocity > 0.45))
}

const layer = () => {
  const element = document.createElement('div')
  Object.assign(element.style, { position: 'absolute', inset: '0' })
  return element
}

const setPolygon = (element, points) => {
  const polygon = points.length < 3 ? 'polygon(0 0, 0 0, 0 0)' : 'polygon('
    + points.map(({ x, y }) => x.toFixed(2) + 'px ' + y.toFixed(2) + 'px').join(',') + ')'
  element.style.clipPath = polygon
  element.style.webkitClipPath = polygon
}

const gradient = (element, angle, position, width, height, stops) => {
  const nx = Math.cos(angle)
  const ny = Math.sin(angle)
  const origin = (position.x - width / 2) * nx + (position.y - height / 2) * ny
    + (width * Math.abs(nx) + height * Math.abs(ny)) / 2
  element.style.backgroundImage = 'linear-gradient(' + (angle + Math.PI / 2) + 'rad, '
    + stops.map(([color, offset]) => color + ' ' + (origin + offset).toFixed(2) + 'px').join(',') + ')'
}

// An EPUB section may be XHTML, whose namespaces and inline CSS are parsed
// differently from text/html. Reparse the prepared sheet as the same type as
// the live document, not in srcdoc's unconditional standards-mode HTML parser.
const xhtmlType = 'application/xhtml+xml'
const snapshotMarkup = (doc, root) => {
  const serializer = new XMLSerializer()
  if (doc.contentType === xhtmlType) return serializer.serializeToString(root)
  const doctype = doc.doctype ? serializer.serializeToString(doc.doctype)
    : doc.compatMode === 'BackCompat' ? '' : '<!doctype html>'
  return doctype + root.outerHTML
}

// A column count alone cannot detect different line wraps on a page. Compare
// a bounded sample while warming the snapshot, never on a drag frame.
function hasEquivalentLayout(live, copy) {
  if (live.contentType !== copy.contentType || live.compatMode !== copy.compatMode
      || Math.abs(live.documentElement.scrollWidth - copy.documentElement.scrollWidth) > 2) return false
  const origin = doc => doc.documentElement.getBoundingClientRect()
  const a = origin(live), b = origin(copy)
  const near = (x, y) => Math.abs(x - y) <= 1
  const equalBox = (x, y) => near(x.left - a.left, y.left - b.left)
    && near(x.top - a.top, y.top - b.top) && near(x.width, y.width) && near(x.height, y.height)
  const check = (selector, limit, sample) => {
    const x = live.body.querySelectorAll(selector), y = copy.body.querySelectorAll(selector)
    if (x.length !== y.length) return false
    const count = Math.min(x.length, limit)
    for (let i = 0; i < count; i++) {
      const index = count < 2 ? 0 : Math.round(i * (x.length - 1) / (count - 1))
      if (!sample(x[index], y[index])) return false
    }
    return true
  }
  return check('p, li, blockquote, pre, h1, h2, h3, h4, h5, h6', 16, (x, y) => {
    const xs = live.defaultView.getComputedStyle(x), ys = copy.defaultView.getComputedStyle(y)
    return xs.fontSize === ys.fontSize && xs.lineHeight === ys.lineHeight
      && equalBox(x.getBoundingClientRect(), y.getBoundingClientRect())
  }) && check('img, svg, video', 12,
    (x, y) => equalBox(x.getBoundingClientRect(), y.getBoundingClientRect()))
}

// Share one paginated document snapshot between layer transitions. Only the
// page crop, viewport translations, and (for curl) paper geometry are animated.
export class PageTurnController {
  #layer
  #front = layer()
  #fold = layer()
  #back = layer()
  #paperSurface = layer()
  #paperTexture = layer()
  #paperImage = layer()
  #paperLighting = layer()
  #shadow = layer()
  #flatEdge = layer()
  #spine = layer()
  #snapshot
  #ready = false
  #loadTimer
  #overlayObserver
  #active
  #frame = 0
  #resolve
  #onFail
  #context
  #retryTimer
  #attempts = 0
  #foldPaper
  #appliedFoldPaper
  #foldWallpaper = ''
  #appliedFoldWallpaper = ''
  constructor(element, onFail = null) {
    this.#layer = element
    this.#onFail = onFail
    this.#front.style.overflow = 'hidden'
    this.#front.append(layer())
    Object.assign(this.#paperTexture.style, { overflow: 'hidden', transformOrigin: '0 0', display: 'none' })
    this.#paperImage.setAttribute('part', 'filter')
    this.#paperTexture.append(this.#paperImage)
    this.#paperSurface.dataset.curlPaper = ''
    this.#paperSurface.style.display = 'none'
    this.#paperSurface.append(this.#paperTexture, this.#paperLighting)
    this.#flatEdge.dataset.flatTurnEdge = ''
    Object.assign(this.#flatEdge.style, { right: 'auto', opacity: '0',
      display: 'none', pointerEvents: 'none' })
    this.#spine.dataset.curlSpine = ''
    Object.assign(this.#spine.style, { display: 'none', left: '50%', right: 'auto',
      transform: 'translateX(-50%)', width: '3.2%', maxWidth: '34px',
      backgroundImage: 'linear-gradient(to right, transparent, rgba(0,0,0,.16) 48%, rgba(0,0,0,.22) 50%, transparent)' })
    this.#layer.append(this.#shadow, this.#front, this.#spine, this.#fold, this.#back,
      this.#paperSurface, this.#flatEdge)
  }
  get ready() {
    return this.#ready
  }
  #preparePaper(width, pages, background, paper) {
    const sheet = this.#front.firstElementChild
    sheet.style.backgroundColor = paper
    sheet.textContent = ''
    if (!(width > 0)) return
    for (let page = 0; page < pages; page++) {
      const plate = layer()
      Object.assign(plate.style, { right: 'auto', left: page * width + 'px',
        width: width + 'px', overflow: 'hidden' })
      const backing = background.cloneNode(false)
      backing.removeAttribute('id')
      Object.assign(backing.style, { position: 'absolute', inset: '0' })
      plate.append(backing)
      sheet.append(plate)
    }
    this.setFoldPaper(paper)
  }
  setFoldPaper(paper) {
    if (paper === this.#foldPaper) return
    this.#foldPaper = paper
    if (!this.#active) this.#applyFoldPaper()
  }
  #applyFoldPaper() {
    if (!this.#foldPaper || this.#appliedFoldPaper === this.#foldPaper) return
    this.#fold.style.backgroundColor = this.#foldPaper
    this.#back.style.backgroundColor = this.#foldPaper
    this.#paperSurface.style.backgroundColor = this.#foldPaper
    this.#appliedFoldPaper = this.#foldPaper
  }
  setFoldWallpaper(background) {
    const style = background?.style.cssText ?? ''
    if (style === this.#foldWallpaper) return
    this.#foldWallpaper = style
    if (!this.#active) this.#applyFoldWallpaper()
  }
  #applyFoldWallpaper() {
    if (this.#foldWallpaper === this.#appliedFoldWallpaper) return
    this.#appliedFoldWallpaper = this.#foldWallpaper
    this.#paperImage.style.cssText = this.#foldWallpaper
    if (this.#foldWallpaper)
      Object.assign(this.#paperImage.style, { position: 'absolute', inset: '0' })
    this.#paperTexture.style.display = this.#foldWallpaper ? '' : 'none'
  }
  prepare({ doc, iframe, overlay, mode, viewportWidth, background, paper }) {
    // A new chapter (or a relayout into a different document) gets a fresh
    // retry budget; retries only accumulate within the same document.
    if (this.#context && this.#context.doc !== doc) this.#attempts = 0
    this.invalidate()
    this.#context = { doc, iframe, overlay }
    const flat = mode !== 'curl'
    const pages = mode === 'slide' ? 2 : 1
    this.#preparePaper(viewportWidth, pages, background, paper)
    this.#front.style.willChange = flat ? 'transform' : ''
    if (!doc?.head || !doc.body || typeof URL.createObjectURL !== 'function'
        || !['text/html', xhtmlType].includes(doc.contentType)
        || !globalThis.CSS?.supports('inset', '0')
        || !globalThis.CSS.supports('clip-path', 'polygon(0 0, 100% 0, 0 100%)')) return

    const { width, height } = iframe.getBoundingClientRect()
    if (!(width > 0 && height > 0)) return
    const html = doc.documentElement.cloneNode(true)
    html.querySelectorAll('script, iframe, frame, object, embed, meta[http-equiv="refresh" i], base')
      .forEach(node => node.remove())
    const base = doc.createElementNS('http://www.w3.org/1999/xhtml', 'base')
    base.setAttribute('href', doc.baseURI)
    html.querySelector('head').prepend(base)
    html.querySelectorAll('img[loading="lazy"]').forEach(img => img.loading = 'eager')

    const frame = document.createElement('iframe')
    frame.setAttribute('sandbox', 'allow-same-origin')
    frame.setAttribute('aria-hidden', 'true')
    frame.setAttribute('part', 'filter')
    frame.setAttribute('scrolling', 'no')
    frame.tabIndex = -1
    Object.assign(frame.style, {
      position: 'absolute', top: '0', left: '0', border: '0',
      width: width + 'px', height: height + 'px',
    })
    const markup = snapshotMarkup(doc, html)
    const url = URL.createObjectURL(new Blob([markup], { type: doc.contentType }))
    const snapshot = { frame, width, height, url, overlay: null }
    this.#snapshot = snapshot
    const syncOverlay = () => {
      snapshot.overlay?.remove()
      snapshot.overlay = overlay?.cloneNode(true)
      if (snapshot.overlay) {
        Object.assign(snapshot.overlay.style, {
          left: '0', top: '0', width: width + 'px', height: height + 'px',
        })
        this.#front.append(snapshot.overlay)
        this.#positionSnapshot(this.#active?.offset ?? 0)
      }
    }
    syncOverlay()
    if (overlay) {
      this.#overlayObserver = new MutationObserver(syncOverlay)
      this.#overlayObserver.observe(overlay, {
        attributes: true, childList: true, subtree: true,
      })
    }

    const timeout = this.#loadTimer = setTimeout(() => {
      if (this.#snapshot === snapshot) this.#fail()
    }, 5000)
    frame.addEventListener('load', async () => {
      if (this.#snapshot !== snapshot) return
      try {
        const copy = frame.contentDocument
        if (!copy?.body || !copy.querySelector('base')) throw new Error('Snapshot did not load')
        // Force the copy's first layout before awaiting font loads.
        if (!copy.documentElement.scrollWidth) throw new Error('Snapshot has no layout')
        await Promise.all([
          copy.fonts?.ready,
          doc.fonts?.ready,
          ...Array.from(copy.images, (img, i) => img.decode?.().catch(error => {
            // Preserve the original fallback for already broken images.
            if (doc.images[i]?.naturalWidth) throw error
          })),
        ])
        if (this.#snapshot !== snapshot) return
        if (!hasEquivalentLayout(doc, copy)) throw new Error('Snapshot layout differs')
        this.#ready = true
        this.#attempts = 0
      } catch {
        if (this.#snapshot === snapshot) this.#fail()
      } finally {
        clearTimeout(timeout)
      }
    }, { once: true })
    frame.src = url
    this.#front.insertBefore(frame, snapshot.overlay ?? null)
  }
  #positionSnapshot(offset) {
    const { frame, overlay } = this.#snapshot
    const transform = 'translate3d(' + offset + 'px, 0, 0)'
    frame.style.transform = transform
    if (overlay) overlay.style.transform = transform
  }
  begin({ mode, width, height, offset, direction, bottom, dark, frontPage, plan, spread = false }) {
    if (this.#active || ![width, height].every(Number.isFinite) || width < 32 || height < 32
        || !globalThis.CSS?.supports('clip-path', 'polygon(0 0, 100% 0, 0 100%)')) return false
    const externalSheet = frontPage && (!plan || plan.kind === 'in')
    const pageWidth = width * (plan?.pages ?? 1)
    if (!externalSheet && (!this.#ready || !this.#snapshot || !Number.isFinite(offset)
        || Math.abs(this.#snapshot.height - height) > 2
        || offset > 1 || pageWidth - offset > this.#snapshot.width + 2)) return false
    if (plan && !globalThis.CSS?.supports('transform', 'translate3d(0,0,0)')) return false

    spread = spread && mode === 'curl'
    this.#spine.style.display = spread ? '' : 'none'
    const texturedBack = !plan && Boolean(this.#appliedFoldWallpaper)
    this.#active = { mode, width, height, offset, direction, reverse: direction < 0, bottom, dark,
      distance: 0, lift: 0, frontPage, texturedBack, spread }
    this.#paperSurface.style.display = texturedBack ? '' : 'none'
    this.#shadow.style.visibility = plan ? 'hidden' : ''
    this.#flatEdge.style.display = plan ? '' : 'none'
    this.#fold.style.visibility = this.#back.style.visibility = plan || texturedBack ? 'hidden' : ''
    if (texturedBack) {
      // A single matte wash on the whole reverse surface softens the colors
      // without processing or obscuring the wallpaper's actual pattern.
      this.#paperLighting.style.backgroundColor = dark
        ? 'rgba(178,172,160,0.47)' : 'rgba(237,230,215,0.49)'
    }

    if (plan) {
      // No animated style reaches the live scroll container. A strip/pair
      // moves the outgoing sheet; an incoming Cover moves only the target.
      const current = plan.kind === 'in' ? null : this.#front
      const target = plan.kind === 'pair' ? frontPage : plan.kind === 'in'
        ? frontPage ?? this.#front : null
      const edgeDepth = clamp(width * 0.032, 8, 14)
      this.#active.flat = { current, target, edgeDepth,
        externalTransform: frontPage?.style.transform }
      Object.assign(this.#flatEdge.style, { width: edgeDepth + 'px', opacity: '0',
        // A small contact shadow, rather than a dark line or a wide blur.
        // The faint edge light keeps it readable even on an all-black page.
        backgroundImage: dark
          ? 'linear-gradient(to right, rgba(188,180,166,.12), transparent 1.5px),'
            + 'linear-gradient(to right, rgba(0,0,0,.55), rgba(0,0,0,.23) 40%, transparent)'
          : 'linear-gradient(to right, rgba(30,24,18,.19), rgba(30,24,18,.075) 40%, transparent)',
      })
      if (plan.kind === 'strip') this.#front.style.left = plan.left * width + 'px'
      this.#front.style.right = 'auto'
      this.#front.style.width = pageWidth + 'px'
      this.#front.style.clipPath = 'none'
      this.#front.style.webkitClipPath = 'none'
    }
    this.#front.style.visibility = externalSheet ? 'hidden' : ''
    if (!externalSheet) this.#positionSnapshot(offset)
    return true
  }
  update(distance, lift) {
    if (!this.#active) return
    Object.assign(this.#active, { distance, lift })
    if (!this.#frame) {
      this.#frame = requestAnimationFrame(() => {
        this.#frame = 0
        this.#paint()
      })
    }
  }
  #paint() {
    const active = this.#active
    const { mode, width, height, direction, reverse, bottom, distance, lift, dark, frontPage, flat } = active
    if (!active.visible) {
      this.#layer.style.visibility = 'visible'
      active.visible = true
    }
    if (flat) {
      const offsets = flatPageOffsets(mode, direction, width, distance)
      const { current, target } = offsets
      if (flat.current && flat.lastCurrent !== current) {
        flat.current.style.transform = `translate3d(${current}px, 0, 0)`
        flat.lastCurrent = current
      }
      if (flat.target && flat.lastTarget !== target) {
        flat.target.style.transform = `translate3d(${target}px, 0, 0)`
        flat.lastTarget = target
      }
      const { x, opacity } = flatTurnEdge(direction, width, flat.edgeDepth, offsets)
      if (flat.lastEdge !== x) {
        this.#flatEdge.style.transform = `translate3d(${x}px, 0, 0)`
        flat.lastEdge = x
      }
      if (flat.lastEdgeOpacity !== opacity) {
        this.#flatEdge.style.opacity = opacity
        flat.lastEdgeOpacity = opacity
      }
      return
    }
    const shape = active.spread
      ? spreadCurlFrame(width, height, reverse, bottom, distance, lift)
      : pageCurlFrame(width, height, reverse, bottom, distance, lift)
    if (active.spread) {
      // Only the receiving half may show new ink through the landing
      // page. Keep the rolled paper opaque over the departing text.
      const mask = shape.opacity === 1 ? '' : 'linear-gradient(to '
        + (reverse ? 'left' : 'right') + ', rgba(0,0,0,' + shape.opacity + ') 48%, black 50%)'
      const surface = active.texturedBack ? this.#paperSurface : this.#back
      surface.style.webkitMaskImage = surface.style.maskImage = mask
      if (shape.progress === 1) surface.style.opacity = '0'
      else surface.style.opacity = ''
      this.#spine.style.opacity = String(Math.sin(Math.PI * shape.progress))
    }
    setPolygon(frontPage ?? this.#front, shape.front)
    setPolygon(this.#shadow, shape.exposed)
    const { angle, crease, radius, progress } = shape
    const shade = Math.min(1, (radius + 10 * progress) / 12) * (shape.opacity ?? 1)
    gradient(this.#shadow, angle, crease, width, height, [
      ['rgba(0,0,0,' + (0.34 * shade) + ')', 0],
      ['transparent', Math.max(1, radius * 2.6)],
    ])
    if (active.texturedBack) {
      // Move wallpaper only, never the book text. Both shapes share a single
      // clipped image and a continuous highlight, with no colored strip at
      // their junction. The static wash and the shading are on the same layer.
      const outline = curledPaperOutline(shape.bend, shape.back)
      setPolygon(this.#paperSurface, outline)
      const matrix = fitCurlWallpaper(backWallpaperMatrix(width, height, angle, crease, radius),
        outline, width, height)
      this.#paperTexture.style.transform = 'matrix(' + matrix.map(x => x.toFixed(4)).join(',') + ')'
      gradient(this.#paperLighting, angle, crease, width, height, [
        ['rgba(0,0,0,0.09)', -radius * 5],
        [dark ? 'rgba(0,0,0,0.24)' : 'rgba(0,0,0,0.17)', -radius * 0.88],
        ['rgba(0,0,0,0.06)', -radius * 0.16],
        [dark ? 'rgba(255,255,255,0.10)' : 'rgba(255,255,255,0.16)', radius * 0.44],
        ['rgba(0,0,0,0.17)', radius * 1.12],
      ])
      return
    }
    setPolygon(this.#fold, shape.bend)
    setPolygon(this.#back, shape.back)
    gradient(this.#fold, angle, crease, width, height, [
      ['transparent', 0],
      ['rgba(0,0,0,0.32)', radius],
    ])
    gradient(this.#back, angle, crease, width, height, [
      [dark ? 'rgba(255,255,255,0.12)' : 'rgba(110,76,34,0.12)', -radius * 4],
      ['rgba(0,0,0,0.22)', -radius * 0.4],
      [dark ? 'rgba(255,255,255,0.18)' : 'rgba(255,255,255,0.65)', radius * 0.55],
      ['rgba(0,0,0,0.24)', radius],
    ])
  }
  paintNow(distance, lift) {
    if (!this.#active) return
    cancelAnimationFrame(this.#frame)
    this.#frame = 0
    Object.assign(this.#active, { distance, lift })
    this.#paint()
  }
  settle(commit) {
    if (!this.#active) return Promise.resolve(false)
    const { distance, lift, width, reverse, flat, spread } = this.#active
    const target = commit ? (flat || spread ? width : curlTravel(width)) : 0
    const automaticCurl = !flat && commit && distance === 0
    const duration = commit ? (flat ? 260 : 330) : 220
    cancelAnimationFrame(this.#frame)
    return new Promise(resolve => {
      this.#resolve = resolve
      let start
      let done = false
      const finish = value => {
        if (done) return
        done = true
        clearTimeout(watchdog)
        this.#frame = 0
        this.#resolve = null
        resolve(value)
      }
      // requestAnimationFrame is throttled or fully paused in hidden WebViews;
      // a stalled settle must still complete, or the whole turn wedges shut.
      const watchdog = setTimeout(() => {
        if (!this.#active) return finish(false)
        Object.assign(this.#active, { distance: target, lift: 0 })
        this.#paint()
        finish(true)
      }, duration + 600)
      const step = now => {
        if (done) return
        start ??= now
        const t = Math.min(1, (now - start) / duration)
        // An automatic backward turn follows the forward easing in reverse,
        // even in time, rather than only reusing the same static shapes.
        const eased = spread && automaticCurl ? t * t * (3 - 2 * t)
          : reverse && automaticCurl ? t ** 2 : 1 - (1 - t) ** 2
        const nextDistance = mix(distance, target, eased)
        const nextLift = mix(lift, 0, eased)
          + (automaticCurl ? Math.sin(Math.PI * t) * Math.min(width * 0.26, 130) : 0)
        Object.assign(this.#active, { distance: nextDistance, lift: nextLift })
        this.#paint()
        if (t < 1) this.#frame = requestAnimationFrame(step)
        else finish(true)
      }
      this.#frame = requestAnimationFrame(step)
    })
  }
  end() {
    cancelAnimationFrame(this.#frame)
    this.#frame = 0
    this.#layer.style.visibility = 'hidden'
    const active = this.#active
    if (active?.spread) {
      this.#spine.style.display = 'none'
      const surface = active.texturedBack ? this.#paperSurface : this.#back
      surface.style.webkitMaskImage = surface.style.maskImage = surface.style.opacity = ''
    }
    if (active?.flat) {
      this.#front.style.transform = ''
      this.#front.style.left = '0'
      this.#front.style.right = '0'
      this.#front.style.width = ''
      this.#flatEdge.style.display = 'none'
      this.#flatEdge.style.opacity = '0'
      if (active.frontPage) active.frontPage.style.transform = active.flat.externalTransform
    }
    if (active?.frontPage) {
      active.frontPage.style.clipPath = ''
      active.frontPage.style.webkitClipPath = ''
    }
    this.#active = null
    this.#applyFoldPaper()
    this.#applyFoldWallpaper()
    this.#resolve?.(false)
    this.#resolve = null
  }
  // Snapshot failed to load or validate: drop it and ask the paginator for a
  // fresh prepare attempt, so a slow device (fonts/images over 5s) can recover
  // instead of silently losing curl for the whole chapter.
  #fail() {
    clearTimeout(this.#loadTimer)
    const canRetry = this.#attempts < 3 && this.#onFail
    this.invalidate()
    if (!canRetry) return
    this.#attempts++
    clearTimeout(this.#retryTimer)
    this.#retryTimer = setTimeout(() => this.#onFail?.(), 1200)
  }
  invalidate() {
    this.end()
    clearTimeout(this.#loadTimer)
    clearTimeout(this.#retryTimer)
    this.#overlayObserver?.disconnect()
    this.#overlayObserver = null
    this.#snapshot?.frame.remove()
    this.#snapshot?.overlay?.remove()
    if (this.#snapshot?.url) URL.revokeObjectURL(this.#snapshot.url)
    this.#front.firstElementChild.textContent = ''
    this.#snapshot = null
    this.#ready = false
  }
}
