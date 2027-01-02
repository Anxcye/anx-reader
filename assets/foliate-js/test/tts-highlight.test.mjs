import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import vm from 'node:vm'

const bookSource = readFileSync(new URL('../src/book.js', import.meta.url), 'utf8')
const start = bookSource.indexOf('const ttsNormalizeText =')
const end = bookSource.indexOf('// A renderer can decline a chapter turn', start)
assert.ok(start >= 0 && end > start)

const makeHarness = ({
    contents = [],
    resolveNavigation = () => null,
    goTo = async () => {},
    rendererGoTo = async () => {},
} = {}) => {
    const events = { goTo: [], rendererGoTo: [], scrollToAnchor: [], added: [], removed: [] }
    const windowObj = {}
    const reader = {
        view: {
            oldValue: null,
            resolveNavigation,
            getCFI: (index, range) => `cfi:${index}:${range.text}`,
            goTo: async target => {
                events.goTo.push(target)
                await goTo(target)
            },
            renderer: {
                getContents: () => contents,
                goTo: async target => {
                    events.rendererGoTo.push(target)
                    await rendererGoTo(target)
                },
                scrollToAnchor: range => events.scrollToAnchor.push(range.text),
            },
        },
    }
    const sandbox = {
        window: windowObj,
        reader,
        Overlayer: { highlight: 'highlight' },
        NodeFilter: { SHOW_TEXT: 4 },
        globalThis,
        TextEncoder,
        Uint8Array,
        Array,
        Set,
        Number,
        console,
    }
    vm.runInNewContext(bookSource.slice(start, end), sandbox)
    return { windowObj, reader, events }
}

const makeDoc = (text) => {
    const node = { textContent: text, parentElement: { closest: () => null } }
    const makeRange = () => {
        const range = {
            startOffset: 0,
            endOffset: text.length,
            collapsed: false,
            text,
            setStart(_n, s) {
                this.startOffset = s
                this.text = text.slice(this.startOffset, this.endOffset)
                this.collapsed = this.startOffset >= this.endOffset
            },
            setEnd(_n, e) {
                this.endOffset = e
                this.text = text.slice(this.startOffset, this.endOffset)
                this.collapsed = this.startOffset >= this.endOffset
            },
            selectNodeContents(el) {
                this.text = el.textContent
                this.collapsed = !this.text
            },
        }
        return range
    }
    let yielded = false
    return {
        body: {
            querySelectorAll: () => [{ textContent: text }],
        },
        createTreeWalker: () => ({
            nextNode: () => {
                if (yielded) return null
                yielded = true
                return node
            },
        }),
        createRange: makeRange,
    }
}

const makeContent = (index, text, events) => ({
    index,
    doc: makeDoc(text),
    overlayer: {
        add: (val, range) => events.added.push({ val, text: range.text }),
        remove: val => events.removed.push(val),
    },
})

test('prefers exact CFI and does not scroll when scrollIntoView is false', async () => {
    const eventsRef = { current: null }
    const content = makeContent(0, 'Hello world. Second sentence.', {
        added: [],
        removed: [],
    })
    const { windowObj, events } = makeHarness({
        contents: [content],
        resolveNavigation: () => ({
            index: 0,
            anchor: () => ({ collapsed: false, text: 'Hello world.' }),
        }),
    })
    eventsRef.current = events
    content.overlayer = {
        add: (val, range) => events.added.push({ val, text: range.text }),
        remove: val => events.removed.push(val),
    }

    const res = await windowObj.ttsHighlightUnit({
        cfi: 'epubcfi(/6/2!/4/2/1:0)',
        text: 'Hello world.',
        spineIndex: 0,
        scrollIntoView: false,
    })

    assert.deepEqual({ ...res }, { matched: true, method: 'cfi' })
    assert.equal(events.scrollToAnchor.length, 0)
    assert.equal(events.goTo.length, 0)
    assert.equal(events.added[0].text, 'Hello world.')
})

test('falls back to normalized text anchor when CFI anchor fails', async () => {
    const contents = []
    const { windowObj, events } = makeHarness({
        contents,
        resolveNavigation: () => ({
            index: 0,
            anchor: () => { throw new Error('DOM drifted') },
        }),
    })
    contents.push(makeContent(0, 'Intro.   Alpha   beta gamma! Outro.', events))

    const res = await windowObj.ttsHighlightUnit({
        cfi: 'epubcfi(/6/2!/4/99/1:0)',
        text: 'Alpha beta gamma!',
        spineIndex: 0,
        scrollIntoView: true,
    })

    assert.deepEqual({ ...res }, { matched: true, method: 'text_anchor' })
    assert.equal(events.scrollToAnchor.length, 1)
    assert.equal(events.added[0].text, 'Alpha   beta gamma')
})

test('auto-follow navigates via renderer without history; explicit locate pushes history', async () => {
    const contents = []
    const { windowObj, events } = makeHarness({
        contents,
        resolveNavigation: () => ({
            index: 2,
            anchor: () => ({ collapsed: false, text: 'Chapter 3 line.' }),
        }),
        goTo: async () => {
            contents.push(makeContent(2, 'Chapter 3 line.', events))
        },
        rendererGoTo: async () => {
            contents.push(makeContent(2, 'Chapter 3 line.', events))
        },
    })

    const noScrollRes = await windowObj.ttsHighlightUnit({
        cfi: 'epubcfi(/6/6!/4/2/1:0)',
        text: 'Chapter 3 line.',
        spineIndex: 2,
        scrollIntoView: false,
    })
    assert.deepEqual({ ...noScrollRes }, { matched: false, reason: 'section_not_loaded' })
    assert.equal(events.goTo.length, 0)
    assert.equal(events.rendererGoTo.length, 0)

    // Auto-follow cross-chapter jump: uses renderer.goTo (no history push).
    const autoFollowRes = await windowObj.ttsHighlightUnit({
        cfi: 'epubcfi(/6/6!/4/2/1:0)',
        text: 'Chapter 3 line.',
        spineIndex: 2,
        scrollIntoView: true,
        pushHistory: false,
    })
    assert.deepEqual({ ...autoFollowRes }, { matched: true, method: 'cfi' })
    assert.equal(events.rendererGoTo.length, 1)
    assert.equal(events.goTo.length, 0)
    assert.equal(events.scrollToAnchor.length, 1)

    // Explicit Locate on unloaded section: uses view.goTo (pushes history).
    contents.length = 0
    const locateRes = await windowObj.ttsHighlightUnit({
        cfi: 'epubcfi(/6/6!/4/2/1:0)',
        text: 'Chapter 3 line.',
        spineIndex: 2,
        scrollIntoView: true,
        pushHistory: true,
    })
    assert.deepEqual({ ...locateRes }, { matched: true, method: 'cfi' })
    assert.equal(events.goTo.length, 1)
    assert.equal(events.scrollToAnchor.length, 2)
})
