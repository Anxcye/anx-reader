// Image activation belongs to the actual input, not to whether a device
// happens to support touch (e.g. a tablet/desktop with a mouse attached).
const HOLD_MS = 500
// Match the paginator's 5px drag threshold so a page swipe cannot become
// an image long press, but tiny hand jitter does not cancel it.
const MOVE_THRESHOLD = 5
const CLICK_WINDOW_MS = 1000

const imageAt = target => {
  const img = target?.closest?.('img')
  return img && !img.closest('a[href]') ? img : null
}
const hasSelection = doc => doc.getSelection()?.type === 'Range'

export const installImageGestures = (doc, onImage, isCurrent = () => true) => {
  const win = doc.defaultView
  if (!win) return () => {}
  const listeners = []
  const listen = (target, type, fn) => {
    target.addEventListener(type, fn, true)
    listeners.push(() => target.removeEventListener(type, fn, true))
  }
  let active, completed, timer
  const pointers = new Set()
  const stopTimer = () => clearTimeout(timer)
  const cancel = () => {
    stopTimer()
    if (active) active.cancelled = true
  }
  const reset = () => {
    stopTimer()
    active = completed = undefined
    pointers.clear()
  }
  const enabled = img => img?.isConnected && imageAt(img) === img && isCurrent()

  for (const img of doc.querySelectorAll('img')) {
    if (!imageAt(img)) continue
    img.style.webkitTouchCallout = 'none'
    img.style.webkitUserSelect = 'none'
    img.style.userSelect = 'none'
    img.style.webkitUserDrag = 'none'
    img.draggable = false
  }
  const consume = e => {
    e.preventDefault()
    e.stopPropagation()
  }
  const begin = (e, id, kind, point = e) => {
    stopTimer()
    completed = active = undefined
    const img = imageAt(e.target)
    if (!img) return
    active = {
      id, img, kind, x: point.clientX, y: point.clientY,
      selection: hasSelection(doc), cancelled: false, opened: false,
    }
    if (kind === 'mouse' || active.selection) return
    const gesture = active
    timer = setTimeout(() => {
      if (active !== gesture || gesture.cancelled || hasSelection(doc) ||
          !enabled(img)) return
      gesture.opened = true
      onImage(img)
    }, HOLD_MS)
  }
  const move = (id, point) => {
    if (active?.id !== id) return
    if (Math.abs(point.clientX - active.x) > MOVE_THRESHOLD ||
        Math.abs(point.clientY - active.y) > MOVE_THRESHOLD) cancel()
  }
  const end = (e, id, point = e, cancelled = false) => {
    if (active?.id !== id) return
    move(id, point)
    stopTimer()
    if (cancelled || (active.kind === 'mouse' && imageAt(e.target) !== active.img))
      active.cancelled = true
    completed = { ...active, time: Date.now() }
    active = undefined
  }
  if (typeof win.PointerEvent === 'function') {
    listen(doc, 'pointerdown', e => {
      pointers.add(e.pointerId)
      if (pointers.size > 1 || e.isPrimary === false) {
        cancel()
        return
      }
      if (e.button !== 0) {
        cancel()
        completed = undefined
        return
      }
      begin(e, e.pointerId, e.pointerType === 'touch' || e.pointerType === 'pen'
        ? e.pointerType : 'mouse')
    })
    listen(doc, 'pointermove', e => move(e.pointerId, e))
    listen(doc, 'pointerup', e => {
      end(e, e.pointerId)
      pointers.delete(e.pointerId)
    })
    listen(doc, 'pointercancel', e => {
      end(e, e.pointerId, e, true)
      pointers.delete(e.pointerId)
    })
    listen(doc, 'lostpointercapture', e => {
      if (active?.id === e.pointerId) cancel()
    })
    // A second finger can be targeted outside the iframe in some WebViews.
    listen(doc, 'touchstart', e => { if (e.touches.length > 1) cancel() })
  } else {
    // Legacy WebViews can emit compatibility mouse events after a touch.
    // Keep the most recent touch completion rather than treating that mouse
    // down/up pair as a new desktop gesture.
    let ignoreMouseUntil = 0
    const isRepeatedMouse = e => e.sourceCapabilities?.firesTouchEvents ||
      (Date.now() < ignoreMouseUntil && e.sourceCapabilities?.firesTouchEvents !== false)
    listen(doc, 'touchstart', e => {
      ignoreMouseUntil = Date.now() + CLICK_WINDOW_MS
      if (e.touches.length !== 1) { cancel(); return }
      const touch = e.changedTouches[0]
      if (touch) begin(e, touch.identifier, 'touch', touch)
    })
    listen(doc, 'touchmove', e => {
      for (const touch of e.changedTouches) move(touch.identifier, touch)
    })
    for (const type of ['touchend', 'touchcancel']) listen(doc, type, e => {
      ignoreMouseUntil = Date.now() + CLICK_WINDOW_MS
      for (const touch of e.changedTouches)
        end(e, touch.identifier, touch, type === 'touchcancel')
    })
    listen(doc, 'mousedown', e => {
      if (e.button === 0 && !isRepeatedMouse(e)) begin(e, 'mouse', 'mouse')
    })
    listen(doc, 'mousemove', e => { if (!isRepeatedMouse(e)) move('mouse', e) })
    listen(doc, 'mouseup', e => { if (!isRepeatedMouse(e)) end(e, 'mouse') })
  }
  listen(doc, 'click', e => {
    const img = imageAt(e.target)
    const gesture = completed && Date.now() - completed.time < CLICK_WINDOW_MS
      ? completed : undefined
    // Keep a completed gesture long enough to suppress duplicate/compatibility
    // clicks, including a click retargeted after a cancelled swipe.
    if (gesture?.opened || gesture?.cancelled) { consume(e); return }
    if (!img) return
    if (e.button !== 0) { consume(e); return }
    // An image tap dismisses existing text selection instead of opening or paging.
    if (gesture?.selection || hasSelection(doc)) {
      consume(e)
      doc.getSelection()?.removeAllRanges()
      return
    }
    if (!gesture || gesture.img !== img || gesture.kind !== 'mouse') return
    consume(e)
    if (e.detail > 1 || !enabled(img)) return
    gesture.opened = true
    onImage(img)
  })
  listen(doc, 'contextmenu', e => { if (imageAt(e.target)) consume(e) })
  listen(doc, 'dragstart', e => {
    if (imageAt(e.target)) { cancel(); consume(e) }
  })
  listen(doc, 'pointerout', e => {
    if (!e.relatedTarget && active?.id === e.pointerId && active.kind === 'mouse')
      cancel()
  })
  listen(win, 'blur', () => {
    cancel()
    pointers.clear()
  })
  listen(win, 'pagehide', reset)
  return () => {
    reset()
    for (const remove of listeners) remove()
  }
}
