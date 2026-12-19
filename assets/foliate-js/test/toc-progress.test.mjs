import assert from 'node:assert/strict'
import test from 'node:test'
import { buildTOCWithProgress } from '../src/progress.js'

const sections = [
    { href: 'a', fraction: 0 },
    { href: 'b', fraction: 0.25 },
    { href: 'b', fraction: 0.5 },
    { href: 'c', fraction: 0.75 },
    { href: '', fraction: 1 },
]

test('anchors in nested entries use the first matching section and preserve TOC order', () => {
    const child = { label: 'Middle', href: 'b#anchor', id: 2 }
    const parent = { label: 'Last', href: 'c', id: 1, subitems: [child] }
    const location = { tocItem: { href: 'b#current' }, chapterLocation: { total: 3 } }
    assert.deepEqual(buildTOCWithProgress([parent], sections, location), [{
        ...parent, level: 1, startPercentage: 0.75, startPage: 9,
        subitems: [{ ...child, level: 2, startPercentage: 0.25, startPage: 3, subitems: [] }],
    }])
})

test('empty, unknown and fragment-only links keep their original page offsets', () => {
    const toc = ['', undefined, 'missing', '#anchor', 'b'].map(href => ({ href }))
    const items = buildTOCWithProgress(toc, sections, undefined)
    assert.deepEqual(items.map(({ startPercentage, startPage }) => [startPercentage, startPage]),
        [[0, 0], [0, 0], [0, 0], [1, 4], [0.25, 1]])
})

test('books with no TOC or no section fractions can still open', () => {
    assert.deepEqual(buildTOCWithProgress(null, [], undefined), [])
    const [item] = buildTOCWithProgress([{ label: 'Chapter', href: 'a', id: 1 }], [], undefined)
    assert.deepEqual(item, { label: 'Chapter', href: 'a', id: 1, level: 1,
        startPercentage: 0, startPage: 0, subitems: [] })
})
