import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import vm from 'node:vm'

import { collapse, compare, fake, parse } from '../src/epubcfi.js'

const bookSource = readFileSync(new URL('../src/book.js', import.meta.url), 'utf8')
const start = bookSource.indexOf('class Reader {')
const end = bookSource.indexOf('const open = async', start)
assert.ok(start >= 0 && end > start)

const openPage = (location) => {
    const calls = []
    let icon
    const Reader = vm.runInNewContext(bookSource.slice(start, end) + '\nReader', {
        FootnoteHandler: EventTarget,
        console,
        callFlutter: (name, data) => calls.push({ name, data: structuredClone(data) }),
        collapse,
        compare,
        parseCFI: parse,
        document: {
            getElementById: () => icon,
            createElement: () => ({ style: {}, remove: () => { icon = undefined } }),
            body: { appendChild: element => { icon = element } },
        },
        setTimeout: callback => callback(),
    })
    const reader = new Reader()
    reader.view = {
        lastLocation: location,
        book: { sections: [{}, {}, {}] },
        resolveNavigation(cfi) {
            const parts = parse(cfi)
            return { index: fake.toIndex((parts.parent ?? parts)[0]) }
        },
    }
    return { reader, calls, hasBookmarkIcon: () => Boolean(icon) }
}

const scannedPage = {
    cfi: fake.fromIndex(1),
    fraction: 2 / 3,
    section: { current: 1 },
    range: null,
}

test('a scanned page saves a bookmark without a text range', () => {
    const { reader, calls } = openPage(null)
    reader.handleBookmark(false)
    assert.equal(calls.length, 0)

    reader.view.lastLocation = scannedPage
    reader.handleBookmark(false)
    assert.deepEqual(calls, [{
        name: 'handleBookmark',
        data: {
            remove: false,
            detail: { cfi: scannedPage.cfi, content: 'Page 2', percentage: 2 / 3 },
        },
    }])
})

test('restoring a page bookmark selects it only on its own page and allows removal', () => {
    const { reader, calls, hasBookmarkIcon } = openPage(scannedPage)
    const otherPage = { id: 1, type: 'bookmark', value: fake.fromIndex(0) }
    const currentPage = { id: 2, type: 'bookmark', value: scannedPage.cfi }
    reader.renderAnnotation([otherPage])
    assert.equal(calls.at(-1).data.exists, false)
    assert.equal(hasBookmarkIcon(), false)

    reader.renderAnnotation([currentPage])
    assert.deepEqual(calls.at(-1), {
        name: 'onBookmarksRestored',
        data: { locationCfi: scannedPage.cfi, exists: true, cfi: scannedPage.cfi, id: 2 },
    })
    assert.equal(hasBookmarkIcon(), true)
    assert.equal(reader.annotations.get(scannedPage.section.current)[0].value, currentPage.value)

    reader.removeAnnotation(scannedPage.cfi)
    assert.equal(calls.at(-1).data.remove, true)
    assert.equal(calls.at(-1).data.detail.cfi, scannedPage.cfi)
    assert.equal(hasBookmarkIcon(), false)
    assert.equal(reader.annotationsByValue.has(otherPage.value), true)
})

test('reflowable page bookmarks still use the visible text and match its range', () => {
    const cfi = 'epubcfi(/6/4!/4,/2/1:0,/2/1:20)'
    const page = { ...scannedPage, cfi, range: { startContainer: { data: ' Visible text ' } } }
    const { reader, calls } = openPage(page)
    reader.handleBookmark(false)
    assert.equal(calls.at(-1).data.detail.content, 'Visible text')

    const bookmark = { id: 1, type: 'bookmark', value: 'epubcfi(/6/4!/4/2/1:3)' }
    reader.renderAnnotation([bookmark])
    assert.equal(calls.at(-1).data.cfi, bookmark.value)
})

test('invalid, out-of-range annotations cannot prevent later bookmarks restoring', () => {
    const { reader, calls } = openPage(scannedPage)
    reader.renderAnnotation([
        { id: 10, type: 'bookmark', value: '#invalid' },
        { id: 11, type: 'bookmark', value: 'epubcfi(/6)' },
        { id: 12, type: 'bookmark', value: fake.fromIndex(999) },
        { id: 13, type: 'bookmark', value: scannedPage.cfi },
        { id: 13, type: 'bookmark', value: scannedPage.cfi },
    ])
    assert.equal(reader.annotationsByValue.size, 1)
    assert.equal(reader.annotations.get(1).length, 1)
    assert.equal(calls.at(-1).data.exists, true)
    reader.removeAnnotation(scannedPage.cfi)
    assert.equal(calls.at(-1).data.detail.cfi, scannedPage.cfi)
    assert.equal(reader.annotationsByValue.size, 0)
    assert.equal(reader.annotations.get(1).length, 0)
})

test('bad stored highlight range does not reject restoration of valid bookmarks', async () => {
    const { reader, calls } = openPage(scannedPage)
    reader.view.addAnnotation = async () => { throw Error('invalid text anchor') }
    reader.renderAnnotation([
        { id: 20, type: 'highlight', value: 'epubcfi(/6/4!/999/999:123)' },
        { id: 21, type: 'bookmark', value: scannedPage.cfi },
    ])
    await Promise.resolve()
    assert.equal(calls.at(-1).data.exists, true)
    assert.equal(calls.at(-1).data.cfi, scannedPage.cfi)
    reader.removeAnnotation('epubcfi(/6/4!/999/999:123)')
    await Promise.resolve()
    assert.equal(reader.annotationsByValue.has(scannedPage.cfi), true)
})
