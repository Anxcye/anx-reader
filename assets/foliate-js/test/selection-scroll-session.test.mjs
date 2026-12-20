import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const book = fs.readFileSync(new URL('../src/book.js', import.meta.url), 'utf8');
const start = book.indexOf('const AUTO_PAGE_DELAY_MS');
const end = book.indexOf('const isZip =', start);
assert.ok(start >= 0 && end > start);

function harness() {
  let id = 0;
  let flow = 'paginated';
  let calls = 0;
  let completeTurn;
  const timers = new Map();
  const box = new EventTarget();
  box.scrollLeft = 100;
  let locks = 0;
  const add = box.addEventListener.bind(box);
  const remove = box.removeEventListener.bind(box);
  box.addEventListener = (type, fn, options) => {
    if (type === 'scroll') locks++;
    return add(type, fn, options);
  };
  box.removeEventListener = (type, fn) => {
    if (type === 'scroll') locks--;
    return remove(type, fn);
  };
  const view = {
    renderer: {
      getAttribute: () => flow,
      advanceSelectionPage: () => {
        calls++;
        return new Promise((resolve) => { completeTurn = resolve; });
      },
    },
    isFixedLayout: false,
    shadowRoot: {
      querySelector: () => ({shadowRoot: {querySelector: () => box}}),
    },
    next: () => assert.fail('selection must not use a general page turn'),
  };
  const context = {
    Event,
    Range: {END_TO_END: 2},
    window: {__anxProgrammaticClear: true},
    navigator: {platform: 'Linux arm64', userAgent: 'Android'},
    setTimeout(fn, delay) { timers.set(++id, {fn, delay}); return id; },
    clearTimeout(timer) { timers.delete(timer); },
    getSelectionRange: (range) => range,
    getPosition: (range) => ({bottom: range.bottom}),
    callFlutter: () => {},
  };
  vm.runInNewContext(
    book.slice(start, end) + '\nglobalThis.install = setSelectionHandler;',
    context,
  );

  function makeDocument() {
    const doc = new EventTarget();
    doc.defaultView = new EventTarget();
    const pageRange = {endContainer: {ownerDocument: doc}};
    let selection = null;
    doc.getSelection = () => selection;
    context.install(view, doc, 0);
    return {
      doc,
      setPage: (page) => {
        view.lastLocation = {range: pageRange, cfi: String(page)};
      },
      start: (endOfPage = false) => {
        selection = {
          bottom: endOfPage ? 0.96 : 0.5,
          compareBoundaryPoints: () => endOfPage ? 1 : -1,
        };
        doc.dispatchEvent(new Event('selectstart'));
        doc.dispatchEvent(new Event('selectionchange'));
      },
      clear: () => {
        selection = null;
        doc.dispatchEvent(new Event('selectionchange'));
      },
    };
  }

  function fire(delay) {
    const candidate = [...timers].find(([,timer]) => timer.delay === delay);
    assert.ok(candidate, `expected a ${delay}ms timer`);
    timers.delete(candidate[0]);
    return candidate[1].fn();
  }

  return {
    box, timers, view, makeDocument, fire,
    get state() { return view.__anxAutoPageState; },
    get locks() { return locks; },
    get turns() { return calls; },
    finishTurn: (value = true) => completeTurn(value),
    setFlow: (next) => { flow = next; },
  };
}

test('late page-turn completion cannot overwrite a restarted selection', async () => {
  const h = harness();
  const chapter = h.makeDocument();
  chapter.setPage(1);
  chapter.start(true);
  const oldTurn = h.fire(1000);
  assert.equal(h.turns, 1);
  chapter.clear();

  h.box.scrollLeft = 320;
  chapter.setPage(2);
  chapter.start(false);
  const newId = h.state.sessionId;
  assert.equal(h.locks, 1);
  h.box.scrollLeft = 325;
  h.finishTurn();
  await oldTurn;

  assert.equal(h.state.sessionId, newId);
  assert.equal(h.state.scrollAnchor, 320);
  assert.equal(h.state.awaitingPageAdvanceFromKey, null);
  assert.equal(h.state.turnSettleTimer, null);
  h.box.dispatchEvent(new Event('scroll'));
  assert.equal(h.box.scrollLeft, 320);
});

test('Android pointer cancellation with active native selection retains one lock', () => {
  const h = harness();
  const chapter = h.makeDocument();
  chapter.setPage(1);
  chapter.start();
  chapter.doc.dispatchEvent(new Event('pointercancel'));
  assert.equal(h.locks, 1);
  for (let i = 0; i < 10; i++) {
    chapter.doc.dispatchEvent(new Event('selectionchange'));
  }
  assert.equal(h.locks, 1);

  chapter.clear();
  assert.equal(h.locks, 0);
  h.box.scrollLeft = 190;
  h.box.dispatchEvent(new Event('scroll'));
  assert.equal(h.box.scrollLeft, 190);
  chapter.start();
  assert.equal(h.state.scrollAnchor, 190);
  assert.equal(h.locks, 1);
});

test('stale chapter does not clear a new selection in another document', () => {
  const h = harness();
  const a = h.makeDocument();
  const b = h.makeDocument();
  a.setPage(1);
  a.start();
  b.setPage(2);
  b.start();
  a.clear();
  assert.equal(h.locks, 1);
  assert.equal(h.state.selectionDocument, b.doc);
  b.doc.defaultView.dispatchEvent(new Event('pagehide'));
  assert.equal(h.locks, 0);
  assert.equal(h.state.selectionDocument, null);
});

test('continuous scroll cancels a pending paginated turn and negative offsets are stable', () => {
  const h = harness();
  const chapter = h.makeDocument();
  chapter.setPage(1);
  h.box.scrollLeft = -130;
  chapter.start();
  h.box.scrollLeft = -142;
  h.box.dispatchEvent(new Event('scroll'));
  assert.equal(h.box.scrollLeft, -130);

  chapter.start(true);
  assert.ok(h.state.pendingTimer);
  h.setFlow('scrolled');
  chapter.doc.dispatchEvent(new Event('selectionchange'));
  assert.equal(h.state.pendingTimer, null);
  assert.equal(h.locks, 0);
  assert.equal(h.turns, 0);
});


test('a refused selection advance keeps the page eligible without a false settle', async () => {
  const h = harness();
  const chapter = h.makeDocument();
  chapter.setPage(1);
  chapter.start(true);
  const refused = h.fire(1000);
  assert.equal(h.turns, 1);
  h.finishTurn(false);
  await refused;
  assert.equal(h.state.triggeredPages.size, 0);
  assert.equal(h.state.pendingFromPageKey, null);
  assert.equal(h.state.awaitingPageAdvanceFromKey, null);
  assert.equal(h.state.isTurningPage, false);
  assert.equal(h.state.turnSettleTimer, null);
  assert.equal(h.locks, 1);

  chapter.doc.dispatchEvent(new Event('selectionchange'));
  const retry = h.fire(1000);
  assert.equal(h.turns, 2);
  h.finishTurn(true);
  await retry;
  assert.equal(h.state.triggeredPages.size, 1);
});

test('a pending selection does not turn a page after the reading position moved', async () => {
  const h = harness();
  const chapter = h.makeDocument();
  chapter.setPage(1);
  chapter.start(true);
  chapter.setPage(2);
  await h.fire(1000);
  assert.equal(h.turns, 0);
  assert.equal(h.state.triggeredPages.size, 0);
  assert.equal(h.state.pendingFromPageKey, null);
});
