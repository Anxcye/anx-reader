const blockTags = new Set([
    'article', 'aside', 'audio', 'blockquote', 'caption',
    'details', 'dialog', 'div', 'dl', 'dt', 'dd',
    'figure', 'footer', 'form', 'figcaption',
    'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'header', 'hgroup', 'hr', 'li',
    'main', 'math', 'nav', 'ol', 'p', 'pre', 'section', 'tr',
])

function rangeIsEmpty(range) {
    return range.collapsed || range.toString().trim() === ''
}

const quoteChars = new Set(['"', "'", '“', '”', '‘', '’'])

const isLocalLink = href => {
    if (!href) return false
    const trimmed = href.trim()
    if (!trimmed) return false
    if (trimmed.startsWith('#')) return true
    return !/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(trimmed)
}

const shouldSkipTextNode = node => {
    const parent = node.parentElement
    if (!parent) return false
    const anchor = parent.closest('a')
    if (!anchor) return false
    return isLocalLink(anchor.getAttribute('href'))
}

const getRangeText = range => {
    const fragment = range.cloneContents()
    const walker = document.createTreeWalker(fragment, NodeFilter.SHOW_TEXT)
    let text = ''
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        if (shouldSkipTextNode(node)) continue
        text += node.textContent ?? ''
    }
    return text
}

/**
 * Builds a DOM sub-Range covering character offsets [startOffset, endOffset]
 * inside `sentenceRange`, using the exact same text-node traversal as
 * `getRangeText`.
 */
const buildSubRangeForOffsets = (doc, sentenceRange, startOffset, endOffset) => {
    if (!doc || !sentenceRange || startOffset == null || endOffset == null) {
        return null
    }
    const safeStart = Math.max(0, Number(startOffset) || 0)
    const safeEnd = Math.max(safeStart, Number(endOffset) || safeStart)
    if (safeEnd <= safeStart) return null

    const root = sentenceRange.commonAncestorContainer
    const textNodes = []
    if (root.nodeType === Node.TEXT_NODE) {
        textNodes.push(root)
    } else {
        const walker = doc.createTreeWalker(root, NodeFilter.SHOW_TEXT)
        for (let node = walker.nextNode(); node; node = walker.nextNode()) {
            if (sentenceRange.intersectsNode(node)) {
                textNodes.push(node)
            }
        }
    }

    let cursor = 0
    let startNode = null
    let startNodeOffset = 0
    let endNode = null
    let endNodeOffset = 0

    for (const node of textNodes) {
        if (shouldSkipTextNode(node)) continue
        const fullText = node.textContent ?? ''
        const nodeStart = node === sentenceRange.startContainer
            ? sentenceRange.startOffset : 0
        const nodeEnd = node === sentenceRange.endContainer
            ? sentenceRange.endOffset : fullText.length
        const len = Math.max(0, nodeEnd - nodeStart)
        if (len === 0) continue

        const segStart = cursor
        const segEnd = cursor + len

        if (!startNode && safeStart < segEnd) {
            startNode = node
            startNodeOffset = nodeStart + Math.max(0, safeStart - segStart)
        }
        if (startNode && safeEnd <= segEnd) {
            endNode = node
            endNodeOffset = nodeStart + Math.max(0, safeEnd - segStart)
            break
        }
        cursor = segEnd
    }

    if (!startNode) return null
    if (!endNode) {
        const last = textNodes[textNodes.length - 1]
        if (!last) return null
        endNode = last
        endNodeOffset = last === sentenceRange.endContainer
            ? sentenceRange.endOffset
            : (last.textContent ?? '').length
    }

    try {
        const sub = doc.createRange()
        sub.setStart(startNode, startNodeOffset)
        sub.setEnd(endNode, endNodeOffset)
        if (rangeIsEmpty(sub)) return null
        return sub
    } catch (_) {
        return null
    }
}

const findBlockAncestor = node => {
    let el = node.parentElement
    while (el && !blockTags.has(el.tagName?.toLowerCase?.())) {
        el = el.parentElement
    }
    return el ?? node.ownerDocument?.body ?? null
}

const isSentenceTerminator = (char, nextChar) => {
    if (char === '.') {
        if (!nextChar) return true
        if (quoteChars.has(nextChar)) return true
        if (/\s/.test(nextChar)) return true
        return false
    }
    return char === '!' || char === '?' || char === '。' || char === '！' || char === '？'
}

const advancePastQuotes = (text, index) => {
    let end = index
    while (end < text.length && quoteChars.has(text[end])) end++
    return end
}

function* getBlocks(doc) {
    const walker = doc.createTreeWalker(doc.body, NodeFilter.SHOW_TEXT)
    let startNode = null
    let startOffset = 0
    let currentBlock = null
    let lastNode = null
    let lastOffset = 0

    const flushRange = () => {
        if (!startNode || !lastNode) return null
        const range = doc.createRange()
        range.setStart(startNode, startOffset)
        range.setEnd(lastNode, lastOffset)
        startNode = null
        startOffset = 0
        currentBlock = null
        lastNode = null
        lastOffset = 0
        if (rangeIsEmpty(range)) return null
        return range
    }

    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        if (!node.textContent) continue
        if (shouldSkipTextNode(node)) continue

        const block = findBlockAncestor(node)

        if (!startNode) {
            startNode = node
            startOffset = 0
            currentBlock = block
        } else if (block !== currentBlock) {
            const range = flushRange()
            if (range) yield range
            startNode = node
            startOffset = 0
            currentBlock = block
        }

        const text = node.textContent
        let index = 0
        while (index < text.length) {
            const char = text[index]
            const nextChar = text[index + 1]
            if (isSentenceTerminator(char, nextChar)) {
                const endOffset = advancePastQuotes(text, index + 1)
                const range = doc.createRange()
                range.setStart(startNode, startOffset)
                range.setEnd(node, endOffset)
                if (!rangeIsEmpty(range)) yield range
                startNode = node
                startOffset = endOffset
                lastNode = node
                lastOffset = endOffset
                index = endOffset
                continue
            }
            index += 1
        }

        lastNode = node
        lastOffset = text.length

        if (startNode === node && startOffset === text.length) {
            startNode = null
            startOffset = 0
            currentBlock = null
        }
    }

    const remaining = flushRange()
    if (remaining) yield remaining
}

class ListIterator {
    #arr = []
    #iter
    #index = -1
    #f
    constructor(iter, f = x => x) {
        this.#iter = iter
        this.#f = f
    }
    get index() {
        return this.#index
    }
    get knownLength() {
        return this.#arr.length
    }
    materializeAll(limit = 2000) {
        while (this.#arr.length < limit) {
            const { done, value } = this.#iter.next()
            if (done) break
            this.#arr.push(value)
        }
        return this.#arr.map(x => this.#f(x))
    }
    current() {
        if (this.#arr[this.#index]) return this.#f(this.#arr[this.#index])
    }
    peekRelative(delta) {
        const target = this.#index + delta
        if (target < 0) return null
        const value = this.#arr[target] ?? this.#ensure(target)
        return value ? this.#f(value) : null
    }
    first() {
        const newIndex = 0
        const value = this.#arr[newIndex] ?? this.#ensure(newIndex)
        if (value) {
            this.#index = newIndex
            return this.#f(value)
        }
    }
    last() {
        for (const value of this.#iter) this.#arr.push(value)
        const newIndex = this.#arr.length - 1
        if (this.#arr[newIndex]) {
            this.#index = newIndex
            return this.#f(this.#arr[newIndex])
        }
    }
    prev() {
        const newIndex = this.#index - 1
        if (this.#arr[newIndex]) {
            this.#index = newIndex
            return this.#f(this.#arr[newIndex])
        }
    }
    next() {
        const newIndex = this.#index + 1
        if (this.#arr[newIndex]) {
            this.#index = newIndex
            return this.#f(this.#arr[newIndex])
        }
        while (true) {
            const { done, value } = this.#iter.next()
            if (done) break
            this.#arr.push(value)
            if (this.#arr[newIndex]) {
                this.#index = newIndex
                return this.#f(this.#arr[newIndex])
            }
        }
    }
    #ensure(index) {
        while (this.#arr[index] == null) {
            const { done, value } = this.#iter.next()
            if (done) break
            this.#arr.push(value)
            if (this.#arr.length - 1 >= index) break
        }
        return this.#arr[index]
    }
    prepare() {
        const newIndex = this.#index + 1
        if (this.#arr[newIndex]) return this.#f(this.#arr[newIndex])
        while (true) {
            const { done, value } = this.#iter.next()
            if (done) break
            this.#arr.push(value)
            if (this.#arr[newIndex]) return this.#f(this.#arr[newIndex])
        }
    }
    peek(count = 1, offset = 1) {
        if (count <= 0) return []
        const startIndex = Math.max(this.#index + offset, 0)
        const results = []
        const endIndex = startIndex + count
        for (let idx = startIndex; idx < endIndex; idx++) {
            const value = this.#arr[idx] ?? this.#ensure(idx)
            if (!value) break
            results.push(this.#f(value))
        }
        return results
    }
    find(f) {
        const index = this.#arr.findIndex(x => f(x))
        if (index > -1) {
            this.#index = index
            return this.#f(this.#arr[index])
        }
        while (true) {
            const { done, value } = this.#iter.next()
            if (done) break
            this.#arr.push(value)
            if (f(value)) {
                this.#index = this.#arr.length - 1
                return this.#f(value)
            }
        }
    }
    findNonMutating(f) {
        const existing = this.#arr.find(x => f(x))
        if (existing) return this.#f(existing)
        while (true) {
            const { done, value } = this.#iter.next()
            if (done) break
            this.#arr.push(value)
            if (f(value)) return this.#f(value)
        }
    }
}

export class TTS {
    #list
    #getCfi
    #highlightWord
    constructor(doc, textWalker, highlight, getCfi, highlightWord = null) {
        this.doc = doc
        this.highlight = highlight
        this.#getCfi = getCfi
        this.#highlightWord = highlightWord
        this.#list = new ListIterator(getBlocks(doc), range => {
            return [getRangeText(range), range]
        })
    }

    #getText(text) {
        if (!text) return ''
        return String(text)
    }

    #ensureCurrentEntry() {
        const current = this.#list.current()
        if (current) return current
        return this.#list.first() ?? this.#list.next()
    }

    #resultFrom(entry, { highlight = false } = {}) {
        if (!entry) return null
        const [text, range] = entry
        if (!text || !range) return null
        const plainText = this.#getText(text)
        let cfi = null
        if (highlight && this.highlight && range.cloneRange) {
            cfi = this.highlight(range.cloneRange()) ?? null
        }
        if (!cfi && this.#getCfi && range.cloneRange) {
            cfi = this.#getCfi(range.cloneRange())
        }
        const prevEntry = this.#list.peekRelative(-1)
        const nextEntry = this.#list.peekRelative(1)
        return {
            text: plainText,
            cfi,
            prevText: prevEntry ? this.#getText(prevEntry[0]) : '',
            nextText: nextEntry ? this.#getText(nextEntry[0]) : '',
            sentenceIndex: this.#list.index,
            totalSentences: this.#list.knownLength,
        }
    }

    start() {
        return this.startDetail()?.text
    }

    startDetail() {
        const entry = this.#list.first()
        if (!entry) return this.nextDetail()
        return this.#resultFrom(entry, { highlight: true })
    }

    end() {
        return this.endDetail()?.text
    }

    endDetail() {
        const entry = this.#list.last()
        if (!entry) return this.nextDetail()
        return this.#resultFrom(entry, { highlight: true })
    }

    resume() {
        const entry = this.#list.current()
        if (!entry) return this.next(true)
        return this.#resultFrom(entry, { highlight: true })?.text
    }

    prev(paused) {
        const entry = this.#list.prev()
        return this.#resultFrom(entry, { highlight: Boolean(paused) })?.text
    }

    prevDetail({ highlight = true } = {}) {
        const entry = this.#list.prev()
        return this.#resultFrom(entry, { highlight })
    }

    next(paused) {
        const entry = this.#list.next()
        return this.#resultFrom(entry, { highlight: Boolean(paused) })?.text
    }

    nextDetail({ highlight = true } = {}) {
        const entry = this.#list.next()
        return this.#resultFrom(entry, { highlight })
    }

    prepare() {
        const entry = this.#list.prepare()
        return this.#resultFrom(entry)?.text
    }

    from(range) {
        return this.fromDetail(range)?.text
    }

    fromDetail(range, { highlight = true } = {}) {
        if (!range) return this.startDetail()
        const entry = this.#list.find(range_ =>
            range.compareBoundaryPoints(Range.END_TO_START, range_) <= 0)
        if (!entry) return this.startDetail()
        return this.#resultFrom(entry, { highlight })
    }

    currentDetail({ highlight = false } = {}) {
        const entry = this.#ensureCurrentEntry()
        return this.#resultFrom(entry, { highlight })
    }

    currentRange() {
        const entry = this.#list.current()
        return entry?.[1]?.cloneRange?.() ?? null
    }

    highlightWord(startOffset, endOffset) {
        if (!this.#highlightWord) return false
        const entry = this.#list.current()
        const range = entry?.[1]
        if (!range) return false
        const subRange = buildSubRangeForOffsets(
            this.doc,
            range,
            startOffset,
            endOffset,
        )
        if (!subRange) return false
        this.#highlightWord(subRange)
        return true
    }

    findCfiAtRange(range) {
        if (!range || !this.#getCfi) return null
        const entry = this.#list.findNonMutating(candidate =>
            range.compareBoundaryPoints(Range.END_TO_START, candidate) <= 0
            && range.compareBoundaryPoints(Range.START_TO_END, candidate) >= 0)
        if (!entry?.[1]) return null
        return this.#getCfi(entry[1].cloneRange())
    }

    collectDetails(count = 1, { includeCurrent = false, offset = 1 } = {}) {
        if (!Number.isFinite(count) || count <= 0) return []
        const details = []
        if (includeCurrent) {
            const entry = this.#ensureCurrentEntry()
            const detail = this.#resultFrom(entry)
            if (detail) details.push(detail)
        }
        const needed = count - details.length
        if (needed <= 0) return details
        const entries = this.#list.peek(needed, offset)
        for (const entry of entries) {
            const detail = this.#resultFrom(entry)
            if (detail) details.push(detail)
        }
        return details
    }

    highlightCfi(cfi) {
        if (!cfi) return null
        const entry = this.#list.find(range => {
            const candidate = this.#getCfi?.(range.cloneRange?.())
            return candidate === cfi
        })
        if (!entry) return null
        return this.#resultFrom(entry, { highlight: true })
    }

    getChapterSentences(limit = 2000) {
        const entries = this.#list.materializeAll(limit)
        const sentences = []
        for (let i = 0; i < entries.length; i++) {
            const [text, range] = entries[i] ?? []
            if (!text || !range) continue
            const plain = this.#getText(text).trim()
            if (!plain) continue
            let cfi = null
            try {
                if (this.#getCfi && range.cloneRange) {
                    cfi = this.#getCfi(range.cloneRange())
                }
            } catch (_) {}
            sentences.push({
                index: i,
                text: plain,
                cfi,
            })
        }
        return {
            currentIndex: Math.max(0, this.#list.index),
            sentences,
        }
    }
}
