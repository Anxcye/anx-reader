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

// Guard the lookup rewrite with the reader's original linear-search behavior,
// including partial section metadata and an independently opened second book.
const reference = (toc, sections, location) => {
    const currentHref = location?.tocItem?.href.split('#')[0] ?? 'Not Found'
    const current = Math.max(0, sections.findIndex(s => s.href === currentHref))
    const totalPages = (location?.chapterLocation.total || 1) /
        ((sections[current + 1]?.fraction || 1) - (sections[current]?.fraction || 0))
    const recurse = (items, level) => items?.map(({ label, href, id, subitems }) => {
        const section = href ? sections.find(s => s.href === href.split('#')[0]) : null
        const startPercentage = section ? section.fraction : 0
        return { label, href, id, level, startPercentage,
            startPage: Math.ceil(startPercentage * totalPages), subitems: recurse(subitems, level + 1) }
    }) || []
    return recurse(toc, 1)
}

test('indexed lookup matches the old reader for partial metadata and successive books', () => {
    const toc = [
        { label: 'Root', href: 'a#first', id: 1, subitems: [
            { label: 'Nested', href: 'b', id: 2, subitems: [
                { label: 'Third level', href: 'c#still-linked', id: 3 },
            ] },
            { label: 'Missing', href: 'unknown', id: 4 },
        ] },
    ]
    const first = [{ href: 'a', fraction: 0.1 }, { href: undefined, fraction: 0.2 },
        { href: 'c', fraction: null }, { href: 'b', fraction: 0.7 },
        { href: 'b', fraction: 0.85 }, { href: 'last', fraction: 1 }]
    const second = [{ href: 'b', fraction: 0.25 }, { href: 'a', fraction: 0.5 },
        { href: 'Not Found', fraction: 0.75 }, { href: 'c', fraction: 1 }]
    for (const book of [first, second, first]) {
        for (const location of [undefined, { tocItem: { href: 'b#anchor' }, chapterLocation: { total: 9 } }]) {
            assert.deepEqual(buildTOCWithProgress(toc, book, location), reference(toc, book, location))
        }
    }
})
