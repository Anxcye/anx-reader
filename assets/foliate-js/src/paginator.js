import { PageTurnController, shouldCommitCurl } from './page-curl.js'
import { flatTurnPlan } from './flat-turn.js'
import { sampleWallpaper, wallpaperFoldColor } from './turn-paper.js'
import { chapterPreviewPage, loadSectionInOrder } from './chapter-curl.js'

const wait = ms => new Promise(resolve => setTimeout(resolve, ms))

const lerp = (min, max, x) => x * (max - min) + min
const easeOutSine = x => Math.sin((x * Math.PI) / 2)
// const easeOutSine = x => 1 - (1 - x) * (1 - x);
const animate = (a, b, duration, ease, render) => new Promise(resolve => {
  let start
  let done = false
  const finish = () => {
    if (done) return
    done = true
    clearTimeout(watchdog)
    render(b)
    resolve()
  }
  // requestAnimationFrame may never fire in a hidden WebView; without this
  // fallback the animation hangs forever and wedges the whole paginator.
  const watchdog = setTimeout(finish, duration + 800)
  const step = now => {
    if (done) return
    start ??= now
    const fraction = Math.min(1, (now - start) / duration)
    render(lerp(a, b, ease(fraction)))
    if (fraction < 1) requestAnimationFrame(step)
    else finish()
  }
  requestAnimationFrame(step)
})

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
  #destroyed = false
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
  constructor({ container, onExpand, preview = false }) {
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
    this.#iframe.setAttribute('sandbox', preview ? 'allow-same-origin' : 'allow-same-origin allow-scripts')
    this.#iframe.setAttribute('scrolling', 'no')
  }
  get element() {
    return this.#element
  }
  get document() {
    return this.#iframe.contentDocument
  }
  get iframe() {
    return this.#iframe
  }
  get layout() {
    return this.#layout
  }
  async load(src, afterLoad, beforeRender, signal) {
    if (typeof src !== 'string') throw new Error(`${src} is not string`)
    return new Promise((resolve, reject) => {
      const cleanup = () => {
        this.#iframe.removeEventListener('load', loaded)
        signal?.removeEventListener('abort', aborted)
      }
      const aborted = () => {
        cleanup()
        reject(new Error('Section load cancelled'))
      }
      const loaded = () => {
        cleanup()
        try {
          const doc = this.document
          if (!doc?.body || this.#destroyed) throw new Error('Section document unavailable')
          afterLoad?.(doc)

          // Firefox needs a visible frame for computed style.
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

          doc.fonts.ready.then(() => {
            if (!this.#destroyed && this.document === doc) this.expand()
          })
          resolve()
        } catch (error) {
          reject(error)
        }
      }
      if (signal?.aborted) return aborted()
      signal?.addEventListener('abort', aborted, { once: true })
      this.#iframe.addEventListener('load', loaded, { once: true })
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
    const { width, height, margin, columnWidth } = this.#layout
    const vertical = this.#vertical
    const doc = this.document
    for (const el of doc.body.querySelectorAll('img, svg, video')) {
      // preserve max size if they are already set
      const { maxHeight, maxWidth, width: imageWidth, height: imageHeight } =
        doc.defaultView.getComputedStyle(el)
      // Cap max-width to the column width to prevent images from overflowing
      // into the next page when the EPUB embeds a large inline max-width value.
      const effectiveMaxWidth = vertical
        ? `${width - margin * 2}px`
        : columnWidth
          ? `${columnWidth}px`
          : (maxWidth !== 'none' && maxWidth !== '0px' ? maxWidth : '100%')
      const sizeStyles = this.#column ? {
        'max-height': vertical
          ? (maxHeight !== 'none' && maxHeight !== '0px' ? maxHeight : '100%')
          : `${height - margin * 2}px`,
        'max-width': effectiveMaxWidth,
      } : {
        // Scrolled layout uses a size threshold, not the actual content width.
        [vertical ? 'max-height' : 'max-width']: '100%',
      }
      setStylesImportant(el, {
        ...sizeStyles,
        'object-fit': 'contain',
        'page-break-inside': 'avoid',
        'break-inside': 'avoid',
        'box-sizing': 'border-box',
      })
      if (!this.#column) {
        const inlineSize = vertical ? 'height' : 'width'
        const originalSize = parseFloat(vertical ? imageHeight : imageWidth)
        const constrainedSize = parseFloat(doc.defaultView.getComputedStyle(el)[inlineSize])
        if (constrainedSize < originalSize) {
          // Only reset the other dimension when shrinking, preserving inline images.
          setStylesImportant(el, { [vertical ? 'width' : 'height']: 'auto' })
        }
      }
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
    this.#destroyed = true
    this.#observer.disconnect()
  }
}

// NOTE: everything here assumes the so-called "negative scroll type" for RTL
export class Paginator extends HTMLElement {
  static observedAttributes = [
    'flow', 'gap', 'top-margin', 'bottom-margin', 'background-color',
    'max-inline-size', 'max-block-size', 'max-column-count', 'column-threshold', 'bgimg-url',
    'bgimg-blur', 'bgimg-opacity', 'bgimg-fit', 'page-turn-mode',
  ]
  #root = this.attachShadow({ mode: 'open' })
  #observer = new ResizeObserver(() => this.render())
  #top
  #background
  #container
  // #header
  // #footer
  #view
  #vertical = false
  #rtl = false
  #margin = 0
  #index = -1
  #anchor = 0 // anchor view to a fraction (0-1), Range, or Element
  #justAnchored = false
  #locked = false // while true, prevent any further navigation
  #styles
  #styleMap = new WeakMap()
  #mediaQuery = matchMedia('(prefers-color-scheme: dark)')
  #mediaQueryListener
  #ignoreNativeScroll = false
  #pendingScrollFrame = null
  #scrollEndTimer = null
  #touchState
  #touchScrolled
  #queuedSwipe
  #swipeFrame
  #loadingNext = false
  #loadingPrev = false
  #pendingRelocate = null
  #isSnapping = false
  #pageTurnMode = 'native'
  #curlLayer
  #turnController
  #pageTurn
  #turnTimer
  #turnChapterReady = false
  #turnDocumentObserver
  #silentTurnOffset
  #wallpaperSample
  #chapterPreviewLayer
  #chapterPreviews = new Map()
  #chapterPreviewTimer
  #sectionLoads = new Map()
  #chapterCommit
  #installingViews = 0
  constructor() {
    super()
    this.#root.innerHTML = `<style>
        :host {
            display: block;
            container-type: size;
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
            // --_gap: 7%;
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
            &.vertical {
                --_max-column-count-spread: var(--_max-column-count-portrait);
                --_max-width: var(--_max-block-size);
                --_max-height: calc(var(--_max-inline-size) * var(--_max-column-count-spread));
            }
            @container (orientation: portrait) {
                & {
                    --_max-column-count-spread: var(--_max-column-count-portrait);
                }
                &.vertical {
                    --_max-column-count-spread: var(--_max-column-count);
                }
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
        #chapter-preview, #curl-layer {
            position: absolute;
            inset: 0;
            z-index: 2;
            overflow: hidden;
            visibility: hidden;
            pointer-events: none;
        }
        #chapter-preview { z-index: 1; }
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
        :is(#header, #footer) > * {
            display: flex;
            align-items: center;
            min-width: 0;
        }
        :is(#header, #footer) > * > * {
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
            <div id="container"></div>
            <div id="chapter-preview" aria-hidden="true"></div>
            <div id="curl-layer" aria-hidden="true"></div>
        </div>
        `

    this.#top = this.#root.getElementById('top')
    this.#background = this.#root.getElementById('background')
    this.#container = this.#root.getElementById('container')
    this.#curlLayer = this.#root.getElementById('curl-layer')
    this.#chapterPreviewLayer = this.#root.getElementById('chapter-preview')
    // this.#header = this.#root.getElementById('header')
    // this.#footer = this.#root.getElementById('footer')

    this.#observer.observe(this.#container)
    this.#container.addEventListener('scroll', () => {
      const silent = this.#silentTurnOffset
      this.#silentTurnOffset = undefined
      if (this.#pageTurn || (silent != null && this.scrollProp === 'scrollLeft'
        && Math.abs(silent - this.#container.scrollLeft) < 1)) return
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
    const attachTouch = target => {
      target.addEventListener('touchstart', this.#onTouchStart.bind(this), opts)
      target.addEventListener('touchmove', this.#onTouchMove.bind(this), opts)
      target.addEventListener('touchend', this.#onTouchEnd.bind(this), opts)
      target.addEventListener('touchcancel', this.#onTouchCancel.bind(this), opts)
    }
    attachTouch(this)
    this.addEventListener('load', ({ detail: { doc } }) => {
      attachTouch(doc)
    })

    this.#mediaQueryListener = () => {
      if (!this.#view) return
      this.#applyBackground()
      this.#refreshPageTurn()
    }
    this.#mediaQuery.addEventListener('change', this.#mediaQueryListener)
  }
  attributeChangedCallback(name, oldValue, value) {
    switch (name) {
      case 'page-turn-mode':
        if (oldValue === value) break
        this.#clearSwipeQueue()
        if (this.#touchState?.layerGesture) this.#touchState = null
        this.#invalidateChapterPreviews()
        this.#pageTurnMode = value ?? 'native'
        this.#updateScrollOverflow()
        if (this.#pageTurnMode !== 'curl') this.#turnController?.setFoldWallpaper(null)
        this.#refreshPageTurn()
        break
      case 'flow':
        this.render()
        break
      case 'background-color':
        this.#top.style.setProperty('--_' + name, value)
        if (oldValue !== value) this.#syncFoldPaper()
        break
      case 'top-margin':
      case 'max-block-size':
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
        if (this.#background) {
          this.#applyBackground()
          if (oldValue !== value) this.#syncFoldPaper()
        }
        break
    }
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
  #paperColor() {
    const color = getComputedStyle(this.#top).backgroundColor
    return color === 'rgba(0, 0, 0, 0)' ? (this.#mediaQuery.matches ? '#202020' : '#fff') : color
  }
  #syncFoldPaper() {
    if (this.#pageTurnMode !== 'curl' || !this.#turnController) return
    const paper = this.#paperColor()
    const url = this.getAttribute('bgimg-url')
    const opacity = parseFloat(this.getAttribute('bgimg-opacity') ?? '1')
    const image = this.#background.style.backgroundImage
    if (!url || url === 'none' || !(opacity > 0) || !image || image === 'none') {
      this.#turnController.setFoldPaper(paper)
      this.#turnController.setFoldWallpaper(null)
      return
    }
    this.#turnController.setFoldWallpaper(this.#background)
    if (this.#wallpaperSample?.url !== url) {
      const sample = this.#wallpaperSample = { url, color: null }
      sampleWallpaper(url, this.ownerDocument).then(color => {
        if (this.#wallpaperSample !== sample) return
        sample.color = color
        if (this.isConnected) this.#syncFoldPaper()
      })
    }
    this.#turnController.setFoldPaper(wallpaperFoldColor(
      paper, this.#mediaQuery.matches, this.#wallpaperSample.color, opacity))
  }
  #createView() {
    this.#invalidateChapterPreviews()
    this.#turnChapterReady = false
    this.#refreshPageTurn()
    if (this.#view) {
      this.#view.destroy()
      this.#container.removeChild(this.#view.element)
    }
    let active = false
    const view = new View({
      container: this,
      onExpand: () => {
        if (!active || view !== this.#view) return
        this.#refreshPageTurn()
        return this.scrollToAnchor(this.#anchor)
      },
    })
    this.#view = view
    this.#container.append(view.element)
    return { view, activate: () => { active = true } }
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
    this.#updateScrollOverflow()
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

    return { height, width, margin, gap, columnWidth, columns: divisor, topMargin, bottomMargin }
  }
  render() {
    if (!this.#view) return
    this.#clearSwipeQueue()
    if (this.#touchState?.layerGesture) this.#touchState = null
    this.#invalidateChapterPreviews()
    this.#refreshPageTurn()
    this.#view.render(this.#beforeRender({
      vertical: this.#vertical,
      rtl: this.#rtl,
    }))
    this.scrollToAnchor(this.#anchor)
  }
  #usesPageLayers() {
    const mode = this.#pageTurnMode
    return (mode === 'slide' || mode === 'cover' || mode === 'curl')
      && !this.scrolled && !this.#vertical && !this.#rtl && this.bookDir !== 'rtl'
  }
  #canLayerTurn() {
    return this.#turnChapterReady && this.#usesPageLayers()
  }
  #updateScrollOverflow() {
    // The wide track is still needed for pagination and programmatic
    // placement, but it is not a native pan surface for our horizontal
    // animations. Hidden overflow remains programmatically scrollable.
    const { scrolled } = this
    this.#container.style.overflowX = !scrolled && (this.#vertical || this.#usesPageLayers())
      ? 'hidden' : 'auto'
    this.#container.style.overflowY = scrolled || this.#vertical ? 'auto' : 'hidden'
  }
  #turnBusy() {
    return this.#pageTurn || this.#locked || this.#isSnapping || this.#ignoreNativeScroll
  }
  #clearSwipeQueue() {
    this.#queuedSwipe = null
    if (this.#swipeFrame != null) cancelAnimationFrame(this.#swipeFrame)
    this.#swipeFrame = null
  }
  #queueSwipe(direction) {
    // Keep at most the latest completed gesture. Do not build up page turns
    // after a chapter load, on app resume, or after the user changes mode.
    this.#queuedSwipe = { direction, expires: performance.now() + 900 }
    this.#drainSwipeQueue()
  }
  #drainSwipeQueue() {
    if (!this.#queuedSwipe || this.#swipeFrame != null
      || this.#turnBusy() || this.#touchState) return
    this.#swipeFrame = requestAnimationFrame(() => {
      this.#swipeFrame = null
      const queued = this.#queuedSwipe
      if (!queued || this.#turnBusy() || this.#touchState) return
      const now = performance.now()
      if (!this.#canLayerTurn() || queued.expires < now
        || this.#view?.document?.getSelection()?.toString()
        || (queued.direction < 0 ? this.atStart : this.atEnd)) {
        this.#queuedSwipe = null
        return
      }
      // A chapter commit replaces the iframe and invalidates its snapshot.
      // Give the next page layer a short window to warm rather than falling
      // straight back to an animated movement of the live wide track.
      queued.layerWaitUntil ??= now + 240
      if (!this.#turnController?.ready && now < queued.layerWaitUntil) {
        this.#drainSwipeQueue()
        return
      }
      this.#queuedSwipe = null
      void this.#turnPage(queued.direction)
        .catch(error => console.warn('deferred page turn failed:', error))
        .finally(() => this.#drainSwipeQueue())
    })
  }
  #refreshPageTurn() {
    clearTimeout(this.#turnTimer)
    this.#cancelPageTurn()
    this.#turnController?.invalidate()
    this.#turnDocumentObserver?.disconnect()
    if (!this.#canLayerTurn()) return
    this.#scheduleChapterPreviews()

    const view = this.#view
    const doc = view.document
    if (!doc?.body) return
    // Coalesce font, image and resize notifications while the live view reflows.
    this.#turnTimer = setTimeout(() => {
      this.#turnController ??= new PageTurnController(this.#curlLayer, () => this.#refreshPageTurn())
      try {
        this.#turnController.prepare({ doc, iframe: view.iframe, overlay: view.overlayer?.element,
          mode: this.#pageTurnMode, viewportWidth: this.#container.clientWidth,
          background: this.#background, paper: this.#paperColor() })
        this.#syncFoldPaper()
      } catch {
        this.#turnController.invalidate()
      }
    }, 64)
    this.#turnDocumentObserver ??= new MutationObserver(records => {
      if (records.some(record => record.type !== 'attributes'
        || record.oldValue !== record.target.getAttribute(record.attributeName))) this.#refreshPageTurn()
    })
    this.#turnDocumentObserver.observe(doc.documentElement, {
      attributes: true, attributeOldValue: true, characterData: true, childList: true, subtree: true,
    })
  }
  #setTurnOffset(offset) {
    if (Math.abs(this.#container.scrollLeft - offset) < 0.5) return
    this.#container.scrollLeft = offset
    this.#silentTurnOffset = this.#container.scrollLeft
  }
  get #spreadCurl() {
    return this.#pageTurnMode === 'curl' && this.#view?.layout.columns === 2
  }
  #beginPageTurn(direction, bottom, distance = 0, lift = 0) {
    if (!this.#canLayerTurn() || !this.#turnController || this.#pageTurn
      || this.#locked || this.#isSnapping || this.#ignoreNativeScroll) return
    const { page, pages, size } = this
    const next = page + direction
    // The gutters aren't content pages. Use the prepared adjacent page at a
    // chapter boundary; it goes under a forward turn or on top in reverse.
    if (page < 1 || page >= pages - 1) return
    const crossing = next < 1 || next >= pages - 1
    const preview = crossing ? this.#chapterPreviews.get(direction) : null
    if (crossing && (!preview?.ready || !this.#isCurrentChapterPreview(preview))) {
      this.#scheduleChapterPreviews()
      return
    }

    const original = this.#container.scrollLeft
    if (Math.abs(original - page * size) > 2) return
    const target = next * size
    const viewport = this.#container.getBoundingClientRect()
    const mode = this.#pageTurnMode
    const reverse = direction < 0
    const plan = mode === 'curl' ? null : flatTurnPlan(mode, direction, crossing)
    const spread = this.#spreadCurl
    // A spread always lifts the current outer leaf. Both adjacent chapters
    // go underneath it, even when we turn the left leaf going backwards.
    // Single-page Curl and Cover in reverse begin with the previous sheet. The flat
    // slide uses the same contiguous snapshot for two pages within a chapter.
    const first = plan?.first ?? (reverse && !spread ? -1 : 0)
    const offset = this.#view.iframe.getBoundingClientRect().left - viewport.left - first * size
    if (!this.#turnController.begin({
      mode, width: size, height: viewport.height, offset, direction, bottom,
      dark: this.#mediaQuery.matches, frontPage: plan || (reverse && !spread) ? preview?.surface : undefined, plan, spread,
    })) return

    cancelAnimationFrame(this.#pendingScrollFrame)
    this.#pendingScrollFrame = null
    const turn = { direction, bottom, width: spread ? size / 2 : size, original, target, preview }
    this.#pageTurn = turn
    this.#turnController.paintNow(distance, lift)
    if (preview) {
      preview.surface.style.visibility = 'visible'
      this.#chapterPreviewLayer.style.visibility = 'visible'
    } else if (spread || plan?.switchUnderlay || (!plan && !reverse)) {
      // Same-chapter forward Cover exposes a stationary next page just like
      // Curl. This one silent change is hidden by the outgoing snapshot and
      // does not commit a reading position.
      this.#setTurnOffset(target)
    }
    return turn
  }
  #cancelPageTurn() {
    if (!this.#pageTurn) return
    if (this.#pageTurn.preview) this.#hideChapterPreview(this.#pageTurn.preview)
    else this.#setTurnOffset(this.#pageTurn.original)
    this.#turnController.end()
    this.#pageTurn = null
  }
  async #finishPageTurn(turn, commit) {
    try {
      if (turn !== this.#pageTurn) return
      // The settle animation runs on rAF; if it stalls or fails, still release
      // the turn state so later page turns are not blocked forever.
      const finished = await Promise.race([
        this.#turnController.settle(commit).catch(() => false),
        wait(commit ? 1800 : 1300).then(() => false),
      ])
      if (turn !== this.#pageTurn) return
      this.#pageTurn = null
      if (turn.preview) {
        this.#turnController.end()
        if (finished && commit) return await this.#commitChapterTurn(turn.preview)
        this.#hideChapterPreview(turn.preview)
        return
      }
      this.#setTurnOffset(finished && commit ? turn.target : turn.original)
      this.#turnController.end()
      if (finished && commit) this.#afterScroll('page')
    } finally {
      this.#drainSwipeQueue()
    }
  }
  refreshChapterPreviews() {
    this.#invalidateChapterPreviews()
    this.#cancelPageTurn()
    this.#scheduleChapterPreviews()
  }
  #scheduleChapterPreviews() {
    if (!this.#canLayerTurn() || this.#chapterPreviewTimer
        || typeof globalThis.AbortController !== 'function') return
    this.#chapterPreviewTimer = setTimeout(() => {
      this.#chapterPreviewTimer = null
      if (!this.#canLayerTurn() || this.#locked || this.#pageTurn || this.#isSnapping) return
      const { page, pages } = this
      // Only load adjacent chapters near their boundary. A short chapter can
      // be near both boundaries; at most two transient views are kept.
      for (const direction of [-1, 1]) {
        const close = direction < 0 ? page <= 2 : page >= pages - 3
        const previous = this.#chapterPreviews.get(direction)
        if (previous && (!close || !this.#isCurrentChapterPreview(previous))) {
          this.#retireChapterPreview(previous)
        }
        if (close && !this.#chapterPreviews.has(direction)
            && this.#adjacentIndex(direction) != null) {
          void this.#prepareChapterPreview(direction)
        }
      }
    }, 70)
  }
  #isCurrentChapterPreview(preview) {
    return !preview.disposed && this.#canLayerTurn() && preview.origin === this.#view
      && preview.originIndex === this.#index && preview.layout === this.#view?.layout
      && this.#chapterPreviews.get(preview.direction) === preview
  }
  #hideChapterPreview(preview) {
    preview.surface.style.visibility = 'hidden'
    this.#chapterPreviewLayer.style.visibility = 'hidden'
  }
  #releaseChapterPreviewSource(preview) {
    if (preview.ownsSource) {
      preview.ownsSource = false
      preview.section.unload?.()
    }
  }
  #retireChapterPreview(preview) {
    if (preview.disposed) return
    preview.disposed = true
    if (this.#chapterPreviews.get(preview.direction) === preview) {
      this.#chapterPreviews.delete(preview.direction)
    }
    if (preview.surface.style.visibility === 'visible') this.#hideChapterPreview(preview)
    preview.controller.abort()
    preview.view?.destroy()
    preview.surface.remove()
    this.#releaseChapterPreviewSource(preview)
  }
  #invalidateChapterPreviews(force = false) {
    clearTimeout(this.#chapterPreviewTimer)
    this.#chapterPreviewTimer = null
    const transition = this.#chapterCommit
    if (transition && !transition.committed) transition.controller.abort()
    for (const preview of this.#chapterPreviews.values()) {
      // Commit can synchronously trigger a style update before the new
      // chapter positions itself; keep its curtain until that update ends.
      if (force || !transition?.committed || transition.preview !== preview) {
        this.#retireChapterPreview(preview)
      }
    }
  }
  #applyStylesToDocument(doc) {
    const $$styles = this.#styleMap.get(doc)
    if (!$$styles) return
    const [$before, $after] = $$styles
    if (Array.isArray(this.#styles)) {
      const [before, after] = this.#styles
      $before.textContent = before
      $after.textContent = after
    } else $after.textContent = this.#styles ?? ''
  }
  #installStyleElements(doc) {
    if (!doc.head) return
    const before = doc.createElement('style')
    const after = doc.createElement('style')
    doc.head.prepend(before)
    doc.head.append(after)
    this.#styleMap.set(doc, [before, after])
    this.#applyStylesToDocument(doc)
  }
  async #prepareChapterPreview(direction) {
    const index = this.#adjacentIndex(direction)
    const origin = this.#view
    const layout = origin?.layout
    if (!layout || index == null || !Number.isFinite(layout.width) || layout.width <= 0) return
    const section = this.sections[index]
    const controller = new AbortController()
    const surface = document.createElement('div')
    Object.assign(surface.style, {
      position: 'absolute', inset: '0', overflow: 'hidden', visibility: 'hidden',
      backgroundColor: getComputedStyle(this.#top).backgroundColor,
    })
    if (this.#pageTurnMode !== 'curl') surface.style.willChange = 'transform'
    surface.dataset.chapterIndex = index
    surface.dataset.chapterDirection = direction
    const preview = { index, origin, originIndex: this.#index, layout, direction,
      section, controller, surface, ready: false, ownsSource: false }
    this.#chapterPreviews.set(direction, preview)
    const timeout = setTimeout(() => this.#retireChapterPreview(preview), 4000)
    try {
      const src = await loadSectionInOrder(this.#sectionLoads, section)
      if (typeof src !== 'string') throw new Error('No source for adjacent section')
      preview.src = src
      preview.ownsSource = true
      if (!this.#isCurrentChapterPreview(preview)) {
        this.#retireChapterPreview(preview)
        this.#releaseChapterPreviewSource(preview)
        return
      }
      const backplate = this.#background.cloneNode(false)
      backplate.removeAttribute('id')
      Object.assign(backplate.style, { position: 'absolute', inset: '0' })
      surface.append(backplate)
      const view = preview.view = new View({ container: this, onExpand: () => {}, preview: true })
      view.element.style.contentVisibility = 'visible'
      surface.append(view.element)
      this.#chapterPreviewLayer.append(surface)
      await view.load(src, doc => {
        this.#installStyleElements(doc)
        // Apply presentation-only transforms to the sandboxed document, not
        // the reader's live load/selection/annotation path.
        this.dispatchEvent(new CustomEvent('prepare-chapter-curl', { detail: { doc } }))
      }, ({ vertical, rtl }) => {
        if (vertical || rtl) throw new Error('Adjacent section requires a different reading direction')
        return layout
      }, controller.signal)
      const doc = view.document
      // Lazy images must be ready even for a preview of the last page.
      for (const img of doc.images) img.loading = 'eager'
      await Promise.all([doc.fonts?.ready, ...Array.from(doc.images, img => img.decode?.().catch(() => {}))])
      if (!this.#isCurrentChapterPreview(preview)) return
      view.expand()
      const page = chapterPreviewPage(layout.width, view.iframe.getBoundingClientRect().width, direction)
      if (page == null) throw new Error('Adjacent section has no content pages')
      view.element.style.transform = `translate3d(${-page * layout.width}px, 0, 0)`
      preview.ready = true
      surface.dataset.ready = 'true'
    } catch {
      this.#retireChapterPreview(preview)
    } finally {
      clearTimeout(timeout)
    }
  }
  async #commitChapterTurn(preview) {
    if (!this.#isCurrentChapterPreview(preview)) {
      this.#hideChapterPreview(preview)
      return
    }
    const oldView = this.#view
    const oldIndex = this.#index
    const controller = new AbortController()
    const transition = this.#chapterCommit = { controller, preview, committed: false }
    this.#locked = true
    let candidate
    let activateResize = false
    const timeout = setTimeout(() => controller.abort(), 4500)
    try {
      candidate = new View({
        container: this,
        onExpand: () => {
          if (!activateResize || this.#view !== candidate) return
          this.#refreshPageTurn()
          const anchor = this.#anchor
          const visible = this.#getVisibleRange()
          // An initial ResizeObserver notification may leave pagination
          // unchanged. Do not publish another relocation or reinterpret
          // a blank fragment's collapsed body range as page one.
          if (visible?.startContainer === anchor?.startContainer
              && visible?.startOffset === anchor?.startOffset
              && visible?.endContainer === anchor?.endContainer
              && visible?.endOffset === anchor?.endOffset
              && visible && anchor?.startContainer) return
          return this.scrollToAnchor(anchor)
        },
      })
      // An actual interactive View is loaded only after commit. Keep the
      // original View alive and the preview painted until that load succeeds.
      Object.assign(candidate.element.style, {
        position: 'absolute', left: '0', top: '0', visibility: 'hidden', contentVisibility: 'visible',
      })
      this.#container.append(candidate.element)
      await candidate.load(preview.src, doc => this.#installStyleElements(doc), ({ vertical, rtl }) => {
        if (vertical || rtl) throw new Error('Adjacent section requires a different reading direction')
        return preview.layout
      }, controller.signal)
      if (controller.signal.aborted || !this.#isCurrentChapterPreview(preview)) return

      transition.committed = true
      preview.ownsSource = false // The now-live section owns the same Blob reference.
      this.#view = candidate
      this.#index = preview.index
      this.#turnChapterReady = false
      oldView.destroy()
      oldView.element.remove()
      this.sections[oldIndex]?.unload?.()
      Object.assign(candidate.element.style, {
        position: 'relative', left: '', top: '', visibility: '', contentVisibility: 'auto',
      })
      this.dispatchEvent(new CustomEvent('load', { detail: { doc: candidate.document, index: this.#index } }))
      candidate.render(this.#beforeRender({ vertical: false, rtl: false }))
      this.dispatchEvent(new CustomEvent('create-overlayer', {
        detail: {
          doc: candidate.document, index: this.#index,
          attach: overlayer => candidate.overlayer = overlayer,
        },
      }))
      // Commit a single normal relocation after the new document is live.
      this.#justAnchored = true
      await this.#scrollToPage(preview.direction < 0 ? this.pages - 2 : 1, 'page')
      activateResize = true
      this.#turnChapterReady = true
      this.#refreshPageTurn()
    } catch (error) {
      if (!controller.signal.aborted) console.warn('chapter curl could not commit:', error)
    } finally {
      clearTimeout(timeout)
      if (!transition.committed) {
        candidate?.destroy()
        candidate?.element.remove()
      }
      this.#retireChapterPreview(preview)
      this.#chapterCommit = null
      this.#locked = false
      this.#scheduleChapterPreviews()
      this.#drainSwipeQueue()
    }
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
  snap(vx, vy, touchState) {
    if (this.#isSnapping) return
    
    const state = touchState ?? this.#touchState
    const velocity = this.#vertical ? vy : state?.manualDrag && this.#rtl ? -vx : vx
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
    
    // Calculate current position and target page
    const currentOffset = Math.abs(currentScrollPos)
    const currentPage = Math.round(currentOffset / size)
    
    // Determine target page based on velocity
    const velocityThreshold = 0.3  // Higher threshold to reduce accidental triggers
    let targetPage = currentPage
    if (Math.abs(velocity) > velocityThreshold) {
      targetPage += velocity > 0 ? 1 : -1
    }
    
    // Single page limit (keep existing feature)
    const originPage = state?.startPage ?? currentPage
    if (!this.scrolled) {
      const delta = targetPage - originPage
      if (delta > 1) targetPage = originPage + 1
      else if (delta < -1) targetPage = originPage - 1
    }
    
    // Boundary limits
    targetPage = Math.max(0, Math.min(pages - 1, targetPage))
    if (this.#canLayerTurn()) {
      if (targetPage <= 0 && this.#adjacentIndex(-1) == null) targetPage = 1
      if (targetPage >= pages - 1 && this.#adjacentIndex(1) == null) targetPage = pages - 2
    }

    // Calculate animation duration based on distance
    const targetOffset = targetPage * size
    const distance = Math.abs(targetOffset - currentOffset)
    const duration = Math.max(200, Math.min(300, 250 * (distance / (size || 1))))

    const pageArg = this.#rtl && !state?.manualDrag ? -targetPage : targetPage
    this.#isSnapping = true
    
    const transitionGutter = this.#canLayerTurn()
      && (targetPage <= 0 || targetPage >= pages - 1)
    return this.#scrollToPage(pageArg, transitionGutter ? 'turn-gutter' : 'snap',
      { animate: true, duration })
      .then(() => {
        // Handle chapter boundaries (keep existing feature)
        const dir = targetPage <= 0 ? -1 : targetPage >= pages - 1 ? 1 : null
        const index = dir ? this.#adjacentIndex(dir) : null
        if (index != null) return this.#goTo({
          index,
          anchor: dir < 0 ? () => 1 : () => 0,
        }).then(ok => {
          if (!ok && this.#canLayerTurn()) {
            return this.#scrollToPage(originPage, 'anchor')
          }
        })
      })
      .finally(() => {
        this.#isSnapping = false
        this.#scheduleChapterPreviews()
        // Restore overflow after snap is complete
        element.style[overflowProp] = prevOverflow
      })
  }
  #onTouchStart(e) {
    const layerGesture = this.#usesPageLayers()
    if (layerGesture && e.touches.length > 1) {
      this.#clearSwipeQueue()
      if (this.#touchState) {
        this.#touchState.pinched = true
        if (this.#touchState.pageTurn === this.#pageTurn) this.#cancelPageTurn()
      }
      return
    }
    if (this.#pageTurn && !layerGesture) return
    const touch = e.changedTouches[0]
    if (!touch || !e.touches[0]) return
    const scrollProp = this.scrollProp
    this.#touchState = {
      layerGesture, touchId: touch.identifier,
      x: touch.screenX, y: touch.screenY,
      t: e.timeStamp,
      vx: 0, vy: 0,
      pinched: false,
      direction: 'none',
      startTouch: {
        x: e.touches[0].screenX,
        y: e.touches[0].screenY,
        clientY: e.touches[0].clientY,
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
    if (!state) return
    if (window.getSelection()?.toString() ||
        e.target.ownerDocument?.getSelection()?.toString()) {
      if (state.layerGesture) {
        state.selecting = true
        this.#clearSwipeQueue()
      }
      return
    }
    const touch = state.layerGesture
      ? Array.from(e.changedTouches).find(item => item.identifier === state.touchId)
      : e.changedTouches[0]
    if (!touch) return

    const deltaX = touch.screenX - state.startTouch.x
    const deltaY = touch.screenY - state.startTouch.y

    const absDeltaX = Math.abs(deltaX);
    const absDeltaY = Math.abs(deltaY);

    state.delta.x = deltaX
    state.delta.y = deltaY



    const threshold = 5

    const notHorizontal = state.direction === 'horizontal' && absDeltaY > absDeltaX;
    const notVertical = state.direction === 'vertical' && absDeltaX > absDeltaY;

    if (state.direction !== 'none' || (notHorizontal && notVertical)) {
      if (absDeltaX < threshold && absDeltaY < threshold) return;
    }

    if ((absDeltaX > threshold || absDeltaY > threshold) && state.direction === 'none') {
      if (absDeltaX > absDeltaY) {
        state.direction = 'horizontal'
      } else {
        state.direction = 'vertical'
        if (this.scrollProp === 'scrollLeft' && state.lockedOffset == null)
          state.lockedOffset = state.startScroll ?? this.#container.scrollLeft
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

    if (this.scrolled) return

    if (state.pageTurn) {
      e.preventDefault()
      if (state.pageTurn === this.#pageTurn) this.#turnController.update(
        -deltaX * state.pageTurn.direction, deltaY * (state.pageTurn.bottom ? -1 : 1))
      return
    }
    if (state.layerGesture && horizontalDrag && horizontalAxis) {
      if (state.selecting) return
      // Own the drag even if a previous turn is settling, a preview is
      // being prepared, or the controller cannot start this frame.
      if (e.cancelable) e.preventDefault()
      if (!this.#canLayerTurn() || this.#turnBusy()) return
      const selection = this.#view.document.getSelection()
      if (selection && !selection.isCollapsed) return
      const direction = deltaX < 0 ? 1 : -1
      if (direction < 0 ? this.atStart : this.atEnd) return
      let bottom = true
      if (this.#pageTurnMode === 'curl') {
        const viewport = this.#container.getBoundingClientRect()
        const frameTop = e.currentTarget === this.#view.document
          ? this.#view.iframe.getBoundingClientRect().top : 0
        const y = frameTop + state.startTouch.clientY - viewport.top
        bottom = y >= viewport.height / 2
      }
      try {
        state.pageTurn = this.#beginPageTurn(direction, bottom,
          absDeltaX, deltaY * (bottom ? -1 : 1))
      } catch (error) {
        console.warn('page transition failed to start:', error)
        if (this.#pageTurn) this.#cancelPageTurn()
        else this.#turnController?.end()
        state.pageTurn = null
      }
      return
    }

    if (verticalDrag && horizontalAxis) {
      e.preventDefault()
      // Lock horizontal position during vertical drag (direction locking)
      if (state.lockedOffset == null)
        state.lockedOffset = state.startScroll ?? this.#container.scrollLeft
      this.#container.scrollLeft = state.lockedOffset
      return
    }

    if (verticalDrag && verticalAxis) {
      this.#touchScrolled = true
      return
    }

    if (horizontalDrag && horizontalAxis) {
      this.#touchScrolled = true
      if (!this.hasAttribute('animated') && e.cancelable) {
        // Native momentum can overwrite an instant snap after touchend. Own
        // just this horizontal drag so releasing it lands on the chosen page.
        e.preventDefault()
        state.manualDrag = true
        const { size } = this
        const start = state.startScroll
        const displacement = Math.max(-size, Math.min(size, deltaX))
        this.#container.scrollLeft = start - displacement
      }
    }
  }
  #onTouchCancel(e) {
    const state = this.#touchState
    if (!state?.layerGesture && !state?.manualDrag) return
    if (state.layerGesture && !Array.from(e.changedTouches)
      .some(touch => touch.identifier === state.touchId)) return
    if (state.pageTurn && state.pageTurn === this.#pageTurn) this.#cancelPageTurn()
    this.#touchState = null
    this.#touchScrolled = false
    if (state.layerGesture) this.#clearSwipeQueue()
    if (state.manualDrag) this.#scrollTo(state.startScroll, 'anchor')
  }
  #onTouchEnd(e) {
    const state = this.#touchState
    if (!state) return
    const touch = state.layerGesture
      ? Array.from(e.changedTouches).find(item => item.identifier === state.touchId)
      : e.changedTouches[0]
    if (!touch) return
    this.dispatchEvent(new CustomEvent('doctouchend', {
      detail: { touch, touchState: state },
      bubbles: true,
      composed: true
    }))

    this.#touchScrolled = false
    if (state.layerGesture) {
      this.#touchState = null
      const turn = state.pageTurn
      if (state.pinched || state.selecting || e.touches.length
        || this.#view?.document?.getSelection()?.toString()) {
        if (turn && turn === this.#pageTurn) this.#cancelPageTurn()
        this.#clearSwipeQueue()
        return
      }
      if (turn && this.#pageTurn === turn) {
        const distance = (state.startTouch.x - touch.screenX) * turn.direction
        const lift = (touch.screenY - state.startTouch.y) * (turn.bottom ? -1 : 1)
        const velocity = e.timeStamp - state.t < 90 ? state.vx * turn.direction : 0
        this.#turnController.paintNow(distance, lift)
        void this.#finishPageTurn(turn, shouldCommitCurl(distance, turn.width, velocity))
      } else if (!turn && state.direction === 'horizontal') {
        const deltaX = state.startTouch.x - touch.screenX
        const direction = deltaX < 0 ? -1 : 1
        const velocity = e.timeStamp - state.t < 90 ? state.vx * direction : 0
        if (shouldCommitCurl(Math.abs(deltaX), this.#spreadCurl ? this.size / 2 : this.size, velocity))
          this.#queueSwipe(direction)
      }
      this.#drainSwipeQueue()
      return
    }
    if (this.scrolled) {
      this.#touchState = null
      this.#touchScrolled = false
      // Fire a final relocate after touch ends in scrolled mode
      this.#afterScroll('scroll')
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


    // XXX: Firefox seems to report scale as 1... sometimes...?
    // at this point I'm basically throwing `requestAnimationFrame` at
    // anything that doesn't work
    requestAnimationFrame(() => {
      if (this.#touchState !== state) return
      if (globalThis.visualViewport.scale === 1 && state)
        Promise.resolve(this.snap(state.vx, state.vy, state))
          .finally(() => { if (this.#touchState === state) this.#touchState = null })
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
    this.#ignoreNativeScroll = true
    
    const opts = typeof smooth === 'object' ? smooth ?? {} : {}
    const shouldAnimate = opts.animate ?? (reason === 'snap' || smooth === true)
    const easing = opts.easing ?? easeOutSine
    
    const finish = () => {
      this.#afterScroll(reason)
      this.#ignoreNativeScroll = false
      this.#drainSwipeQueue()
    }

    // If already at target position
    if (Math.abs(element[scrollProp] - offset) < 1) {
      finish()
      return
    }

    // FIXME: vertical-rl only, not -lr
    if (this.scrolled && this.#vertical) offset = -offset

    const useAnimation = shouldAnimate && this.hasAttribute('animated')

    if (useAnimation) {
      const distance = Math.abs(element[scrollProp] - offset)
      const duration = opts.duration ?? Math.max(200, Math.min(300, 250 * (distance / (size || 1))))

      this.#justAnchored = true

      return animate(
        element[scrollProp],
        offset,
        duration,
        easing,
        x => element[scrollProp] = x,
      ).then(() => {
        // Ensure exact position
        element[scrollProp] = offset
        finish()
      }).catch(() => {
        this.#ignoreNativeScroll = false
        this.#drainSwipeQueue()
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
    this.#cancelPageTurn()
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
  #afterScroll(reason) {
    // A temporary gutter on the slide fallback isn't a reading position.
    // Only report progress after the adjacent section is actually loaded.
    if (reason === 'turn-gutter' || (reason === 'scroll' && this.#installingViews)) return

    // During active touch scrolling, defer all relocation work
    // to avoid expensive DOM traversal (getVisibleRange) per frame
    if (reason === 'scroll' && (this.#touchState || this.#touchScrolled)) {
      this.#pendingRelocate = null
      return
    }

    // For scrolled mode, debounce relocate to also skip during momentum scroll
    // Only compute after scrolling has stopped for 200ms
    if (this.scrolled && reason === 'scroll') {
      if (this.#scrollEndTimer) clearTimeout(this.#scrollEndTimer)
      this.#scrollEndTimer = setTimeout(() => {
        this.#scrollEndTimer = null
        this.#doRelocate(reason)
      }, 200)
      return
    }

    this.#doRelocate(reason)
  }
  #doRelocate(reason) {
    const range = this.#getVisibleRange()
    // don't set new anchor if relocation was to scroll to anchor
    if (reason !== 'anchor') this.#anchor = range
    else this.#justAnchored = true

    const index = this.#index
    const detail = { reason, range, index }
    if (this.scrolled) detail.fraction = this.start / this.viewSize
    else if (this.pages > 0) {
      const { page, pages } = this
      detail.fraction = (page - 1) / (pages - 2)
      detail.size = 1 / (pages - 2)
    }

    this.#pendingRelocate = null
    this.dispatchEvent(new CustomEvent('relocate', { detail }))
    this.#scheduleChapterPreviews()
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
  async #display(promise) {
    const destination = await promise
    if (!destination) return false
    const { index, src, anchor, onLoad, select } = destination
    if (src) {
      this.#installingViews++
      // Removing an old frame can queue native scroll while its replacement
      // has no layout yet. Only the explicit destination anchor may relocate.
      cancelAnimationFrame(this.#pendingScrollFrame)
      this.#pendingScrollFrame = null
    }
    try {
      this.#index = index
      let activateView
      if (src) {
        const { view, activate } = this.#createView()
        activateView = activate
        const afterLoad = doc => {
          this.#installStyleElements(doc)
          onLoad?.({ doc, index })
        }
        const beforeRender = this.#beforeRender.bind(this)
        await view.load(src, afterLoad, beforeRender)
        this.dispatchEvent(new CustomEvent('create-overlayer', {
          detail: {
            doc: view.document, index,
            attach: overlayer => view.overlayer = overlayer,
          },
        }))
        this.#view = view
      }
      if (src && this.#usesPageLayers()) {
        // The slide fallback can replace a chapter before CSS columns are
        // paint-ready. A brief bounded settle avoids reporting a full-document
        // range before reporting the real edge page.
        const painted = new Promise(resolve =>
          requestAnimationFrame(() => requestAnimationFrame(resolve)))
        await Promise.race([Promise.all([this.#view.document?.fonts?.ready, painted]), wait(140)])
        this.#view.expand()
      }
      await this.scrollToAnchor((typeof anchor === 'function'
        ? anchor(this.#view.document) : anchor) ?? 0, select)
      // Early resize/font notifications must not apply the previous chapter's
      // anchor to the replacement frame or publish an intermediate position.
      activateView?.()
      if (src) {
        this.#turnChapterReady = true
        this.#refreshPageTurn()
      }
      return true
    } finally {
      if (src) this.#installingViews--
    }
  }
  #canGoToIndex(index) {
    return index >= 0 && index <= this.sections.length - 1
  }
  async #goTo({ index, anchor, select }) {
    if (index === this.#index) return this.#display({ index, anchor, select })
    else {
      const oldIndex = this.#index
      const onLoad = detail => {
        this.sections[oldIndex]?.unload?.()
        this.setStyles(this.#styles)
        this.dispatchEvent(new CustomEvent('load', { detail }))
      }
      return this.#display(loadSectionInOrder(this.#sectionLoads, this.sections[index])
        .then(src => typeof src === 'string' ? ({ index, src, anchor, onLoad, select }) : null)
        .catch(e => {
          console.warn(e)
          console.warn(new Error(`Failed to load section ${index}`))
          return null
        }))
    }
  }
  async goTo(target) {
    this.#clearSwipeQueue()
    if (this.#locked || this.#pageTurn) return
    const resolved = await target
    if (this.#canGoToIndex(resolved.index)) return this.#goTo(resolved)
  }
  #scrollPrev(distance) {
    if (!this.#view) return true
    if (this.scrolled) {
      if (this.start > 0) return this.#scrollTo(
        Math.max(0, this.start - (distance ?? this.size)), null, { animate: true })
      return true
    }
    if (this.atStart) return
    const page = this.page - 1
    const reason = this.#canLayerTurn() && page <= 0 ? 'turn-gutter' : 'page'
    return this.#scrollToPage(page, reason, { animate: true }).then(() => page <= 0)
  }
  #scrollNext(distance) {
    if (!this.#view) return true
    if (this.scrolled) {
      if (this.viewSize - this.end > 2) return this.#scrollTo(
        Math.min(this.viewSize, distance ? this.start + distance : this.end), null, { animate: true })
      return true
    }
    if (this.atEnd) return
    const page = this.page + 1
    const pages = this.pages
    const reason = this.#canLayerTurn() && page >= pages - 1 ? 'turn-gutter' : 'page'
    return this.#scrollToPage(page, reason, { animate: true }).then(() => page >= pages - 1)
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
    if (this.#canLayerTurn()) {
      if (this.#locked || this.#isSnapping || this.#pageTurn) return
      if (this.#view?.document?.body) {
        let turn = null
        try {
          turn = this.#beginPageTurn(dir, true)
        } catch (error) {
          // A curl failure must never kill the page turn itself: fall back to
          // the ordinary animated scroll.
          console.warn('page transition failed to start:', error)
          if (this.#pageTurn) this.#cancelPageTurn()
          else this.#turnController?.end()
        }
        if (turn) return this.#finishPageTurn(turn, true)
      }
    }
    this.#locked = true
    try {
      const prev = dir === -1
      const original = this.#container[this.scrollProp]
      const shouldGo = await (prev ? this.#scrollPrev(distance) : this.#scrollNext(distance))
      const index = shouldGo ? this.#adjacentIndex(dir) : null
      if (index != null) {
        const ok = await this.#goTo({ index, anchor: prev ? () => 1 : () => 0 })
        if (!ok && this.#canLayerTurn()) await this.#scrollTo(original, 'anchor')
      }
      if (shouldGo || !this.hasAttribute('animated')) await wait(100)
    } finally {
      this.#locked = false
      this.#scheduleChapterPreviews()
      this.#drainSwipeQueue()
    }
  }
  async advanceSelectionPage(doc) {
    this.#clearSwipeQueue()
    const view = this.#view
    const page = this.page
    const next = page + 1
    if (!doc || view?.document !== doc || !this.#turnChapterReady || this.scrolled || !this.size
        || this.#locked || this.#isSnapping || this.#pageTurn || this.#ignoreNativeScroll
        || page < 1 || next >= this.pages - 1) return false
    const selection = doc.getSelection()
    if (!selection?.rangeCount || selection.isCollapsed) return false

    // Native selection handles and their Range belong to the current iframe.
    // Edge-driven selection should advance that iframe once, without the
    // decorative curl or a transition to a different section document.
    this.#locked = true
    cancelAnimationFrame(this.#pendingScrollFrame)
    this.#pendingScrollFrame = null
    this.#justAnchored = true
    try {
      await this.#scrollToPage(next, 'page', { animate: false })
      return view === this.#view && this.page === next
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
    if (this.#styles !== styles) this.#invalidateChapterPreviews()
    this.#styles = styles
    this.#refreshPageTurn()
    const doc = this.#view?.document
    if (!this.#styleMap.has(doc)) return
    this.#applyStylesToDocument(doc)

    this.#applyBackground()

    // needed because the resize observer doesn't work in Firefox
    const view = this.#view
    view.document?.fonts?.ready?.then(() => {
      if (view === this.#view) view.expand()
    })
  }
  get writingMode() {
    return this.#view?.writingMode
  }
  destroy() {
    this.#clearSwipeQueue()
    this.#wallpaperSample = null
    this.#observer.unobserve(this)
    this.#invalidateChapterPreviews(true)
    this.#turnChapterReady = false
    this.#refreshPageTurn()
    this.#view?.destroy()
    this.#view = null
    this.sections[this.#index]?.unload?.()
    this.#mediaQuery.removeEventListener('change', this.#mediaQueryListener)
    if (this.#pendingScrollFrame) {
      cancelAnimationFrame(this.#pendingScrollFrame)
      this.#pendingScrollFrame = null
    }
    if (this.#scrollEndTimer) {
      clearTimeout(this.#scrollEndTimer)
      this.#scrollEndTimer = null
    }
    this.#pendingRelocate = null
  }
}

customElements.define('foliate-paginator', Paginator)
