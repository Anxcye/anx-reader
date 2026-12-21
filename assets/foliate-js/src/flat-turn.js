// Visible content for a flat turn, in pages relative to the current one.
export function flatTurnPlan(mode, direction, crossing) {
  if (mode === 'slide') {
    // Adjacent columns in the same document are contiguous and move by the
    // same amount. Reuse the same snapshot for both, cropped to two pages.
    return crossing
      ? { kind: 'pair', first: 0, left: 0, pages: 1, switchUnderlay: false }
      : { kind: 'strip', first: direction < 0 ? -1 : 0,
        left: direction < 0 ? -1 : 0, pages: 2, switchUnderlay: false }
  }
  return direction > 0
    ? { kind: 'out', first: 0, left: 0, pages: 1, switchUnderlay: !crossing }
    : { kind: 'in', first: -1, left: 0, pages: 1, switchUnderlay: false }
}

/** A horizontal turn only translates notional page-width viewports. */
export function flatPageOffsets(mode, direction, width, distance) {
  const progress = Math.max(0, Math.min(width, distance))
  if (mode === 'cover') {
    return direction > 0
      ? { current: progress === 0 ? 0 : -progress, target: 0 }
      : { current: 0, target: progress - width }
  }
  return {
    current: progress === 0 ? 0 : -direction * progress,
    target: progress === width ? 0 : direction * (width - progress),
  }
}

// The left sheet casts a short shadow on the page to its right. Its trailing
// edge is the current sheet going forward and the target going backward.
export function flatTurnEdge(direction, width, depth, { current, target }) {
  const x = Math.max(0, Math.min(width, width + (direction > 0 ? current : target)))
  const fade = Math.min(1, Math.min(x, width - x) / depth)
  return { x, opacity: fade * fade * (3 - 2 * fade) }
}
