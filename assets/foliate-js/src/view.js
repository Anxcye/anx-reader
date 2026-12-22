import * as CFI from './epubcfi.js'
import { TOCProgress, SectionProgress } from './progress.js'
import { Overlayer } from './overlayer.js'
import { textWalker } from './text-walker.js'
import { Translator, TranslationMode } from './translator.js'
const { TTS } = await import('./tts.js')

const SEARCH_PREFIX = 'foliate-search:'

class History extends EventTarget {
  #arr = []
  #index = -1
  pushState(x) {
    const last = this.#arr[this.#index]
    if (last === x || last?.fraction && last.fraction === x.fraction) return
    this.#arr[++this.#index] = x
    this.#arr.length = this.#index + 1
    this.dispatchEvent(new Event('index-change'))
    this.dispatchEvent(new CustomEvent('pushstate', { detail: x }))
  }
  replaceState(x) {
    const index = this.#index
    this.#arr[index] = x
  }
  back() {
    const index = this.#index
    if (index <= 0) return
    const detail = { state: this.#arr[index - 1] }
    this.#index = index - 1
    this.dispatchEvent(new CustomEvent('popstate', { detail }))
    this.dispatchEvent(new Event('index-change'))
  }
  forward() {
    const index = this.#index
    if (index >= this.#arr.length - 1) return
    const detail = { state: this.#arr[index + 1] }
    this.#index = index + 1
    this.dispatchEvent(new CustomEvent('popstate', { detail }))
    this.dispatchEvent(new Event('index-change'))
  }
  get canGoBack() {
    return this.#index > 0
  }
  get canGoForward() {
    return this.#index < this.#arr.length - 1
  }
  clear() {
    this.#arr = []
    this.#index = -1
  }
}

const languageInfo = lang => {
  if (!lang) return {}
  try {
    const canonical = Intl.getCanonicalLocales(lang)[0] ?? 'en'
    const locale = new Intl.Locale(canonical)
    const isCJK = ['zh', 'ja', 'kr'].includes(locale.language)
    const direction = (locale.getTextInfo?.() ?? locale.textInfo)?.direction
    return { canonical, locale, isCJK, direction }
  } catch (e) {
    console.warn(e)
    return {}
  }
}

export class View extends HTMLElement {
  #root = this.attachShadow({ mode: 'open' })
  #sectionProgress
  #tocProgress
  #pageProgress
  #searchResults = new Map()
  #index
  isFixedLayout = false
  lastLocation
  history = new History()
  #lastCfi = null
  #translator = new Translator()
  #readingLinesConfig = null
  constructor() {
    super()
    this.history.addEventListener('popstate', ({ detail }) => {
      const resolved = this.resolveNavigation(detail.state)
      this.renderer.goTo(resolved)
    })
  }
  async open(book) {
    this.book = book
    this.language = languageInfo(book.metadata?.language)

    if (book.splitTOCHref && book.getTOCFragment) {
      const ids = book.sections.map(s => s.id)
      this.#sectionProgress = new SectionProgress(book.sections, 1500, 1600)
      const splitHref = book.splitTOCHref.bind(book)
      const getFragment = book.getTOCFragment.bind(book)
      this.#tocProgress = new TOCProgress()
      await this.#tocProgress.init({
        toc: book.toc ?? [], ids, splitHref, getFragment
      })
      this.#pageProgress = new TOCProgress()
      await this.#pageProgress.init({
        toc: book.pageList ?? [], ids, splitHref, getFragment
      })
    }

    this.isFixedLayout = this.book.rendition?.layout === 'pre-paginated'
    if (this.isFixedLayout) {
      await import('./fixed-layout.js')
      this.renderer = document.createElement('foliate-fxl')
    } else {
      await import('./paginator.js')
      this.renderer = document.createElement('foliate-paginator')
    }
    this.renderer.setAttribute('exportparts', 'head,foot,filter')
    this.renderer.addEventListener('load', e => this.#onLoad(e.detail))
    this.renderer.addEventListener('relocate', e => this.#onRelocate(e.detail))
    this.renderer.addEventListener('create-overlayer', e =>
      e.detail.attach(this.#createOverlayer(e.detail)))
    this.renderer.addEventListener('section-error', e =>
      this.#emit('section-error', e.detail))
    this.renderer.open(book)
    this.#root.append(this.renderer)

    if (book.sections.some(section => section.mediaOverlay)) {
      book.media.activeClass ||= '-epub-media-overlay-active'
      const activeClass = book.media.activeClass
      this.mediaOverlay = book.getMediaOverlay()
      let lastActive
      this.mediaOverlay.addEventListener('highlight', e => {
        const resolved = this.resolveNavigation(e.detail.text)
        this.renderer.goTo(resolved)
          .then(() => {
            const { doc } = this.renderer.getContents()
              .find(x => x.index = resolved.index)
            const el = resolved.anchor(doc)
            el.classList.add(activeClass)
            // WeakRef was introduced in Chrome 84. Keep a strong reference on
            // older Android WebViews; it is replaced on every highlight.
            lastActive = typeof WeakRef === 'function'
              ? new WeakRef(el)
              : { deref: () => el }
          })
      })
      this.mediaOverlay.addEventListener('unhighlight', () => {
        lastActive?.deref()?.classList?.remove(activeClass)
      })
    }
  }
  close() {
    const renderer = this.renderer
    const book = this.book
    renderer?.destroy()
    renderer?.remove()
    book?.destroy?.()
    this.renderer = null
    this.book = null
    this.#sectionProgress = null
    this.#tocProgress = null
    this.#pageProgress = null
    this.#searchResults = new Map()
    this.#index = null
    this.#lastCfi = null
    this.lastLocation = null
    this.history.clear()
    this.tts = null
    this.mediaOverlay = null
    this.#translator?.destroy()
  }
  goToTextStart() {
    return this.goTo(this.book.landmarks
      ?.find(m => m.type.includes('bodymatter') || m.type.includes('text'))
      ?.href ?? this.book.sections.findIndex(s => s.linear !== 'no'))
  }
  async init({ lastLocation, showTextStart }) {
    const resolved = lastLocation ? this.resolveNavigation(lastLocation) : null
    if (resolved) {
      await this.renderer.goTo(resolved)
      this.history.pushState(lastLocation)
    }
    else if (showTextStart) await this.goToTextStart()
    else {
      this.history.pushState(0)
      await this.next()
    }
  }
  #emit(name, detail, cancelable) {
    return this.dispatchEvent(new CustomEvent(name, { detail, cancelable }))
  }
  #onRelocate({ reason, range, index, fraction, size, hasLargeImage }) {
    this.#index = index
    const progress = this.#sectionProgress?.getProgress(index, fraction, size) ?? {}
    const tocItem = this.#tocProgress?.getProgress(index, range)
    const pageItem = this.#pageProgress?.getProgress(index, range)
    const cfi = this.getCFI(index, range)
    const totalPages = this.isFixedLayout
      ? this.book.sections.length
      : this.renderer.pages ? this.renderer.pages - 2 : progress.section.total
    const currentPage = this.isFixedLayout
      ? index + 1
      : this.renderer.page ?? progress.section.current
    const chapterLocation = {
      current: currentPage,
      total: totalPages
    }

    this.lastLocation = {
      ...progress,
      tocItem,
      pageItem,
      cfi,
      range,
      chapterLocation,
      reason,
      hasLargeImage: Boolean(hasLargeImage),
    }
    if (reason === 'snap' || reason === 'page' || reason === 'scroll')
      this.history.replaceState(cfi)

    const isUserPageTurn =
      reason === 'page' || reason === 'scroll' || reason === 'snap'
    const isUserChapterJump =
      reason === 'anchor' &&
      this.#ttsCurrentSection != null &&
      index !== this.#ttsCurrentSection
    if (this.#ttsActive && this.#ttsAutoFollow && this.#ttsNavigating === 0
        && reason !== 'tts' && (isUserPageTurn || isUserChapterJump)) {
      this.#ttsAutoFollow = false
      this.#emit('tts-user-browsed-away', { cfi, reason, index })
    }

    if (cfi && (!this.#lastCfi || cfi !== this.#lastCfi)) {
      this.#lastCfi = cfi
      this.#emit('relocate', this.lastLocation)
    }
  }

  #onLoad({ doc, index }) {
    // set language and dir if not already set
    doc.documentElement.lang ||= this.language.canonical ?? ''
    if (!this.language.isCJK)
      doc.documentElement.dir ||= this.language.direction ?? ''

    this.#handleLinks(doc, index)
    this.#handleClick(doc)
    this.#handleImage(doc)
    
    // Start translation observation for this document
    this.#translator.observeDocument(doc)
    
    this.#emit('load', { doc, index })
  }
  #handleLinks(doc, index) {
    const { book } = this
    const section = book.sections[index]
    for (const a of doc.querySelectorAll('a[href]'))
      a.addEventListener('click', e => {
        e.preventDefault()
        e.stopPropagation()
        const href_ = a.getAttribute('href')
        const href = section?.resolveHref?.(href_) ?? href_
        if (book?.isExternal?.(href))
          Promise.resolve(this.#emit('external-link', { a, href }, true))
            .then(x => x ? globalThis.open(href, '_blank') : null)
            .catch(e => console.error(e))
        else Promise.resolve(this.#emit('link', { a, href }, true))
          .then(x => x ? this.goTo(href) : null)
          .catch(e => console.error(e))
      })
  }

  #handleImage(doc) {
    for (const img of doc.querySelectorAll('img')) {
      // disable for a link
      if (img.closest('a[href]')) continue;

      // prevent iOS long-press image preview / callout and disable dragging/selecting
      img.style.webkitTouchCallout = 'none'       // iOS long-press callout
      img.style.webkitUserSelect = 'none'
      img.style.userSelect = 'none'
      img.style.webkitUserDrag = 'none'
      img.draggable = false
      // also block contextmenu to be safe
      img.addEventListener('contextmenu', e => { e.preventDefault(); e.stopPropagation(); }, true);
      // Check if device supports touch (mobile/tablet)
      const isTouchDevice = 'ontouchstart' in window;
 
      if (isTouchDevice) {
        // For touch devices, implement longpress
        let longPressTimer;
        let longPressTriggered = false;
        const longPressDelay = 500; // 500ms for longpress
      
        img.addEventListener('touchstart', e => {
          longPressTriggered = false;
          longPressTimer = setTimeout(() => {
            longPressTriggered = true;
            this.#emit('click-image', { img });
          }, longPressDelay);
        });
      
        img.addEventListener('touchend', e => {
          clearTimeout(longPressTimer);
          // do not prevent here so a short tap will produce a normal click that can bubble
        });
      
        img.addEventListener('touchmove', e => {
          clearTimeout(longPressTimer);
        });
      
        // intercept the synthetic click after a longpress and suppress it;
        // allow normal clicks (short taps) to bubble
        img.addEventListener('click', e => {
          if (longPressTriggered) {
            e.preventDefault();
            e.stopPropagation();
            longPressTriggered = false;
          }
        }, true);
      } else {
        // For desktop devices, keep original click behavior
        img.addEventListener('click', e => {
          e.preventDefault()
          e.stopPropagation()
          this.#emit('click-image', { img })
        })
      }
    }
  }

  #handleClick(doc) {
    doc.addEventListener('click', e => {
      if (window.isFootNoteOpen() && !e.currentTarget.__isFootNote) {
        window.closeFootNote()
        return
      }

      if (doc.getSelection().type === "Range")
        return

      const position = doc.position
      const scale = doc.scale
      let { clientX, clientY } = e
      
      // if the position is not null, it is fixed layout
      if (position) {
        clientX *= scale
        clientY *= scale

        const docWidth = doc.documentElement.getBoundingClientRect().width * scale
        if (position === 'right' && docWidth * 2.2 < window.innerWidth) {
          clientX += window.innerWidth * 0.5
        }
        this.#emit('click-view', { x: clientX, y: clientY })
        return
      }
      
      const iframe = doc.defaultView?.frameElement
      if (iframe) {
        const rect = iframe.getBoundingClientRect()
        clientX += rect.left
        clientY += rect.top
      }

      this.#emit('click-view', { x: clientX, y: clientY })
    })
    this.renderer.addEventListener('click', e => {
      const { clientX, clientY } = e
      while (clientX > window.innerWidth) {
        clientX -= window.innerWidth
      }
      this.#emit('click-view', { x: clientX, y: clientY })
    })
  }
  async addAnnotation(annotation, remove) {
    const { value } = annotation
    const annotationKey = annotation.annotationKey ?? value
    if (value.startsWith(SEARCH_PREFIX)) {
      const cfi = value.replace(SEARCH_PREFIX, '')
      const { index, anchor } = await this.resolveNavigation(cfi)
      const obj = this.#getOverlayer(index)
      if (obj) {
        const { overlayer, doc } = obj
        if (remove) {
          overlayer.remove(annotationKey)
          return
        }
        const range = doc ? anchor(doc) : anchor
        overlayer.add(annotationKey, range, Overlayer.outline, { color: '#39c5bbaa' });
      }
      return
    }
    const { index, anchor } = await this.resolveNavigation(value)
    const obj = this.#getOverlayer(index)
    if (obj) {
      const { overlayer, doc } = obj
      overlayer.remove(annotationKey)
      if (!remove) {
        const range = doc ? anchor(doc) : anchor
        const draw = (func, opts) => overlayer.add(annotationKey, range, func, opts)
        this.#emit('draw-annotation', { draw, annotation, doc, range })
      }
    }
    const label = this.#tocProgress.getProgress(index)?.label ?? ''
    return { index, label }
  }
  deleteAnnotation(annotation) {
    return this.addAnnotation(annotation, true)
  }
  #getOverlayer(index) {
    return this.renderer.getContents()
      .find(x => x.index === index && x.overlayer)
  }
  setReadingLines(config, { visualOnly = false } = {}) {
    this.#readingLinesConfig = config
    if (!this.renderer?.getContents) return
    for (const content of this.renderer.getContents()) {
      content?.overlayer?.setReadingLines?.(config, { visualOnly })
    }
  }
  #createOverlayer({ doc, index }) {
    const overlayer = new Overlayer(doc)
    if (this.#readingLinesConfig) {
      overlayer.setReadingLines(this.#readingLinesConfig)
    }
    doc.addEventListener('click', e => {
      const [annotationKey, range] = overlayer.hitTest(e)
      if (annotationKey && !annotationKey.startsWith(SEARCH_PREFIX)) {
        e.preventDefault()
        e.stopPropagation()
        this.#emit('show-annotation', { value: annotationKey, index, range })
      }
    }, true)

    const list = this.#searchResults.get(index)
    if (list) for (const item of list) this.addAnnotation(item)

    this.#emit('create-overlay', { index })
    return overlayer
  }
  async showAnnotation(annotation) {
    const { value, annotationKey } = annotation
    const resolved = await this.goTo(value)
    if (resolved) {
      const { index, anchor } = resolved
      const { doc } = this.#getOverlayer(index)
      const range = anchor(doc)
      this.#emit('show-annotation', { value: annotationKey ?? value, index, range })
    }
  }
  getCFI(index, range) {
    const baseCFI = this.book.sections[index].cfi ?? CFI.fake.fromIndex(index)
    if (!range) return baseCFI
    return CFI.joinIndir(baseCFI, CFI.fromRange(range))
  }
  resolveCFI(cfi) {
    if (this.book.resolveCFI)
      return this.book.resolveCFI(cfi)
    else {
      const parts = CFI.parse(cfi)
      const index = CFI.fake.toIndex((parts.parent ?? parts).shift())
      const anchor = doc => CFI.toRange(doc, parts)
      return { index, anchor }
    }
  }
  resolveNavigation(target) {
    try {
      if (typeof target === 'number') return { index: target }
      if (typeof target.fraction === 'number') {
        const [index, anchor] = this.#sectionProgress.getSection(target.fraction)
        return { index, anchor }
      }
      if (CFI.isCFI.test(target)) return this.resolveCFI(target)
      return this.book.resolveHref(target)
    } catch (e) {
      console.error(e)
      console.error(`Could not resolve target ${target}`)
    }
  }
  async goTo(target) {
    const resolved = this.resolveNavigation(target)
    try {
      await this.renderer.goTo(resolved)
      this.history.pushState(target)
      return resolved
    } catch (e) {
      console.error(e)
      console.error(`Could not go to ${target}`)
    }
  }
  async goToFraction(frac) {
    const [index, anchor] = this.#sectionProgress.getSection(frac)
    await this.renderer.goTo({ index, anchor })
    this.history.pushState({ fraction: frac })
  }
  async select(target) {
    try {
      const obj = await this.resolveNavigation(target)
      await this.renderer.goTo({ ...obj, select: true })
      this.history.pushState(target)
    } catch (e) {
      console.error(e)
      console.error(`Could not go to ${target}`)
    }
  }
  deselect() {
    for (const { doc } of this.renderer.getContents())
      doc.defaultView.getSelection().removeAllRanges()
  }
  getSectionFractions() {
    const hrefList = this.#tocProgress?.ids ?? []
    return (this.#sectionProgress?.sectionFractions ?? [])
    // .map(x => x + Number.EPSILON)
      .map((fraction, index) => ({
        fraction,
        href: hrefList[index] ?? '',
        index
      }))
  }
  getProgressOf(index, range) {
    const tocItem = this.#tocProgress?.getProgress(index, range)
    const pageItem = this.#pageProgress?.getProgress(index, range)
    return { tocItem, pageItem }
  }
  async getTOCItemOf(target) {
    try {
      const { index, anchor } = await this.resolveNavigation(target)
      const doc = await this.book.sections[index].createDocument()
      const frag = anchor(doc)
      const isRange = frag instanceof Range
      const range = isRange ? frag : doc.createRange()
      if (!isRange) range.selectNodeContents(frag)
      return this.#tocProgress.getProgress(index, range)
    } catch (e) {
      console.error(e)
      console.error(`Could not get ${target}`)
    }
  }
  async prev(distance) {
    await this.renderer.prev(distance)
  }
  async next(distance) {
    await this.renderer.next(distance)
  }
  goLeft() {
    return this.book.dir === 'rtl' ? this.next() : this.prev()
  }
  goRight() {
    return this.book.dir === 'rtl' ? this.prev() : this.next()
  }
  async * #searchSection(matcher, query, index) {
    const doc = await this.book.sections[index].createDocument()
    for (const { range, excerpt } of matcher(doc, query))
      yield { cfi: this.getCFI(index, range), excerpt }
  }
  async * #searchBook(matcher, query) {
    const { sections } = this.book
    for (const [index, { createDocument }] of sections.entries()) {
      if (!createDocument) continue
      const doc = await createDocument()
      const subitems = Array.from(matcher(doc, query), ({ range, excerpt }) =>
        ({ cfi: this.getCFI(index, range), excerpt }))
      const progress = (index + 1) / sections.length
      yield { progress }
      if (subitems.length) yield { index, subitems }
    }
  }
  async * search(opts) {
    console.log('search', opts)
    this.clearSearch()
    const { searchMatcher } = await import('./search.js')
    const { query, index } = opts
    const matcher = searchMatcher(textWalker,
      { defaultLocale: this.language, ...opts })
    const iter = index != null
      ? this.#searchSection(matcher, query, index)
      : this.#searchBook(matcher, query)

    const list = []
    this.#searchResults.set(index, list)

    for await (const result of iter) {
      if (result.subitems) {
        const list = result.subitems
          .map(({ cfi }) => ({ value: SEARCH_PREFIX + cfi }))
        this.#searchResults.set(result.index, list)
        for (const item of list) this.addAnnotation(item)
        yield {
          label: this.#tocProgress.getProgress(result.index)?.label ?? '',
          subitems: result.subitems,
        }
      }
      else {
        if (result.cfi) {
          const item = { value: SEARCH_PREFIX + result.cfi }
          list.push(item)
          this.addAnnotation(item)
        }
        yield result
      }
    }
    yield 'done'
  }
  clearSearch() {
    for (const list of this.#searchResults.values())
      for (const item of list) this.deleteAnnotation(item)
    this.#searchResults.clear()
  }
  oldValue = null
  #ttsActive = false
  #ttsAutoFollow = true
  #ttsNavigating = 0
  #ttsCurrentSection = null
  #ttsCurrentRange = null
  #ttsCurrentCfi = null
  #ttsHighlightedSections = new Set()
  #ttsOptions = {
    color: '#2F6FED',
    style: 'background',
    eInkMode: false,
    isDark: false,
    wordHighlight: true,
  }

  static #TTS_SENTENCE_KEY = '__anx_tts_sentence__'
  static #TTS_WORD_KEY = '__anx_tts_word__'

  isTtsActive() {
    return this.#ttsActive
  }

  isTtsOnDifferentSection() {
    return this.#ttsCurrentSection != null && this.#ttsCurrentSection !== this.#index
  }

  getTtsAutoFollow() {
    return this.#ttsAutoFollow
  }

  setTtsAutoFollow(follow) {
    this.#ttsAutoFollow = Boolean(follow)
  }

  setTtsOptions(opts = {}) {
    this.#ttsOptions = {
      ...this.#ttsOptions,
      ...opts,
    }
    if (this.#ttsActive && this.#ttsCurrentRange && this.#ttsCurrentSection === this.#index) {
      this.#applyTtsSentenceHighlight(this.#ttsCurrentRange, { scroll: false })
    }
  }

  async runWithTtsNav(fn) {
    return this.#withTtsNav(fn)
  }

  async #withTtsNav(fn) {
    this.#ttsNavigating += 1
    try {
      return await fn()
    } finally {
      setTimeout(() => {
        this.#ttsNavigating = Math.max(0, this.#ttsNavigating - 1)
      }, 250)
    }
  }

  #clearAllTtsHighlights() {
    for (const idx of this.#ttsHighlightedSections) {
      const obj = this.#getOverlayer(idx)
      if (obj?.overlayer) {
        obj.overlayer.remove(View.#TTS_SENTENCE_KEY)
        obj.overlayer.remove(View.#TTS_WORD_KEY)
        if (this.oldValue) obj.overlayer.remove(this.oldValue)
      }
    }
    const current = this.#getOverlayer(this.#index)
    if (current?.overlayer) {
      current.overlayer.remove(View.#TTS_SENTENCE_KEY)
      current.overlayer.remove(View.#TTS_WORD_KEY)
      if (this.oldValue) current.overlayer.remove(this.oldValue)
    }
    this.#ttsHighlightedSections.clear()
    this.oldValue = null
  }

  #getDocWritingMode(doc) {
    try {
      return doc?.defaultView?.getComputedStyle?.(doc.documentElement)?.writingMode ?? 'horizontal-tb'
    } catch (_) {
      return 'horizontal-tb'
    }
  }

  #applyTtsSentenceHighlight(range, { scroll = true } = {}) {
    if (!range) return null
    const sectionIndex = this.#ttsCurrentSection ?? this.#index
    const activeDoc = this.renderer.getContents()[0]?.doc
    const sameVisibleSection =
      sectionIndex === this.#index && (!this.tts?.doc || this.tts.doc === activeDoc)

    this.#clearAllTtsHighlights()
    const value = this.getCFI(sectionIndex, range)
    if (sameVisibleSection) {
      const obj = this.#getOverlayer(sectionIndex)
      if (obj?.overlayer) {
        const writingMode = this.#getDocWritingMode(activeDoc)
        obj.overlayer.add(
          View.#TTS_SENTENCE_KEY,
          range,
          Overlayer.ttsSentence,
          {
            color: this.#ttsOptions.color,
            style: this.#ttsOptions.style,
            eInkMode: this.#ttsOptions.eInkMode,
            isDark: this.#ttsOptions.isDark,
            writingMode,
          },
        )
        this.#ttsHighlightedSections.add(sectionIndex)
      }
    }
    this.#ttsCurrentSection = sectionIndex
    this.#ttsCurrentRange = range.cloneRange ? range.cloneRange() : range
    this.#ttsCurrentCfi = value
    this.oldValue = View.#TTS_SENTENCE_KEY

    if (scroll && this.#ttsAutoFollow && sameVisibleSection) {
      const smooth = !this.#ttsOptions.eInkMode
      this.#withTtsNav(async () => {
        if (this.renderer?.ensureRangeVisible) {
          await this.renderer.ensureRangeVisible(range, { smooth })
        } else {
          await this.renderer?.scrollToAnchor?.(range)
        }
      })
    }
    return value
  }

  #applyTtsWordHighlight(subRange) {
    if (!subRange || this.#ttsOptions.eInkMode || !this.#ttsOptions.wordHighlight) {
      return
    }
    const sectionIndex = this.#ttsCurrentSection ?? this.#index
    const activeDoc = this.renderer.getContents()[0]?.doc
    if (sectionIndex !== this.#index || (this.tts?.doc && this.tts.doc !== activeDoc)) {
      return
    }
    const obj = this.#getOverlayer(sectionIndex)
    if (obj?.overlayer) {
      obj.overlayer.add(
        View.#TTS_WORD_KEY,
        subRange,
        Overlayer.ttsWord,
        {
          color: this.#ttsOptions.color,
          eInkMode: this.#ttsOptions.eInkMode,
          isDark: this.#ttsOptions.isDark,
        },
      )
      this.#ttsHighlightedSections.add(sectionIndex)
    }
    // Cross-page long sentence handling: when the active spoken word crosses
    // onto the next page/column, turn the page smoothly if auto-follow is on.
    if (this.#ttsAutoFollow && sectionIndex === this.#index) {
      this.#withTtsNav(async () => {
        if (this.renderer?.ensureRangeVisible) {
          await this.renderer.ensureRangeVisible(subRange, { smooth: true })
        }
      })
    }
  }

  highlightTtsWord(startOffset, endOffset) {
    if (!this.#ttsActive || !this.tts) return false
    if (this.#ttsOptions.eInkMode || !this.#ttsOptions.wordHighlight) return false
    return this.tts.highlightWord(startOffset, endOffset)
  }

  async snapToTtsCurrent() {
    this.#ttsAutoFollow = true
    if (this.#ttsCurrentCfi) {
      await this.#withTtsNav(async () => {
        if (this.#ttsCurrentSection != null && this.#ttsCurrentSection !== this.#index) {
          await this.goTo(this.#ttsCurrentCfi)
        } else if (this.#ttsCurrentRange) {
          const smooth = !this.#ttsOptions.eInkMode
          if (this.renderer?.ensureRangeVisible) {
            await this.renderer.ensureRangeVisible(this.#ttsCurrentRange, { smooth })
          } else {
            await this.renderer?.scrollToAnchor?.(this.#ttsCurrentRange)
          }
        }
      })
      if (this.#ttsCurrentRange && this.#ttsCurrentSection === this.#index) {
        this.#applyTtsSentenceHighlight(this.#ttsCurrentRange, { scroll: false })
      }
      return true
    }
    return false
  }

  resolveTtsSentenceAtPoint(clientX, clientY) {
    const content = this.renderer?.getContents?.()?.[0]
    const doc = content?.doc
    if (!doc) return null
    let range = null
    try {
      const iframe = doc.defaultView?.frameElement
      let localX = clientX
      let localY = clientY
      if (iframe) {
        const rect = iframe.getBoundingClientRect()
        localX = clientX - rect.left
        localY = clientY - rect.top
      }
      if (doc.caretRangeFromPoint) {
        range = doc.caretRangeFromPoint(localX, localY)
      } else if (doc.caretPositionFromPoint) {
        const pos = doc.caretPositionFromPoint(localX, localY)
        if (pos?.offsetNode) {
          range = doc.createRange()
          range.setStart(pos.offsetNode, pos.offset)
          range.setEnd(pos.offsetNode, pos.offset)
        }
      }
    } catch (_) {
      return null
    }
    if (!range) return null
    this.initTTS()
    return this.tts?.findCfiAtRange(range) ?? null
  }

  initTTS(stop, { force = false } = {}) {
    if (stop) {
      this.#ttsActive = false
      this.#ttsAutoFollow = true
      this.#ttsCurrentRange = null
      this.#ttsCurrentCfi = null
      this.#ttsCurrentSection = null
      this.#clearAllTtsHighlights()
      return
    }

    // While in free-browse mode on another chapter, keep speaking from the
    // original chapter's TTS iterator instead of silently hijacking playback
    // to the newly browsed chapter.
    if (this.#ttsActive && !this.#ttsAutoFollow && this.tts && !force) {
      return
    }

    this.#ttsActive = true
    const content = this.renderer.getContents()[0]
    const doc = content?.doc
    if (!doc) return
    if (this.tts && this.tts.doc === doc && !force) return
    const boundSection = this.#index
    this.#ttsCurrentSection = boundSection
    this.tts = new TTS(
      doc,
      textWalker,
      (range) => this.#applyTtsSentenceHighlight(range, { scroll: true }),
      (range) => this.getCFI(boundSection, range),
      (subRange) => this.#applyTtsWordHighlight(subRange),
    )
  }
  startMediaOverlay() {
    const { index } = this.renderer.getContents()[0]
    return this.mediaOverlay.start(index)
  }
  
  // Translation control methods
  setTranslationMode(mode) {
    this.#translator.setTranslationMode(mode)
  }

  getTranslationMode() {
    return this.#translator.getTranslationMode()
  }

  clearTranslations() {
    this.#translator.clearTranslations()
  }

  translateSelectedParagraph(cfi) {
    return this.#translator.translateSelectedParagraph(cfi)
  }

  getTranslator() {
    return this.#translator
  }
}

customElements.define('foliate-view', View)
