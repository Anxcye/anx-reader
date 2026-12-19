import assert from 'node:assert/strict'
import test from 'node:test'

import { makePDF } from '../src/pdf.js'
import { TOCProgress } from '../src/progress.js'

const makeItem = (title, dest, items = []) => ({ title, dest, items })
const ref = (num, gen = 0) => ({ num, gen })

const installMock = (t, getDocument) => {
    const previous = globalThis.pdfjsLib
    globalThis.pdfjsLib = { getDocument }
    t.after(() => {
        if (previous === undefined) delete globalThis.pdfjsLib
        else globalThis.pdfjsLib = previous
    })
}

const emptyInput = { arrayBuffer: async () => new ArrayBuffer(0) }

const openWithMock = async (t, { outline, getPageIndex, getDestination }) => {
    const doc = {
        numPages: 3,
        getMetadata: async () => ({ info: { Title: 'Outline test' } }),
        getOutline: async () => outline,
        getDestination,
        getPageIndex,
    }
    installMock(t, () => ({ promise: Promise.resolve(doc) }))
    return makePDF(emptyInput)
}

// The parser is mocked; no malformed document is created or loaded.
test('an unreadable outline entry does not block the book or discard valid children', async t => {
    const pageLookups = []
    const book = await openWithMock(t, {
        outline: [makeItem('First', [0]), makeItem('Unreadable', [ref(40)], [
            makeItem('Second', 'chapter-two'),
        ]), makeItem('Third', [ref(3)])],
        getDestination: async name => name === 'chapter-two' ? [ref(2)] : null,
        getPageIndex: async page => {
            pageLookups.push(page.num)
            if (page.num === 40) throw new Error('Bookmark destination not available')
            return page.num - 1
        },
    })
    const progress = new TOCProgress()
    await progress.init({ toc: book.toc, ids: book.sections.map(s => s.id),
        splitHref: book.splitTOCHref, getFragment: book.getTOCFragment })
    assert.deepEqual(book.toc.map(x => x.label), ['First', 'Second', 'Third'])
    assert.equal(book.sections.length, 3)
    assert.equal(progress.getProgress(1).label, 'Second')
    assert.deepEqual(await book.resolveHref(book.toc[1].href), { index: 1 })
    assert.equal(await book.resolveHref(JSON.stringify([ref(40)])), undefined)
    assert.equal(pageLookups.filter(x => x === 2).length, 1)
})

test('missing or out-of-range destinations are not redirected to the first page', async t => {
    const book = await openWithMock(t, {
        outline: [makeItem('Missing', 'not-found'), makeItem('Far', [3]),
            makeItem('Valid group', [ref(1)], [makeItem('Child', [2])])],
        getDestination: async () => null,
        getPageIndex: async page => page.num - 1,
    })
    assert.deepEqual(book.toc.map(x => x.label), ['Valid group'])
    assert.deepEqual(book.toc[0].subitems.map(x => x.label), ['Child'])
    assert.deepEqual(await book.resolveHref(book.toc[0].href), { index: 0 })
    assert.deepEqual(await book.splitTOCHref(JSON.stringify('not-found')), [])
    assert.equal(await book.resolveHref(JSON.stringify([3])), undefined)
})

test('a document-open failure still rejects the import path', async t => {
    const failure = new Error('Could not open document')
    installMock(t, () => ({ promise: Promise.reject(failure) }))
    await assert.rejects(makePDF(emptyInput), error => error === failure)
})
