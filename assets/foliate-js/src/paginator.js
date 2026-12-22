const wait = ms => new Promise(resolve => setTimeout(resolve, ms))

const lerp = (min, max, x) => x * (max - min) + min
const easeOutSine = x => Math.sin((x * Math.PI) / 2)
const easeOutCubic = x => 1 - Math.pow(1 - x, 3)

const animateCancellable = (a, b, duration, ease, render) => {
  if (!duration || duration <= 0 || Math.abs(b - a) < 0.5) {
    render(b)
    return {
      promise: Promise.resolve(),
      cancel: () => {},
    }
  }
  let rafId = null
  let settled = false
  let resolveFn
  const promise = new Promise(resolve => {
    resolveFn = resolve
    let start
    const step = now => {
      if (settled) return
      start ??= now
      const fraction = Math.min(1, (now - start) / duration)
      render(lerp(a, b, ease(fraction)))
      if (fraction < 1) {
        rafId = requestAnimationFrame(step)
      } else {
        settled = true
        rafId = null
        resolve()
      }
    }
    rafId = requestAnimationFrame(step)
  })
  const cancel = (snapToEnd = true) => {
    if (settled) return
    settled = true
    if (rafId != null) {
      cancelAnimationFrame(rafId)
      rafId = null
    }
    if (snapToEnd) render(b)
    resolveFn?.()
  }
  return { promise, cancel }
}

const animate = (a, b, duration, ease, render) =>
  animateCancellable(a, b, duration, ease, render).promise

// collapsed range doesn't return client rects sometimes (or always?)
// try make get a non-collapsed range or element
const uncollapse = range => {
  if (!range?.collapsed) return range
  const { endOffset, endContainer } = range
  if (endContainer.nodeType === 1) return endContainer
  if (endOffset + 1 < endContainer.length) range.setEnd(endContainer, endOffset + 1)
  else if (endOffset > 1) range.setStart(endContainer, endOffset - 1)
  else return endContainer.parentNode
  return range
}

const makeRange = (doc, node, start, end = start) => {
  const range = doc.createRange()
  range.setStart(node, start)
  range.setEnd(node, end)
  return range
}

// use binary search to find an offset value in a text node
const bisectNode = (doc, node, cb, start = 0, end = node.nodeValue.length) => {
  if (end - start === 1) {
    const result = cb(makeRange(doc, node, start), makeRange(doc, node, end))
    return result < 0 ? start : end
  }
  const mid = Math.floor(start + (end - start) / 2)
  const result = cb(makeRange(doc, node, start, mid), makeRange(doc, node, mid, end))
  return result < 0 ? bisectNode(doc, node, cb, start, mid)
    : result > 0 ? bisectNode(doc, node, cb, mid, end) : mid
}

const { SHOW_ELEMENT, SHOW_TEXT, SHOW_CDATA_SECTION,
  FILTER_ACCEPT, FILTER_REJECT, FILTER_SKIP } = NodeFilter

const filter = SHOW_ELEMENT | SHOW_TEXT | SHOW_CDATA_SECTION

const getVisibleRange = (doc, start, end, mapRect) => {
  // first get all visible nodes
  const acceptNode = node => {
    const name = node.localName?.toLowerCase()
    // ignore all scripts, styles, and their children
    if (name === 'script' || name === 'style') return FILTER_REJECT
    if (node.nodeType === 1) {
      const { left, right } = mapRect(node.getBoundingClientRect())
      // no need to check child nodes if it's completely out of view
      if (right < start || left > end) return FILTER_REJECT
      // elements must be completely in view to be considered visible
      // because you can't specify offsets for elements
      if (left >= start && right <= end) return FILTER_ACCEPT
      // TODO: it should probably allow elements that do not contain text
      // because they can exceed the whole viewport in both directions
      // especially in scrolled mode
    } else {
      // ignore empty text nodes
      if (!node.nodeValue?.trim()) return FILTER_REJECT
      // create range to get rect
      const range = doc.createRange()
      range.selectNodeContents(node)
      const { left, right } = mapRect(range.getBoundingClientRect())
      // it's visible if any part of it is in view
      if (right >= start && left <= end) return FILTER_ACCEPT
    }
    return FILTER_SKIP
  }
  if (!doc) return
  const walker = doc.createTreeWalker(doc.body, filter, { acceptNode })
  const nodes = []
  for (let node = walker.nextNode(); node; node = walker.nextNode())
    nodes.push(node)

  // we're only interested in the first and last visible nodes
  const from = nodes[0] ?? doc.body
  const to = nodes[nodes.length - 1] ?? from

  // find the offset at which visibility changes
  const startOffset = from.nodeType === 1 ? 0
    : bisectNode(doc, from, (a, b) => {
      const p = mapRect(a.getBoundingClientRect())
      const q = mapRect(b.getBoundingClientRect())
      if (p.right < start && q.left > start) return 0
      return q.left > start ? -1 : 1
    })
  const endOffset = to.nodeType === 1 ? 0
    : bisectNode(doc, to, (a, b) => {
      const p = mapRect(a.getBoundingClientRect())
      const q = mapRect(b.getBoundingClientRect())
      if (p.right < end && q.left > end) return 0
      return q.left > end ? -1 : 1
    })

  const range = doc.createRange()
  range.setStart(from, startOffset)
  range.setEnd(to, endOffset)
  return range
}

const getDirection = doc => {
  const { defaultView } = doc
  const { writingMode, direction } = defaultView.getComputedStyle(doc.body)
  const vertical = writingMode === 'vertical-rl'
    || writingMode === 'vertical-lr'
  const rtl = doc.body.dir === 'rtl'
    || direction === 'rtl'
    || doc.documentElement.dir === 'rtl'
  return { vertical, rtl, writingMode }
}

// const getBackground = doc => {
//   const bodyStyle = doc.defaultView.getComputedStyle(doc.body)
//   return bodyStyle.backgroundColor === 'rgba(0, 0, 0, 0)'
//     && bodyStyle.backgroundImage === 'none'
//     ? doc.defaultView.getComputedStyle(doc.documentElement).background
//     : bodyStyle.background
// }
const getBackground = (bgimgUrl) => {
  let bg
  if (bgimgUrl === 'none') {
    bg = `none`
  } else {
    bg = `url(${bgimgUrl})`
  }
  return bg
}

const applyBackground = (el, bgimgUrl, blur, opacity, fit) => {
  el.style.background = getBackground(bgimgUrl)
  el.style.backgroundPosition = 'center center'
  el.style.backgroundRepeat = 'no-repeat'
  el.style.backgroundAttachment = 'scroll'
  el.style.backgroundSize = fit === 'stretch' ? '100% 100%' : 'cover'
  el.style.filter = (blur && blur > 0) ? `blur(${blur}px)` : ''
  el.style.opacity = (opacity != null) ? opacity : 1
  // Expand the background element beyond its grid cell when blur is active so
  // the blurred edges are not clipped by the parent overflow:hidden boundary.
  if (blur && blur > 0) {
    const expand = `${blur * 2}px`
    el.style.margin = `-${expand}`
    el.style.width = `calc(100% + ${expand} * 2)`
    el.style.height = `calc(100% + ${expand} * 2)`
    // Keep the visual fill identical to the unblurred state; only the
    // element bounds expand so blurred edges can bleed outside the viewport.
  } else {
    el.style.margin = ''
    el.style.width = ''
    el.style.height = ''
  }
}

const makeMarginals = (length, part) => Array.from({ length }, () => {
  const div = document.createElement('div')
  const child = document.createElement('div')
  div.append(child)
  child.setAttribute('part', part)
  return div
})

const setStylesImportant = (el, styles) => {
  const { style } = el
  for (const [k, v] of Object.entries(styles)) style.setProperty(k, v, 'important')
}

class View {
  #observer = new ResizeObserver(() => this.expand())
  #element = document.createElement('div')
  #iframe = document.createElement('iframe')
  #contentRange = document.createRange()
  #overlayer
  #vertical = false
  #rtl = false
  #writingMode = 'horizontal-ltr'
  #column = true
  #size
  #layout = {}
  constructor({ container, onExpand }) {
    this.container = container
    this.onExpand = onExpand
    this.#iframe.setAttribute('part', 'filter')
    this.#element.append(this.#iframe)
    Object.assign(this.#element.style, {
      boxSizing: 'content-box',
      position: 'relative',
      overflow: 'hidden',
      flex: '0 0 auto',
      width: '100%', height: '100%',
      display: 'flex',
      justifyContent: 'center',
      alignItems: 'center',
      contain: 'layout paint size',
      contentVisibility: 'auto',
      willChange: 'transform',
    })
    Object.assign(this.#iframe.style, {
      overflow: 'hidden',
      border: '0',
      display: 'none',
      width: '100%', height: '100%',
    })
    // `allow-scripts` is needed for events because of WebKit bug
    // https://bugs.webkit.org/show_bug.cgi?id=218086
    this.#iframe.setAttribute('sandbox', 'allow-same-origin allow-scripts')
    this.#iframe.setAttribute('scrolling', 'no')
  }
  get element() {
    return this.#element
  }
  get document() {
    return this.#iframe.contentDocument
  }
  async load(src, afterLoad, beforeRender) {
    if (typeof src !== 'string') throw new Error(`${src} is not string`)
    return new Promise(resolve => {
      this.#iframe.addEventListener('load', () => {
        const doc = this.document
        afterLoad?.(doc)

        // it needs to be visible for Firefox to get computed style
        this.#iframe.style.display = 'block'
        const { vertical, rtl, writingMode } = getDirection(doc)
        this.#iframe.style.display = 'none'

        this.#vertical = vertical
        this.#rtl = rtl
        this.#writingMode = writingMode

        this.#contentRange.selectNodeContents(doc.body)
        const layout = beforeRender?.({ vertical, rtl })
        this.#iframe.style.display = 'block'
        this.render(layout)
        this.#observer.observe(doc.body)

        // the resize observer above doesn't work in Firefox
        // (see https://bugzilla.mozilla.org/show_bug.cgi?id=1832939)
        // until the bug is fixed we can at least account for font load
        doc.fonts.ready.then(() => this.expand())

        resolve()
      }, { once: true })
      this.#iframe.src = src
    })
  }
  render(layout) {
    if (!layout) return
    this.#column = layout.flow !== 'scrolled'
    this.#layout = layout
    if (this.#column) this.columnize(layout)
    else this.scrolled(layout)
  }
  scrolled({ gap, columnWidth }) {
    const vertical = this.#vertical
    const doc = this.document
    if (!doc) return
    setStylesImportant(doc.documentElement, {
      'box-sizing': 'border-box',
      'padding': vertical ? `${gap}px 0` : `0 ${gap}px`,
      'column-width': 'auto',
      'height': 'auto',
      'width': 'auto',
    })
    setStylesImportant(doc.body, {
      [vertical ? 'max-height' : 'max-width']: `${columnWidth}px`,
      'margin': 'auto',
    })
    this.setImageSize()
    this.expand()
  }
  columnize({ width, height, gap, columnWidth, topMargin, bottomMargin }) {
    const vertical = this.#vertical
    this.#size = vertical ? height : width

    const doc = this.document

    const verticlePadding = `${gap / 2}px ${topMargin}px ${gap / 2}px ${bottomMargin}px`
    const horizontalPadding = `${topMargin}px ${gap / 2}px ${bottomMargin}px ${gap / 2}px`

    setStylesImportant(doc.documentElement, {
      'box-sizing': 'border-box',
      'column-width': `${Math.trunc(columnWidth)}px`,
      'column-gap': `${gap}px`,
      'column-fill': 'auto',
      ...(vertical
        ? { 'width': `${width}px` }
        : { 'height': `${height}px` }),
      'padding': vertical ? verticlePadding : horizontalPadding,
      'overflow': 'hidden',
      // force wrap long words
      'overflow-wrap': 'break-word',
      // reset some potentially problematic props
      'position': 'static', 'border': '0', 'margin': '0',
      'max-height': 'none', 'max-width': 'none',
      'min-height': 'none', 'min-width': 'none',
      // fix glyph clipping in WebKit
      '-webkit-line-box-contain': 'block glyphs replaced',
    })
    setStylesImportant(doc.body, {
      'max-height': 'none',
      'max-width': 'none',
      'margin': '0',
    })
    this.setImageSize()
    this.expand()
  }
  setImageSize() {
    const { width, height, topMargin, bottomMargin, columnWidth } = this.#layout
    const vertical = this.#vertical
    const doc = this.document
    const availablePageHeight = Math.max(1, height - topMargin - bottomMargin)
    const availablePageWidth = Math.max(1, width - topMargin - bottomMargin)

    if (doc.body.classList.contains('anx-image-only-page')) {
      setStylesImportant(doc.body, {
        'width': '100%',
        'max-width': '100%',
        'box-sizing': 'border-box',
      })
      for (const wrapper of doc.body.querySelectorAll('.anx-image-page-wrapper')) {
        setStylesImportant(wrapper, {
          'width': '100%',
          'max-width': '100%',
          'height': 'auto',
          'box-sizing': 'border-box',
        })
      }
    }

    for (const el of doc.body.querySelectorAll('img, svg, video')) {
      // preserve max size if they are already set
      const { maxHeight, maxWidth } = doc.defaultView.getComputedStyle(el)
      // Cap max-width to the column width to prevent images from overflowing
      // into the next page when the EPUB embeds a large inline max-width value.
      const effectiveMaxWidth = el.closest('table')
        ? '100%'
        : vertical
        ? `${availablePageWidth}px`
        : columnWidth
          ? `${columnWidth}px`
          : (maxWidth !== 'none' && maxWidth !== '0px' ? maxWidth : '100%')
      const shouldExpand = !el.closest('table') && (
        el.classList.contains('anx-page-media')
        || el.classList.contains('anx-expandable-image')
      )
      setStylesImportant(el, {
        'max-height': vertical
          ? (maxHeight !== 'none' && maxHeight !== '0px' ? maxHeight : '100%')
          : `${availablePageHeight}px`,
        'max-width': effectiveMaxWidth,
        'object-fit': 'contain',
        'page-break-inside': 'avoid',
        'break-inside': 'avoid',
        'box-sizing': 'border-box',
        ...(shouldExpand ? {
          // Override publisher width attributes/styles only for full-page or
          // high-resolution standalone images. Height remains proportional
          // and max-height prevents spill into the next page.
          'width': vertical
            ? `${availablePageWidth}px`
            : (columnWidth ? `${columnWidth}px` : '100%'),
          'height': 'auto',
          'display': 'block',
          'margin-left': 'auto',
          'margin-right': 'auto',
        } : {}),
      })
    }
  }
  expand() {
    const { documentElement } = this.document
    if (this.#column) {
      const side = this.#vertical ? 'height' : 'width'
      const otherSide = this.#vertical ? 'width' : 'height'
      this.#contentRange.selectNodeContents(this.document.body)
      const contentRect = this.#contentRange.getBoundingClientRect()
      const rootRect = documentElement.getBoundingClientRect()
      // offset caused by column break at the start of the page
      // which seem to be supported only by WebKit and only for horizontal writing
      const contentStart = this.#vertical ? 0
        : this.#rtl ? rootRect.right - contentRect.right : contentRect.left - rootRect.left
      const contentSize = contentStart + contentRect[side]
      const pageCount = Math.ceil(contentSize / this.#size)
      const expandedSize = pageCount * this.#size
      this.#element.style.padding = '0'
      this.#iframe.style[side] = `${expandedSize}px`
      this.#element.style[side] = `${expandedSize + this.#size * 2}px`
      this.#iframe.style[otherSide] = '100%'
      this.#element.style[otherSide] = '100%'
      documentElement.style[side] = `${this.#size}px`
      if (this.#overlayer) {
        this.#overlayer.element.style.margin = '0'
        this.#overlayer.element.style.left = this.#vertical ? '0' : `${this.#size}px`
        this.#overlayer.element.style.top = this.#vertical ? `${this.#size}px` : '0'
        this.#overlayer.element.style[side] = `${expandedSize}px`
        this.#overlayer.redraw()
      }
    } else {
      const side = this.#vertical ? 'width' : 'height'
      const otherSide = this.#vertical ? 'height' : 'width'
      const contentSize = documentElement.getBoundingClientRect()[side]
      const expandedSize = contentSize
      const { margin } = this.#layout
      const padding = this.#vertical ? `0 ${margin}px` : `${margin}px 0`
      this.#element.style.padding = padding
      this.#iframe.style[side] = `${expandedSize}px`
      this.#element.style[side] = `${expandedSize}px`
      this.#iframe.style[otherSide] = '100%'
      this.#element.style[otherSide] = '100%'
      if (this.#overlayer) {
        this.#overlayer.element.style.margin = padding
        this.#overlayer.element.style.left = '0'
        this.#overlayer.element.style.top = '0'
        this.#overlayer.element.style[side] = `${expandedSize}px`
        this.#overlayer.redraw()
      }
    }
    this.onExpand()
  }
  set overlayer(overlayer) {
    this.#overlayer = overlayer
    this.#element.append(overlayer.element)
  }
  get overlayer() {
    return this.#overlayer
  }
  get writingMode() {
    return this.#writingMode
  }
  destroy() {
    if (this.document) this.#observer.unobserve(this.document.body)
  }
}

// NOTE: everything here assumes the so-called "negative scroll type" for RTL
export class Paginator extends HTMLElement {
  static observedAttributes = [
    'flow', 'gap', 'top-margin', 'bottom-margin', 'background-color',
    'max-inline-size', 'max-block-size', 'max-column-count', 'column-threshold', 'bgimg-url',
    'bgimg-blur', 'bgimg-opacity', 'bgimg-fit', 'eink-mode', 'page-turn-style',
  ]
  #root = this.attachShadow({ mode: 'open' })
  #observer = new ResizeObserver(() => this.render())
  #top
  #background
  #container
  #staging
  #coverLayer
  #coverScroller
  // #header
  // #footer
  #view
  #coverView = null
  #coverSectionSrc = null
  #coverSectionIndex = -1
  #coverReady = false
  #coverSyncTimer = null
  #coverSyncGeneration = 0
  #coverDragState = null
  #vertical = false
  #rtl = false
  #margin = 0
  #index = -1
  #currentSectionSrc = null
  #anchor = 0 // anchor view to a fraction (0-1), Range, or Element
  #justAnchored = false
  #locked = false // while true, serialize navigation cleanly
  #queuedTurnDir = 0
  #activeAnimation = null
  #preloadedSrc = new Map()
  #preloadTimer = null
  #styles
  #styleMap = new WeakMap()
  #mediaQuery = matchMedia('(prefers-color-scheme: dark)')
  #mediaQueryListener
  #ignoreNativeScroll = false
  #pendingScrollFrame = null
  #touchState
  #touchScrolled
  #loadingNext = false
  #loadingPrev = false
  #pendingRelocate = null
  #isSnapping = false
  constructor() {
    super()
    this.#root.innerHTML = `<style>
        :host {
            display: block;
        }
        :host, #top {
            box-sizing: border-box;
            position: relative;
            overflow: hidden;
            width: 100%;
            height: 100%;
        }
        #top {
            height: 100%;
            /* --_gap: 7%; */
            background-color: var(--_background-color);
            --_max-inline-size: 720px;
            --_max-block-size: 1440px;
            --_max-column-count: 2;
            --_max-column-count-portrait: 1;
            --_max-column-count-spread: var(--_max-column-count);
            --_half-gap: calc(var(--_gap) / 2);
            --_max-width: calc(var(--_max-inline-size) * var(--_max-column-count-spread));
            --_max-height: var(--_max-block-size);
            display: grid;
            grid-template-columns:
                minmax(var(--_half-gap), 1fr)
                var(--_half-gap)
                minmax(0, calc(var(--_max-width) - var(--_gap)))
                var(--_half-gap)
                minmax(var(--_half-gap), 1fr);
            grid-template-rows:
                var(--_top-margin)
                1fr
                var(--_bottom-margin);
        }
        #top.vertical {
            --_max-column-count-spread: var(--_max-column-count-portrait);
            --_max-width: var(--_max-block-size);
            --_max-height: calc(var(--_max-inline-size) * var(--_max-column-count-spread));
        }
        @media (orientation: portrait) {
            #top {
                --_max-column-count-spread: var(--_max-column-count-portrait);
            }
            #top.vertical {
                --_max-column-count-spread: var(--_max-column-count);
            }
        }
        #background {
            grid-column: 1 / -1;
            grid-row: 1 / -1;
        }
        #container {
            grid-column: 1 / -1;
            grid-row: 1 / -1;
            overflow-x: auto;
            overflow-y: hidden;
            -webkit-overflow-scrolling: touch;
            -ms-overflow-style: none;  /* Internet Explorer 10+ */
            scrollbar-width: none;  /* Firefox */
        }
        #container::-webkit-scrollbar {
            display: none;  /* Safari and Chrome */
        }
        #staging {
            grid-column: 1 / -1;
            grid-row: 1 / -1;
            position: relative;
            overflow: hidden;
            visibility: hidden;
            pointer-events: none;
            z-index: 0;
        }
        #cover-layer {
            grid-column: 1 / -1;
            grid-row: 1 / -1;
            position: relative;
            overflow: hidden;
            visibility: hidden;
            pointer-events: none;
            z-index: 4;
            background-color: var(--_background-color);
            will-change: transform;
        }
        #cover-scroller {
            width: 100%;
            height: 100%;
            overflow: hidden;
            pointer-events: none;
        }
        :host([flow="scrolled"]) #container {
            grid-column: 1 / -1;
            grid-row: 2;
            overflow: auto;
        }
        #header {
            grid-column: 3 / 4;
            grid-row: 1;
        }
        #footer {
            grid-column: 3 / 4;
            grid-row: 3;
            align-self: end;
        }
        #header, #footer {
            display: grid;
            height: var(--_margin);
        }
        #header > *, #footer > * {
            display: flex;
            align-items: center;
            min-width: 0;
        }
        #header > * > *, #footer > * > * {
            width: 100%;
            overflow: hidden;
            white-space: nowrap;
            text-overflow: ellipsis;
            text-align: center;
            font-size: .75em;
            opacity: .6;
        }
        </style>
        <div id="top">
            <div id="background" part="filter"></div>
            <div id="staging" aria-hidden="true"></div>
            <div id="container"></div>
            <div id="cover-layer" aria-hidden="true">
                <div id="cover-scroller"></div>
            </div>
        </div>
        `

    this.#top = this.#root.getElementById('top')
    this.#background = this.#root.getElementById('background')
    this.#staging = this.#root.getElementById('staging')
    this.#container = this.#root.getElementById('container')
    this.#coverLayer = this.#root.getElementById('cover-layer')
    this.#coverScroller = this.#root.getElementById('cover-scroller')
    // this.#header = this.#root.getElementById('header')
    // this.#footer = this.#root.getElementById('footer')

    this.#observer.observe(this.#container)
    this.#container.addEventListener('scroll', () => {
      if (this.#ignoreNativeScroll) return
      if (this.#justAnchored) {
        this.#justAnchored = false
        return
      }
      if (this.#pendingScrollFrame)
        cancelAnimationFrame(this.#pendingScrollFrame)
      this.#pendingScrollFrame = requestAnimationFrame(() => {
        this.#pendingScrollFrame = null
        this.#afterScroll('scroll')
        if (this.scrolled) this.#handleScrollBoundaries()
      })
    })

    const opts = { passive: false }
    this.addEventListener('touchstart', this.#onTouchStart.bind(this), opts)
    this.addEventListener('touchmove', this.#onTouchMove.bind(this), opts)
    this.addEventListener('touchend', this.#onTouchEnd.bind(this), opts)
    this.addEventListener('load', ({ detail: { doc } }) => {
      doc.addEventListener('touchstart', this.#onTouchStart.bind(this), opts)
      doc.addEventListener('touchmove', this.#onTouchMove.bind(this), opts)
      doc.addEventListener('touchend', this.#onTouchEnd.bind(this), opts)
    })

    this.#mediaQueryListener = () => {
      if (!this.#view) return
      this.#applyBackground()
    }
    this.#mediaQuery.addEventListener('change', this.#mediaQueryListener)
  }
  attributeChangedCallback(name, _, value) {
    switch (name) {
      case 'flow':
        this.render()
        break
      case 'top-margin':
      case 'max-block-size':
      case 'background-color':
        this.#top.style.setProperty('--_' + name, value)
        break
      case 'bottom-margin':
      case 'gap':
      case 'max-column-count':
      case 'column-threshold':
      case 'max-inline-size':
        // needs explicit `render()` as it doesn't necessarily resize
        this.#top.style.setProperty('--_' + name, value)
        this.render()
        break
      case 'bgimg-url':
      case 'bgimg-blur':
      case 'bgimg-opacity':
      case 'bgimg-fit':
        if (this.#background) this.#applyBackground()
        break
      case 'eink-mode':
      case 'page-turn-style':
        if (!this.isCoverMode) {
          this.#destroyCoverView()
        } else if (this.#currentSectionSrc && this.#index >= 0) {
          this.#scheduleCoverSync(this.#index, this.#currentSectionSrc)
        }
        break
    }
  }
  get isEInkMode() {
    return this.getAttribute('eink-mode') === 'true'
  }
  get pageTurnStyle() {
    if (this.isEInkMode) return 'noAnimation'
    const attr = this.getAttribute('page-turn-style')
    if (attr) return attr
    return this.hasAttribute('animated') ? 'slide' : 'noAnimation'
  }
  get isCoverMode() {
    return !this.scrolled && !this.isEInkMode && !this.#vertical && this.pageTurnStyle === 'cover'
  }
  #cancelActiveAnimation(snapToEnd = true) {
    if (this.#activeAnimation) {
      const anim = this.#activeAnimation
      this.#activeAnimation = null
      anim.cancel(snapToEnd)
    }
  }
  #destroyCoverView() {
    this.#coverSyncGeneration += 1
    if (this.#coverSyncTimer) {
      clearTimeout(this.#coverSyncTimer)
      this.#coverSyncTimer = null
    }
    this.#hideCoverLayer()
    if (this.#coverView) {
      this.#coverView.destroy()
      if (this.#coverView.element.parentNode === this.#coverScroller) {
        this.#coverScroller.removeChild(this.#coverView.element)
      }
      this.#coverView = null
    }
    this.#coverReady = false
    this.#coverSectionSrc = null
    this.#coverSectionIndex = -1
    this.#coverDragState = null
  }
  #hideCoverLayer() {
    if (!this.#coverLayer) return
    this.#coverLayer.style.visibility = 'hidden'
    this.#coverLayer.style.transform = ''
    this.#coverLayer.style.boxShadow = ''
  }
  #scheduleCoverSync(index, src) {
    if (!this.isCoverMode || !src) {
      this.#destroyCoverView()
      return
    }
    if (this.#coverReady && this.#coverSectionIndex === index && this.#coverSectionSrc === src) {
      return
    }
    const gen = ++this.#coverSyncGeneration
    if (this.#coverSyncTimer) {
      clearTimeout(this.#coverSyncTimer)
      this.#coverSyncTimer = null
    }
    this.#coverReady = false
    this.#coverSyncTimer = setTimeout(() => {
      this.#coverSyncTimer = null
      if (gen !== this.#coverSyncGeneration || !this.isCoverMode) return
      void this.#buildCoverView(index, src, gen)
    }, 60)
  }
  async #buildCoverView(index, src, gen) {
    if (gen !== this.#coverSyncGeneration || !this.isCoverMode || !src) return
    if (this.#coverView) {
      this.#coverView.destroy()
      if (this.#coverView.element.parentNode === this.#coverScroller) {
        this.#coverScroller.removeChild(this.#coverView.element)
      }
      this.#coverView = null
    }
    const coverView = new View({
      container: this,
      onExpand: () => {},
    })
    this.#coverScroller.append(coverView.element)
    const afterLoad = doc => {
      if (doc.head) {
        const $styleBefore = doc.createElement('style')
        doc.head.prepend($styleBefore)
        const $style = doc.createElement('style')
        doc.head.append($style)
        if (this.#styles) {
          if (Array.isArray(this.#styles)) {
            $styleBefore.textContent = this.#styles[0]
            $style.textContent = this.#styles[1]
          } else {
            $style.textContent = this.#styles
          }
        }
        this.#styleMap.set(doc, [$styleBefore, $style])
      }
    }
    try {
      await coverView.load(src, afterLoad, ({ vertical, rtl }) =>
        this.#computeLayout({ vertical, rtl }))
    } catch {
      coverView.destroy()
      if (coverView.element.parentNode === this.#coverScroller) {
        this.#coverScroller.removeChild(coverView.element)
      }
      return
    }
    if (gen !== this.#coverSyncGeneration || !this.isCoverMode) {
      coverView.destroy()
      if (coverView.element.parentNode === this.#coverScroller) {
        this.#coverScroller.removeChild(coverView.element)
      }
      return
    }
    this.#coverView = coverView
    this.#coverSectionSrc = src
    this.#coverSectionIndex = index
    this.#coverReady = true
  }
  #syncCoverPageOffset(page) {
    if (!this.#coverReady || !this.#coverScroller) return false
    const offset = this.size * (this.#rtl ? -page : page)
    this.#coverScroller.scrollLeft = offset
    return true
  }
  #setCoverTransform(dx) {
    if (!this.#coverLayer) return
    this.#coverLayer.style.visibility = 'visible'
    this.#coverLayer.style.transform = `translate3d(${dx}px, 0, 0)`
    this.#coverLayer.style.boxShadow = this.#rtl
      ? '-8px 0 24px rgba(0, 0, 0, 0.22)'
      : '8px 0 24px rgba(0, 0, 0, 0.22)'
  }
  #schedulePreload(currentIndex) {
    if (!this.sections?.length) return
    if (this.#preloadTimer) {
      clearTimeout(this.#preloadTimer)
      this.#preloadTimer = null
    }
    const nextIdx = this.#adjacentIndex(1)
    const prevIdx = this.#adjacentIndex(-1)
    const keep = new Set([currentIndex])
    if (nextIdx != null) keep.add(nextIdx)
    if (prevIdx != null) keep.add(prevIdx)

    for (const [cachedIndex] of this.#preloadedSrc.entries()) {
      if (!keep.has(cachedIndex)) {
        this.#preloadedSrc.delete(cachedIndex)
        this.sections[cachedIndex]?.unload?.()
      }
    }

    const targets = [nextIdx, prevIdx].filter(i => i != null && !this.#preloadedSrc.has(i))
    if (!targets.length) return

    this.#preloadTimer = setTimeout(() => {
      this.#preloadTimer = null
      for (const idx of targets) {
        if (this.#preloadedSrc.has(idx) || !this.sections?.[idx]?.load) continue
        const p = Promise.resolve(this.sections[idx].load()).catch(() => {
          this.#preloadedSrc.delete(idx)
          return null
        })
        this.#preloadedSrc.set(idx, p)
      }
    }, 120)
  }
  open(book) {
    this.bookDir = book.dir
    this.sections = book.sections
  }
  #applyBackground() {
    const url = this.getAttribute('bgimg-url') ?? 'none'
    const blur = parseFloat(this.getAttribute('bgimg-blur') ?? '0')
    const opacity = parseFloat(this.getAttribute('bgimg-opacity') ?? '1')
    const fit = this.getAttribute('bgimg-fit') ?? 'cover'
    applyBackground(this.#background, url, blur, opacity, fit)
  }
  #computeLayout({ vertical, rtl }) {
    const { width, height } = this.#container.getBoundingClientRect()
    const size = vertical ? height : width
    const style = getComputedStyle(this.#top)
    const maxInlineSize = parseFloat(style.getPropertyValue('--_column-threshold')) || parseFloat(style.getPropertyValue('--_max-inline-size'))
    const maxColumnCount = parseInt(style.getPropertyValue('--_max-column-count'))
    const margin = parseFloat(style.getPropertyValue('--_top-margin'))
    const g = parseFloat(style.getPropertyValue('--_gap')) / 100
    const gap = -g / (g - 1) * size
    const topMargin = parseFloat(style.getPropertyValue('--_top-margin'))
    const bottomMargin = parseFloat(style.getPropertyValue('--_bottom-margin'))
    const flow = this.getAttribute('flow')
    if (flow === 'scrolled') {
      return { flow, margin, gap, columnWidth: maxInlineSize, topMargin, bottomMargin }
    }
    const divisor = maxColumnCount == 0
      ? Math.min(2, Math.ceil(size / maxInlineSize))
      : maxColumnCount
    const columnWidth = (size / divisor) - gap
    return { height, width, margin, gap, columnWidth, topMargin, bottomMargin }
  }
  #createStagingView() {
    const view = new View({
      container: this,
      onExpand: () => {
        if (view === this.#view) this.scrollToAnchor(this.#anchor)
      },
    })
    if (this.#view) {
      // Load the incoming chapter in-place inside #container while hidden so we
      // avoid blank flashes without ever re-parenting the <iframe> (re-parenting
      // reloads the iframe to about:blank in Chromium/Android WebView).
      Object.assign(view.element.style, {
        position: 'absolute',
        inset: '0',
        visibility: 'hidden',
        pointerEvents: 'none',
      })
    }
    this.#container.append(view.element)
    return view
  }
  #commitView(view) {
    const wasHidden = view.element.style.visibility === 'hidden'
    if (this.#view && this.#view !== view) {
      this.#view.destroy()
      if (this.#view.element.parentNode === this.#container) {
        this.#container.removeChild(this.#view.element)
      }
    }
    Object.assign(view.element.style, {
      position: 'relative',
      inset: '',
      visibility: '',
      pointerEvents: '',
    })
    this.#view = view
    if (wasHidden) view.expand()
    return view
  }
  #beforeRender({ vertical, rtl }) {
    this.#vertical = vertical
    this.#rtl = rtl
    this.#top.classList.toggle('vertical', vertical)

    // set background to `doc` background
    // this is needed because the iframe does not fill the whole element
    this.#applyBackground()

    const { width, height } = this.#container.getBoundingClientRect()
    const size = vertical ? height : width

    const style = getComputedStyle(this.#top)
    const maxInlineSize = parseFloat(style.getPropertyValue('--_column-threshold')) || parseFloat(style.getPropertyValue('--_max-inline-size'))
    const maxColumnCount = parseInt(style.getPropertyValue('--_max-column-count'))
    const margin = parseFloat(style.getPropertyValue('--_top-margin'))
    this.#margin = margin

    const g = parseFloat(style.getPropertyValue('--_gap')) / 100
    // The gap will be a percentage of the #container, not the whole view.
    // This means the outer padding will be bigger than the column gap. Let
    // `a` be the gap percentage. The actual percentage for the column gap
    // will be (1 - a) * a. Let us call this `b`.
    //
    // To make them the same, we start by shrinking the outer padding
    // setting to `b`, but keep the column gap setting the same at `a`. Then
    // the actual size for the column gap will be (1 - b) * a. Repeating the
    // process again and again, we get the sequence
    //     x₁ = (1 - b) * a
    //     x₂ = (1 - x₁) * a
    //     ...
    // which converges to x = (1 - x) * a. Solving for x, x = a / (1 + a).
    // So to make the spacing even, we must shrink the outer padding with
    //     f(x) = x / (1 + x).
    // But we want to keep the outer padding, and make the inner gap bigger.
    // So we apply the inverse, f⁻¹ = -x / (x - 1) to the column gap.
    const gap = -g / (g - 1) * size

    const topMargin = parseFloat(style.getPropertyValue('--_top-margin'))
    const bottomMargin = parseFloat(style.getPropertyValue('--_bottom-margin'))

    const flow = this.getAttribute('flow')
    if (flow === 'scrolled') {
      this.#container.style.overflowX = 'auto'
      this.#container.style.overflowY = 'auto'
    } else if (vertical) {
      this.#container.style.overflowX = 'hidden'
      this.#container.style.overflowY = 'auto'
    } else {
      this.#container.style.overflowX = 'auto'
      this.#container.style.overflowY = 'hidden'
    }
    if (flow === 'scrolled') {
      // FIXME: vertical-rl only, not -lr
      this.setAttribute('dir', vertical ? 'rtl' : 'ltr')
      this.#top.style.padding = '0'
      const columnWidth = maxInlineSize

      this.heads = null
      this.feet = null
      // this.#header.replaceChildren()
      // this.#footer.replaceChildren()

      return { flow, margin, gap, columnWidth, topMargin, bottomMargin }
    }

    const divisor = maxColumnCount == 0
      ? Math.min(2, Math.ceil(size / maxInlineSize))
      : maxColumnCount

    const columnWidth = (size / divisor) - gap
    this.setAttribute('dir', rtl ? 'rtl' : 'ltr')

    const marginalDivisor = vertical
      ? Math.min(2, Math.ceil(width / maxInlineSize))
      : divisor
    const marginalStyle = {
      gridTemplateColumns: `repeat(${marginalDivisor}, 1fr)`,
      gap: `${gap}px`,
      direction: this.bookDir === 'rtl' ? 'rtl' : 'ltr',
    }
    // Object.assign(this.#header.style, marginalStyle)
    // Object.assign(this.#footer.style, marginalStyle)
    const heads = makeMarginals(marginalDivisor, 'head')
    const feet = makeMarginals(marginalDivisor, 'foot')
    this.heads = heads.map(el => el.children[0])
    this.feet = feet.map(el => el.children[0])
    // this.#header.replaceChildren(...heads)
    // this.#footer.replaceChildren(...feet)

    return { height, width, margin, gap, columnWidth, topMargin, bottomMargin }
  }
  render() {
    if (!this.#view) return
    const layout = this.#beforeRender({
      vertical: this.#vertical,
      rtl: this.#rtl,
    })
    this.#view.render(layout)
    if (this.#coverView && this.isCoverMode) {
      this.#coverView.render(layout)
    }
    this.scrollToAnchor(this.#anchor)
  }
  get scrolled() {
    return this.getAttribute('flow') === 'scrolled'
  }
  get scrollProp() {
    const { scrolled } = this
    return this.#vertical ? (scrolled ? 'scrollLeft' : 'scrollTop')
      : scrolled ? 'scrollTop' : 'scrollLeft'
  }
  get sideProp() {
    const { scrolled } = this
    return this.#vertical ? (scrolled ? 'width' : 'height')
      : scrolled ? 'height' : 'width'
  }
  get vertical() {
    return this.#vertical
  }
  get size() {
    return this.#container.getBoundingClientRect()[this.sideProp]
  }
  get viewSize() {
    return this.#view.element.getBoundingClientRect()[this.sideProp]
  }
  get start() {
    return Math.abs(this.#container[this.scrollProp])
  }
  get end() {
    return this.start + this.size
  }
  get page() {
    return Math.floor(((this.start + this.end) / 2) / this.size)
  }
  get pages() {
    return Math.round(this.viewSize / this.size)
  }
  scrollBy(dx, dy) {
    const element = this.#container
    const prop = this.scrollProp
    const horizontal = prop === 'scrollLeft'
    const delta = horizontal ? dx : dy
    if (horizontal) element.scrollBy({ left: delta, top: 0, behavior: 'auto' })
    else element.scrollBy({ left: 0, top: delta, behavior: 'auto' })
  }
  #computeTouchVelocity(state) {
    const samples = state?.samples
    if (samples && samples.length >= 2) {
      const last = samples[samples.length - 1]
      const first = samples[0]
      const dt = last.t - first.t
      if (dt > 4) {
        return {
          vx: (first.x - last.x) / dt,
          vy: (first.y - last.y) / dt,
        }
      }
    }
    return {
      vx: state?.vx ?? 0,
      vy: state?.vy ?? 0,
    }
  }
  snap(vx, vy, touchState) {
    if (this.#isSnapping) return

    const state = touchState ?? this.#touchState
    const weighted = this.#computeTouchVelocity(state)
    const velocity = this.#vertical ? (weighted.vy || vy) : (weighted.vx || vx)
    const { pages, size } = this
    if (!pages || size === 0) return

    const element = this.#container
    const { scrollProp } = this
    const isHorizontal = scrollProp === 'scrollLeft'

    // Stop native momentum scrolling immediately
    const currentScrollPos = element[scrollProp]
    const overflowProp = isHorizontal ? 'overflowX' : 'overflowY'
    const prevOverflow = element.style[overflowProp]
    element.style[overflowProp] = 'hidden'
    element[scrollProp] = currentScrollPos

    const currentOffset = Math.abs(currentScrollPos)
    const originPage = state?.startPage ?? Math.round(currentOffset / size)
    const originOffset = originPage * size
    const dragDelta = currentOffset - originOffset
    const displacementRatio = dragDelta / size

    // Positive dirVelocity means moving toward higher page index (next)
    const dirVelocity = (!this.#vertical && this.#rtl) ? -velocity : velocity
    const velocityThreshold = 0.28
    const distanceThreshold = 0.22

    let targetPage = originPage
    if (Math.abs(dirVelocity) > velocityThreshold) {
      const velDir = dirVelocity > 0 ? 1 : -1
      // Only follow velocity when displacement isn't strongly in the opposite direction
      if (dragDelta * velDir >= -size * 0.1) {
        targetPage = originPage + velDir
      }
    } else if (Math.abs(displacementRatio) > distanceThreshold) {
      targetPage = originPage + (displacementRatio > 0 ? 1 : -1)
    }

    // Single page limit
    if (!this.scrolled) {
      const delta = targetPage - originPage
      if (delta > 1) targetPage = originPage + 1
      else if (delta < -1) targetPage = originPage - 1
    }

    // Boundary limits
    targetPage = Math.max(0, Math.min(pages - 1, targetPage))

    const targetOffset = targetPage * size
    const distance = Math.abs(targetOffset - currentOffset)
    const duration = Math.max(150, Math.min(260, 220 * (distance / (size || 1))))

    const pageArg = this.#rtl ? -targetPage : targetPage
    this.#isSnapping = true

    const crossesChapter = targetPage <= 0 ? -1 : targetPage >= pages - 1 ? 1 : null
    if (crossesChapter && this.#adjacentIndex(crossesChapter) != null && this.isEInkMode) {
      return this.#goTo({
        index: this.#adjacentIndex(crossesChapter),
        anchor: crossesChapter < 0 ? () => 1 : () => 0,
      }).finally(() => {
        this.#isSnapping = false
        element.style[overflowProp] = prevOverflow
      })
    }

    return this.#scrollToPage(pageArg, 'snap', {
      animate: !this.isEInkMode,
      duration,
      easing: easeOutCubic,
    })
      .then(() => {
        if (crossesChapter) return this.#goTo({
          index: this.#adjacentIndex(crossesChapter),
          anchor: crossesChapter < 0 ? () => 1 : () => 0,
        })
      })
      .finally(() => {
        this.#isSnapping = false
        element.style[overflowProp] = prevOverflow
      })
  }
  #isGestureBlocked(e) {
    if (globalThis.__anxOverlayBlocked || globalThis.__anxDragSelecting || globalThis.__anxHasActiveSelection) {
      return true
    }
    const targetDoc = e?.target?.ownerDocument || (e?.target?.nodeType === 9 ? e.target : null)
    const docSel = targetDoc?.getSelection?.()
    if (docSel && !docSel.isCollapsed && docSel.toString().trim().length > 0) {
      return true
    }
    const winSel = window.getSelection?.()
    if (winSel && !winSel.isCollapsed && winSel.toString().trim().length > 0) {
      return true
    }
    return false
  }
  #onTouchStart(e) {
    if (this.#isGestureBlocked(e)) {
      this.#touchState = null
      this.#touchScrolled = false
      return
    }
    const touch = e.changedTouches[0]
    const scrollProp = this.scrollProp
    this.#touchState = {
      x: touch?.screenX, y: touch?.screenY,
      t: e.timeStamp,
      vx: 0, vy: 0,
      samples: touch ? [{ x: touch.screenX, y: touch.screenY, t: e.timeStamp }] : [],
      pinched: false,
      direction: 'none',
      startTouch: {
        x: e.touches[0].screenX,
        y: e.touches[0].screenY,
      },
      delta: { x: 0, y: 0 },
      startScroll: this.#container[scrollProp],
      startPage: this.page,
      lockedOffset: null,
      axis: scrollProp,
    }
    this.dispatchEvent(new CustomEvent('doctouchstart', {
      detail: {
        touch: e.changedTouches[0],
        touchState: this.#touchState,
      },
      bubbles: true,
      composed: true
    }))
  }
  #onTouchMove(e) {
    const state = this.#touchState
    if (this.#isGestureBlocked(e)) {
      if (state && !this.scrolled && this.scrollProp === 'scrollLeft' && state.startScroll != null) {
        this.#container.scrollLeft = state.startScroll
      }
      this.#touchState = null
      this.#touchScrolled = false
      return
    }

    const touch = e.changedTouches[0]
    if (!state || !touch) return

    const deltaX = touch.screenX - state.startTouch.x
    const deltaY = touch.screenY - state.startTouch.y

    const absDeltaX = Math.abs(deltaX);
    const absDeltaY = Math.abs(deltaY);

    state.delta.x = deltaX
    state.delta.y = deltaY

    const threshold = 12

    if (state.direction === 'none') {
      if (absDeltaX < threshold && absDeltaY < threshold) return;
      if (absDeltaY > absDeltaX * 1.8) {
        state.direction = 'vertical'
        if (this.scrollProp === 'scrollLeft' && state.lockedOffset == null)
          state.lockedOffset = state.startScroll ?? this.#container.scrollLeft
      } else {
        state.direction = 'horizontal'
      }
    }

    const axisProp = this.scrollProp
    state.axis = axisProp
    const horizontalAxis = axisProp === 'scrollLeft'
    const verticalAxis = axisProp === 'scrollTop'
    const horizontalDrag = state.direction === 'horizontal'
    const verticalDrag = state.direction === 'vertical'

    const forwarded = new CustomEvent('doctouchmove', {
      detail: {
        touch,
        touchState: state,
      },
      preventDefault: () => e.preventDefault(),
      bubbles: true,
      composed: true
    })
    this.dispatchEvent(forwarded)

    if (!this.scrolled && this.getAttribute('swipe-to-turn-page') !== 'true' &&
        globalThis.visualViewport.scale <= 1) {
      if (e.touches.length === 1) e.preventDefault()
      return
    }

    if (state.pinched) return
    state.pinched = globalThis.visualViewport.scale > 1
    if (state.pinched) return

    if (e.touches.length > 1) {
      if (this.#touchScrolled) e.preventDefault()
      return
    }

    const dt = e.timeStamp - state.t || 16.7
    const stepX = state.x - touch.screenX
    const stepY = state.y - touch.screenY
    state.x = touch.screenX
    state.y = touch.screenY
    state.t = e.timeStamp
    state.vx = stepX / dt
    state.vy = stepY / dt
    if (state.samples) {
      state.samples.push({ x: touch.screenX, y: touch.screenY, t: e.timeStamp })
      const cutoff = e.timeStamp - 80
      while (state.samples.length > 2 && state.samples[0].t < cutoff) {
        state.samples.shift()
      }
    }

    if (this.scrolled) return

    if (verticalDrag && horizontalAxis) {
      e.preventDefault()
      // Lock horizontal position during vertical drag (direction locking)
      if (state.lockedOffset == null)
        state.lockedOffset = state.startScroll ?? this.#container.scrollLeft
      this.#container.scrollLeft = state.lockedOffset
      return
    }

    if (verticalDrag && verticalAxis) {
      if (this.isEInkMode) {
        // Discrete swipe for vertical-writing E-ink: prevent pixel-by-pixel dragging
        e.preventDefault()
        this.#container.scrollTop = state.startScroll
        this.#touchScrolled = true
        return
      }
      this.#touchScrolled = true
      return
    }

    if (horizontalDrag && horizontalAxis) {
      this.#touchScrolled = true
      if (this.isEInkMode) {
        // E-ink mode: prevent pixel-by-pixel native scrolling that causes heavy ghosting.
        // Turn cleanly once the finger lifts if displacement/velocity meets threshold.
        e.preventDefault()
        if (state.startScroll != null) {
          this.#container.scrollLeft = state.startScroll
        }
        return
      }
      if (this.isCoverMode && this.#coverReady) {
        e.preventDefault()
        if (state.startScroll != null && !this.#coverDragState) {
          this.#container.scrollLeft = state.startScroll
        }
        this.#updateCoverDrag(state, deltaX)
        return
      }
      // rely on native scrolling for standard slide horizontal paging
    }
  }
  #updateCoverDrag(state, deltaX) {
    const { size, pages } = this
    if (!size || pages <= 2) return
    const originPage = state.startPage
    // In LTR: deltaX < 0 drags current page left to reveal next (dir = 1)
    // In RTL: deltaX > 0 drags current page right to reveal next (dir = 1)
    const dir = this.#rtl
      ? (deltaX > 0 ? 1 : -1)
      : (deltaX < 0 ? 1 : -1)

    if (!this.#coverDragState) {
      this.#cancelActiveAnimation(true)
      const targetPage = originPage + dir
      const isSameChapter = targetPage >= 1 && targetPage <= pages - 2
      if (!isSameChapter) {
        // Chapter boundary: record intent for release without exposing blank buffer
        this.#coverDragState = {
          dir,
          originPage,
          sameChapter: false,
          dx: 0,
        }
        return
      }
      this.#ignoreNativeScroll = true
      if (dir === 1) {
        this.#syncCoverPageOffset(originPage)
        this.#container.scrollLeft = size * (this.#rtl ? -(originPage + 1) : (originPage + 1))
      } else {
        this.#syncCoverPageOffset(originPage - 1)
        this.#container.scrollLeft = size * (this.#rtl ? -originPage : originPage)
      }
      this.#coverDragState = {
        dir,
        originPage,
        sameChapter: true,
        dx: dir === 1 ? 0 : (this.#rtl ? size : -size),
      }
    }

    const drag = this.#coverDragState
    if (!drag.sameChapter) return

    let visualDx
    if (drag.dir === 1) {
      visualDx = this.#rtl
        ? Math.max(0, Math.min(size, deltaX))
        : Math.min(0, Math.max(-size, deltaX))
    } else {
      visualDx = this.#rtl
        ? Math.max(0, Math.min(size, size + deltaX))
        : Math.min(0, Math.max(-size, -size + deltaX))
    }
    drag.dx = visualDx
    this.#setCoverTransform(visualDx)
  }
  async #finishCoverDrag(state) {
    const drag = this.#coverDragState
    this.#coverDragState = null
    if (!drag) return

    const { size } = this
    const weighted = this.#computeTouchVelocity(state)
    const dirVelocity = this.#rtl ? -weighted.vx : weighted.vx
    const signedDelta = this.#rtl ? state.delta.x : -state.delta.x
    const progress = (signedDelta * drag.dir) / (size || 1)
    const velMatch = dirVelocity * drag.dir

    const shouldComplete =
      (velMatch > 0.28 && progress >= -0.05) ||
      (progress > 0.22 && velMatch >= -0.25)

    if (!drag.sameChapter) {
      if (shouldComplete && this.#adjacentIndex(drag.dir) != null) {
        await this.#goTo({
          index: this.#adjacentIndex(drag.dir),
          anchor: drag.dir < 0 ? () => 1 : () => 0,
        })
      }
      return
    }

    const targetDx = drag.dir === 1
      ? (shouldComplete ? (this.#rtl ? size : -size) : 0)
      : (shouldComplete ? 0 : (this.#rtl ? size : -size))
    const remaining = Math.abs(targetDx - drag.dx)
    const duration = Math.max(120, Math.min(240, 220 * (remaining / (size || 1))))

    const anim = animateCancellable(
      drag.dx,
      targetDx,
      duration,
      easeOutCubic,
      x => this.#setCoverTransform(x),
    )
    this.#activeAnimation = anim
    await anim.promise
    if (this.#activeAnimation === anim) this.#activeAnimation = null

    const finalPage = shouldComplete ? drag.originPage + drag.dir : drag.originPage
    this.#container.scrollLeft = size * (this.#rtl ? -finalPage : finalPage)
    this.#hideCoverLayer()
    this.#afterScroll(shouldComplete ? 'snap' : 'scroll')
    this.#ignoreNativeScroll = false
  }
  #onTouchEnd(e) {
    const state = this.#touchState
    if (this.#isGestureBlocked(e) || !state) {
      this.#touchScrolled = false
      this.#touchState = null
      if (this.#coverDragState) {
        this.#hideCoverLayer()
        this.#coverDragState = null
        this.#ignoreNativeScroll = false
      }
      return
    }
    this.dispatchEvent(new CustomEvent('doctouchend', {
      detail: {
        touch: e.changedTouches[0],
        touchState: state,
      },
      bubbles: true,
      composed: true
    }))

    this.#touchScrolled = false
    if (!this.scrolled && this.getAttribute('swipe-to-turn-page') !== 'true') {
      this.#touchState = null
      return
    }
    if (this.scrolled) {
      this.#touchState = null
      return
    }

    const verticalLocked = state?.direction === 'vertical'
      && state.axis === 'scrollLeft'
      && state.lockedOffset != null

    if (verticalLocked) {
      // Restore original horizontal position and skip snapping to avoid accidental page turns
      this.#container.scrollLeft = state.lockedOffset
      this.#touchState = null
      if (this.#pendingRelocate) {
        const detail = this.#pendingRelocate
        this.#pendingRelocate = null
        this.dispatchEvent(new CustomEvent('relocate', { detail }))
      }
      return
    }

    // E-ink mode: discrete swipe-to-turn (zero intermediate frames, zero ghosting)
    if (this.isEInkMode) {
      const isHorizontalAxis = state.axis === 'scrollLeft'
      const matchedAxis = isHorizontalAxis
        ? state.direction === 'horizontal'
        : state.direction === 'vertical'
      if (matchedAxis) {
        const delta = isHorizontalAxis ? state.delta.x : state.delta.y
        const weighted = this.#computeTouchVelocity(state)
        const vel = isHorizontalAxis ? weighted.vx : weighted.vy
        const movedEnough = Math.abs(delta) >= 40 || Math.abs(vel) >= 0.35
        if (movedEnough) {
          const swipeForward = isHorizontalAxis
            ? (this.#rtl ? delta > 0 : delta < 0)
            : delta < 0
          this.#touchState = null
          if (swipeForward) void this.next()
          else void this.prev()
          return
        }
      }
      if (state.startScroll != null) {
        this.#container[state.axis] = state.startScroll
      }
      this.#touchState = null
      return
    }

    if (this.#coverDragState) {
      const s = state
      this.#touchState = null
      void this.#finishCoverDrag(s)
      return
    }

    // XXX: Firefox seems to report scale as 1... sometimes...?
    // at this point I'm basically throwing `requestAnimationFrame` at
    // anything that doesn't work
    requestAnimationFrame(() => {
      if (globalThis.visualViewport.scale === 1 && state)
        Promise.resolve(this.snap(state.vx, state.vy, state))
          .finally(() => { this.#touchState = null })
      else this.#touchState = null
    })
  }
  // allows one to process rects as if they were LTR and horizontal
  #getRectMapper() {
    if (this.scrolled) {
      const size = this.viewSize
      const margin = this.#margin
      return this.#vertical
        ? ({ left, right }) =>
          ({ left: size - right - margin, right: size - left - margin })
        : ({ top, bottom }) => ({ left: top + margin, right: bottom + margin })
    }
    const pxSize = this.pages * this.size
    return this.#rtl
      ? ({ left, right }) =>
        ({ left: pxSize - right, right: pxSize - left })
      : this.#vertical
        ? ({ top, bottom }) => ({ left: top, right: bottom })
        : f => f
  }
  async #scrollToRect(rect, reason) {
    if (this.scrolled) {
      const offset = this.#getRectMapper()(rect).left - this.#margin
      return this.#scrollTo(offset, reason)
    }
    const mappedRect = this.#getRectMapper()(rect)
    const left = mappedRect.left
    const pageIndex = Math.floor(left / this.size)
    const pageStart = pageIndex * this.size
    const pageEnd = pageStart + this.size
    const nudgedLeft = Math.min(left + this.#margin / 2, pageEnd - 1)
    const normalizedLeft = Math.max(pageStart, nudgedLeft)
    return this.#scrollToPage(Math.floor(normalizedLeft / this.size) + (this.#rtl ? -1 : 1), reason)
  }
  async #scrollTo(offset, reason, smooth) {
    const element = this.#container
    const { scrollProp, size } = this
    this.#cancelActiveAnimation(true)
    this.#ignoreNativeScroll = true

    const opts = typeof smooth === 'object' ? smooth ?? {} : {}
    const shouldAnimate = opts.animate ?? (reason === 'snap' || smooth === true)
    const easing = opts.easing ?? easeOutCubic

    const finish = () => {
      this.#afterScroll(reason)
      this.#ignoreNativeScroll = false
    }

    // If already at target position
    if (Math.abs(element[scrollProp] - offset) < 1) {
      finish()
      return
    }

    // FIXME: vertical-rl only, not -lr
    if (this.scrolled && this.#vertical) offset = -offset

    const useAnimation = shouldAnimate && this.hasAttribute('animated') && !this.isEInkMode

    if (useAnimation) {
      const distance = Math.abs(element[scrollProp] - offset)
      const duration = opts.duration ?? Math.max(150, Math.min(260, 220 * (distance / (size || 1))))

      this.#justAnchored = true

      const anim = animateCancellable(
        element[scrollProp],
        offset,
        duration,
        easing,
        x => element[scrollProp] = x,
      )
      this.#activeAnimation = anim
      return anim.promise.then(() => {
        if (this.#activeAnimation === anim) this.#activeAnimation = null
        element[scrollProp] = offset
        finish()
      }).catch(() => {
        if (this.#activeAnimation === anim) this.#activeAnimation = null
        this.#ignoreNativeScroll = false
      })
    } else {
      element[scrollProp] = offset
      finish()
    }
  }
  async #scrollToPage(page, reason, smooth) {
    const offset = this.size * (this.#rtl ? -page : page)
    return this.#scrollTo(offset, reason, smooth)
  }
  async scrollToAnchor(anchor, select) {
    this.#anchor = anchor
    const rects = uncollapse(anchor)?.getClientRects?.()
    // if anchor is an element or a range
    if (rects) {
      // when the start of the range is immediately after a hyphen in the
      // previous column, there is an extra zero width rect in that column
      const rect = Array.from(rects)
        .find(r => r.width > 0 && r.height > 0) || rects[0]
      if (!rect) return
      await this.#scrollToRect(rect, 'anchor')
      if (select) this.#selectAnchor()
      return
    }
    // if anchor is a fraction
    if (this.scrolled) {
      await this.#scrollTo(anchor * this.viewSize, 'anchor')
      return
    }
    const { pages } = this
    if (!pages) return
    const textPages = pages - 2
    const newPage = Math.round(anchor * (textPages - 1))
    await this.#scrollToPage(newPage + 1, 'anchor')
  }
  async ensureRangeVisible(range, { smooth = true } = {}) {
    if (!range) return false
    const rects = uncollapse(range)?.getClientRects?.()
    if (!rects || rects.length === 0) return false
    const rect = Array.from(rects)
      .find(r => r.width > 0 && r.height > 0) || rects[0]
    if (!rect) return false

    const mapper = this.#getRectMapper()
    const mappedRect = mapper(rect)

    if (this.scrolled) {
      const topPos = mappedRect.left
      const bandTop = this.start + this.size * 0.14
      const bandBottom = this.start + this.size * 0.72
      if (topPos >= bandTop && topPos <= bandBottom) {
        return false
      }
      const targetOffset = Math.max(0, topPos - this.size * 0.34)
      await this.#scrollTo(targetOffset, 'tts', { animate: smooth })
      return true
    }

    const left = mappedRect.left
    const pageIndex = Math.floor(left / this.size)
    const pageStart = pageIndex * this.size
    const pageEnd = pageStart + this.size
    const nudgedLeft = Math.min(left + this.#margin / 2, pageEnd - 1)
    const normalizedLeft = Math.max(pageStart, nudgedLeft)
    const targetPage = Math.floor(normalizedLeft / this.size) + (this.#rtl ? -1 : 1)
    const targetOffset = this.size * (this.#rtl ? -targetPage : targetPage)
    if (Math.abs(this.#container[this.scrollProp] - targetOffset) < 2) {
      return false
    }
    this.#anchor = range
    await this.#scrollToPage(targetPage, 'tts', { animate: smooth })
    return true
  }
  #selectAnchor() {
    const { defaultView } = this.#view.document
    if (this.#anchor.startContainer) {
      const sel = defaultView.getSelection()
      sel.removeAllRanges()
      sel.addRange(this.#anchor)
    }
  }
  #getVisibleRange() {
    if (this.scrolled) return getVisibleRange(this.#view.document,
      this.start + this.#margin, this.end - this.#margin, this.#getRectMapper())
    const size = this.#rtl ? -this.size : this.size
    return getVisibleRange(this.#view.document,
      this.start - size, this.end - size, this.#getRectMapper())
  }
  #hasVisibleLargeImage() {
    try {
      const doc = this.#view?.document
      if (!doc?.body) return false
      const media = doc.body.querySelectorAll('img, svg, canvas, video')
      if (!media.length) return false
      const iframe = doc.defaultView?.frameElement
      if (!iframe) return false
      const frameRect = iframe.getBoundingClientRect()
      const viewRect = this.#container.getBoundingClientRect()
      const viewArea = viewRect.width * viewRect.height
      if (viewArea <= 0) return false

      for (const el of media) {
        const r = el.getBoundingClientRect()
        if (r.width <= 0 || r.height <= 0) continue
        const left = frameRect.left + r.left
        const top = frameRect.top + r.top
        const right = left + r.width
        const bottom = top + r.height
        const visW = Math.max(0, Math.min(right, viewRect.right) - Math.max(left, viewRect.left))
        const visH = Math.max(0, Math.min(bottom, viewRect.bottom) - Math.max(top, viewRect.top))
        if (visW <= 0 || visH <= 0) continue
        if ((visW * visH) / viewArea >= 0.10 || (visW >= 120 && visH >= 120)) {
          return true
        }
      }
    } catch {
      return false
    }
    return false
  }
  #afterScroll(reason) {
    const range = this.#getVisibleRange()
    // don't set new anchor if relocation was to scroll to anchor or TTS sync
    if (reason !== 'anchor' && reason !== 'tts') this.#anchor = range
    else this.#justAnchored = true

    const index = this.#index
    const detail = { reason, range, index, hasLargeImage: this.#hasVisibleLargeImage() }
    if (this.scrolled) detail.fraction = this.start / this.viewSize
    else if (this.pages > 0) {
      const { page, pages } = this
      // this.#header.style.visibility = page > 1 ? 'visible' : 'hidden'
      detail.fraction = (page - 1) / (pages - 2)
      detail.size = 1 / (pages - 2)
    }
    if (!this.scrolled && reason === 'scroll' && (this.#touchState || this.#touchScrolled)) {
      this.#pendingRelocate = detail
      return
    }

    this.#pendingRelocate = null
    this.dispatchEvent(new CustomEvent('relocate', { detail }))
  }
  #handleScrollBoundaries() {
    // if (!this.scrolled || this.#locked) return
    
    // // Only trigger transitions when very close to boundaries (95% through)
    // const threshold = Math.min(50, this.size * 0.05) // Small threshold or 5% of size
    // const atEnd = this.viewSize - this.end <= threshold
    // const atStart = this.start <= threshold
    
    // // Only auto-load if we're actually at the boundary, not just approaching
    // if (atEnd && !this.#loadingNext) {
    //   const nextIndex = this.#adjacentIndex(1)
    //   if (nextIndex != null) {
    //     this.#loadingNext = true
    //     // Small delay to ensure scroll has finished
    //     setTimeout(() => {
    //       this.#goTo({
    //         index: nextIndex,
    //         anchor: () => 0,
    //       }).then(() => {
    //         this.#loadingNext = false
    //       }).catch(() => {
    //         this.#loadingNext = false
    //       })
    //     }, 200)
    //   }
    // }
    
    // if (atStart && !this.#loadingPrev) {
    //   const prevIndex = this.#adjacentIndex(-1)
    //   if (prevIndex != null) {
    //     this.#loadingPrev = true
    //     setTimeout(() => {
    //       this.#goTo({
    //         index: prevIndex,
    //         anchor: () => 1,
    //       }).then(() => {
    //         this.#loadingPrev = false
    //       }).catch(() => {
    //         this.#loadingPrev = false
    //       })
    //     }, 200)
    //   }
    // }
  }
  #applyStylesToDoc(doc, styles) {
    const $$styles = this.#styleMap.get(doc)
    if (!$$styles || !styles) return
    const [$beforeStyle, $style] = $$styles
    if (Array.isArray(styles)) {
      const [beforeStyle, style] = styles
      $beforeStyle.textContent = beforeStyle
      $style.textContent = style
    } else {
      $style.textContent = styles
    }
  }
  async #display(promise) {
    const { index, src, anchor, onLoad, select } = await promise
    this.#index = index
    if (src) {
      this.#currentSectionSrc = src
      // Load offscreen in #staging while keeping previous chapter visible on screen
      // to completely eliminate blank white flash on chapter transitions (especially E-ink).
      const view = this.#createStagingView()
      const afterLoad = doc => {
        if (doc.head) {
          const $styleBefore = doc.createElement('style')
          doc.head.prepend($styleBefore)
          const $style = doc.createElement('style')
          doc.head.append($style)
          this.#styleMap.set(doc, [$styleBefore, $style])
          this.#applyStylesToDoc(doc, this.#styles)
        }
        onLoad?.({ doc, index })
      }
      const beforeRender = this.#beforeRender.bind(this)
      await view.load(src, afterLoad, beforeRender)
      this.#commitView(view)
      this.dispatchEvent(new CustomEvent('create-overlayer', {
        detail: {
          doc: view.document, index,
          attach: overlayer => view.overlayer = overlayer,
        },
      }))
      if (this.isCoverMode) {
        this.#scheduleCoverSync(index, src)
      } else if (this.#coverView) {
        this.#destroyCoverView()
      }
      this.#schedulePreload(index)
    }
    await this.scrollToAnchor((typeof anchor === 'function'
      ? anchor(this.#view.document) : anchor) ?? 0, select)
  }
  #canGoToIndex(index) {
    return index >= 0 && index <= this.sections.length - 1
  }
  async #goTo({ index, anchor, select }) {
    if (index === this.#index) await this.#display({ index, anchor, select })
    else {
      const onLoad = detail => {
        this.#applyStylesToDoc(detail.doc, this.#styles)
        this.dispatchEvent(new CustomEvent('load', { detail }))
      }
      let src
      try {
        if (this.#preloadedSrc.has(index)) {
          src = await this.#preloadedSrc.get(index)
          if (!src) {
            this.#preloadedSrc.delete(index)
            src = await this.sections[index].load()
          }
        } else {
          src = await this.sections[index].load()
        }
        this.#preloadedSrc.set(index, Promise.resolve(src))
      } catch (e) {
        console.warn(e)
        console.warn(new Error(`Failed to load section ${index}`))
        if (!e.code) e.code = 'epub_section_load_failed'
        // Initial rendering must reject so Flutter can show its error page.
        if (!this.#view) throw e
        this.dispatchEvent(new CustomEvent('section-error', {
          detail: { index, error: e },
        }))
        // Later failures keep the current section intact and remain retryable.
        return false
      }
      await this.#display({ index, src, anchor, onLoad, select })
    }
  }
  async goTo(target) {
    if (this.#locked) return
    const resolved = await target
    if (this.#canGoToIndex(resolved.index)) return this.#goTo(resolved)
  }
  async #coverTurnPage(dir) {
    const { size, page, pages } = this
    if (!this.isCoverMode || !this.#coverReady || !size) return false
    const targetPage = page + dir
    if (targetPage < 1 || targetPage > pages - 2) return false

    this.#cancelActiveAnimation(true)
    this.#ignoreNativeScroll = true

    const fromDx = dir === 1 ? 0 : (this.#rtl ? size : -size)
    const toDx = dir === 1 ? (this.#rtl ? size : -size) : 0

    if (dir === 1) {
      this.#syncCoverPageOffset(page)
      this.#setCoverTransform(0)
      this.#container.scrollLeft = size * (this.#rtl ? -targetPage : targetPage)
    } else {
      this.#syncCoverPageOffset(targetPage)
      this.#setCoverTransform(fromDx)
    }

    const anim = animateCancellable(
      fromDx,
      toDx,
      230,
      easeOutCubic,
      x => this.#setCoverTransform(x),
    )
    this.#activeAnimation = anim
    try {
      await anim.promise
    } finally {
      if (this.#activeAnimation === anim) this.#activeAnimation = null
      this.#container.scrollLeft = size * (this.#rtl ? -targetPage : targetPage)
      this.#hideCoverLayer()
      this.#afterScroll('page')
      this.#ignoreNativeScroll = false
    }
    return true
  }
  #scrollPrev(distance) {
    if (!this.#view) return true
    if (this.scrolled) {
      if (this.start > 0) return this.#scrollTo(
        Math.max(0, this.start - (distance ?? this.size)), null, { animate: true })
      return true
    }
    if (this.atStart) return false
    // At first real page of chapter: switch directly to previous chapter without blank buffer flash
    if (this.page <= 1) return true
    if (this.isCoverMode && this.#coverReady) {
      return this.#coverTurnPage(-1).then(() => false)
    }
    const page = this.page - 1
    return this.#scrollToPage(page, 'page', { animate: true }).then(() => page <= 0)
  }
  #scrollNext(distance) {
    if (!this.#view) return true
    if (this.scrolled) {
      if (this.viewSize - this.end > 2) return this.#scrollTo(
        Math.min(this.viewSize, distance ? this.start + distance : this.end), null, { animate: true })
      return true
    }
    if (this.atEnd) return false
    // At last real page of chapter: switch directly to next chapter without blank buffer flash
    if (this.page >= this.pages - 2) return true
    if (this.isCoverMode && this.#coverReady) {
      return this.#coverTurnPage(1).then(() => false)
    }
    const page = this.page + 1
    const pages = this.pages
    return this.#scrollToPage(page, 'page', { animate: true }).then(() => page >= pages - 1)
  }
  get atStart() {
    return this.#adjacentIndex(-1) == null && this.page <= 1
  }
  get atEnd() {
    return this.#adjacentIndex(1) == null && this.page >= this.pages - 2
  }
  #adjacentIndex(dir) {
    for (let index = this.#index + dir; this.#canGoToIndex(index); index += dir)
      if (this.sections[index]?.linear !== 'no') return index
  }
  async #turnPage(dir, distance) {
    if (this.#locked) {
      if (this.#activeAnimation) {
        this.#cancelActiveAnimation(true)
      }
      this.#queuedTurnDir = dir
      return
    }
    this.#locked = true
    try {
      let currentDir = dir
      let currentDistance = distance
      while (currentDir !== 0) {
        const prev = currentDir === -1
        const shouldGo = await (prev ? this.#scrollPrev(currentDistance) : this.#scrollNext(currentDistance))
        if (shouldGo) {
          const nextIdx = this.#adjacentIndex(currentDir)
          if (nextIdx != null) {
            await this.#goTo({
              index: nextIdx,
              anchor: prev ? () => 1 : () => 0,
            })
          }
        }
        currentDir = this.#queuedTurnDir
        this.#queuedTurnDir = 0
        currentDistance = undefined
      }
    } finally {
      this.#locked = false
    }
  }
  prev(distance) {
    return this.#turnPage(-1, distance)
  }
  next(distance) {
    return this.#turnPage(1, distance)
  }
  prevSection() {
    return this.goTo({ index: this.#adjacentIndex(-1) })
  }
  nextSection() {
    return this.goTo({ index: this.#adjacentIndex(1) })
  }
  firstSection() {
    const index = this.sections.findIndex(section => section.linear !== 'no')
    return this.goTo({ index })
  }
  lastSection() {
    const index = this.sections.findLastIndex(section => section.linear !== 'no')
    return this.goTo({ index })
  }
  getContents() {
    if (this.#view) return [{
      index: this.#index,
      overlayer: this.#view.overlayer,
      doc: this.#view.document,
    }]
    return []
  }
  setStyles(styles) {
    this.#styles = styles
    this.#applyStylesToDoc(this.#view?.document, styles)
    if (this.#coverView?.document) {
      this.#applyStylesToDoc(this.#coverView.document, styles)
      this.#coverView.document.fonts?.ready?.then(() => this.#coverView?.expand())
    }

    this.#applyBackground()

    // needed because the resize observer doesn't work in Firefox
    this.#view?.document?.fonts?.ready?.then(() => this.#view.expand())
  }
  get writingMode() {
    return this.#view?.writingMode
  }
  destroy() {
    this.#cancelActiveAnimation(false)
    this.#destroyCoverView()
    if (this.#preloadTimer) {
      clearTimeout(this.#preloadTimer)
      this.#preloadTimer = null
    }
    for (const [cachedIndex] of this.#preloadedSrc.entries()) {
      this.sections?.[cachedIndex]?.unload?.()
    }
    this.#preloadedSrc.clear()
    this.#observer.unobserve(this)
    this.#view?.destroy()
    this.#view = null
    this.sections?.[this.#index]?.unload?.()
    this.#mediaQuery.removeEventListener('change', this.#mediaQueryListener)
    if (this.#pendingScrollFrame) {
      cancelAnimationFrame(this.#pendingScrollFrame)
      this.#pendingScrollFrame = null
    }
    this.#pendingRelocate = null
  }
}

customElements.define('foliate-paginator', Paginator)
