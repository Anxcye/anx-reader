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
