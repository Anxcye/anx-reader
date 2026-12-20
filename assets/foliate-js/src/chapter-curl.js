// The paginator includes one empty gutter on each side of the content.
// In a horizontal preview the frame width covers the content pages only.
export function chapterPreviewPage(pageWidth, contentWidth, direction) {
  if (![pageWidth, contentWidth].every(Number.isFinite) || pageWidth <= 0
      || contentWidth < pageWidth - 1 || ![-1, 1].includes(direction)) return
  const pages = Math.round(contentWidth / pageWidth)
  return direction < 0 ? pages : 1
}

// The EPUB cache's first load creates Blob URLs asynchronously. Queue
// consumers of the same section rather than letting two first loads race.
// Each successful consumer still calls section.load for its own reference.
export function loadSectionInOrder(pendingLoads, section) {
  const prior = pendingLoads.get(section)
  const pending = Promise.resolve(prior).catch(() => {}).then(() => section.load())
  pendingLoads.set(section, pending)
  const cleanup = () => {
    if (pendingLoads.get(section) === pending) pendingLoads.delete(section)
  }
  void pending.then(cleanup, cleanup)
  return pending
}
