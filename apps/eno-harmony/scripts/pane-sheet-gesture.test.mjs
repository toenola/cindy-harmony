import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/components/common/PaneSheetExtent.ets', import.meta.url), 'utf8');
const { PaneSheetDrag, paneSheetDragLimit, paneSheetHalfExtent, paneSheetInputScrollDelta, paneSheetMaximumExtent,
  paneSheetRestExtent, paneSheetUsesEdgePan } =
  await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(source)).toString('base64'));

test('a drag uses the remaining ascent to scroll the content in the same gesture', () => {
  const drag = new PaneSheetDrag();
  const maximum = paneSheetDragLimit(800, 0, 620, 400);
  drag.begin(400);
  assert.equal(drag.consume(180, 0, maximum), 0);
  assert.equal(drag.extent, 580);
  assert.equal(drag.consume(200, 0, maximum), 44);
  assert.equal(drag.extent, 736);
  assert.equal(drag.settle(0, maximum, false, assert.fail), true);
});

test('short content opens at half height and does not stretch on an upward drag', () => {
  const extent = paneSheetRestExtent(800, 0, 90, false);
  const maximum = paneSheetDragLimit(800, 0, 90, extent);
  const drag = new PaneSheetDrag();
  drag.begin(extent);
  assert.equal(extent, 400);
  assert.equal(drag.consume(120, 0, maximum), 120);
  assert.equal(drag.extent, 400);
  assert.equal(drag.settle(-900, maximum, false, assert.fail), false);
});

test('downward motion first scrolls to the start, then moves the expanded sheet', () => {
  const drag = new PaneSheetDrag();
  drag.begin(736);
  assert.equal(drag.consume(-100, 160, 736), -100);
  assert.equal(drag.extent, 736);
  assert.equal(drag.settle(1000, 736, true, assert.fail), true);

  let dismissed = 0;
  drag.begin(736);
  assert.equal(drag.consume(-145, 60, 736), -60);
  assert.equal(drag.extent, 651);
  drag.settle(0, 736, true, () => { dismissed += 1; });
  assert.equal(dismissed, 1);
});

test('a short pull returns to the same height and a quick downward flick requests close', () => {
  const drag = new PaneSheetDrag();
  drag.begin(400);
  drag.consume(-20, 0, 736);
  assert.equal(drag.settle(100, 736, false, assert.fail), false);
  assert.equal(drag.extent, 400);

  let dismissed = 0;
  drag.begin(400);
  drag.consume(-12, 0, 736);
  drag.settle(520, 736, false, () => { dismissed += 1; });
  assert.equal(dismissed, 1);
  assert.equal(drag.extent, 400);
});

test('a close request blocked by its caller returns to the expanded position', () => {
  const drag = new PaneSheetDrag();
  let requested = false;
  drag.begin(736);
  drag.consume(-85, 0, 736);
  const expanded = drag.settle(0, 736, true, () => { requested = true; });
  assert.equal(requested, true);
  assert.equal(expanded, true);
  assert.equal(drag.extent, 736);
});

test('keyboard avoidance can temporarily raise the height and restores the previous detent', () => {
  assert.equal(paneSheetHalfExtent(500, 300), 400);
  assert.equal(paneSheetMaximumExtent(500, 300), 500);
  assert.equal(paneSheetRestExtent(500, 300, 480, false), 480);
  assert.equal(paneSheetRestExtent(500, 300, 610, false), 500);
  assert.equal(paneSheetRestExtent(800, 0, 480, false), 400);
  assert.equal(paneSheetRestExtent(800, 0, 480, true), 736);
});

test('an expanded sheet adapts to window size without using viewport size as a collapse signal', () => {
  assert.equal(paneSheetRestExtent(500, 0, 450, true), 460);
  assert.equal(paneSheetRestExtent(900, 0, 450, true), 828);
  assert.equal(paneSheetRestExtent(500, 0, 120, true), 460);
});

const connectionSource = readFileSync(new URL('../entry/src/main/ets/components/common/PaneSheetScroll.ets', import.meta.url), 'utf8');
const ScrollSource = Object.freeze({ DRAG: 0, FLING: 1, OTHER_USER_INPUT: 3 });
const PaneSheetScrollConnection = Function('ScrollSource',
  stripTypeScriptTypes(connectionSource.replace(/^export /gm, '')) + '\nreturn PaneSheetScrollConnection;')(ScrollSource);

test('a disconnected scroller keeps the last measured extent, and an independent preview stays expandable', () => {
  let extent = 0;
  let preview = false;
  const scroller = { contentSize: () => ({ height: 620 }) };
  const connection = new PaneSheetScrollConnection((content, _viewport, fullPreview) => {
    extent = content;
    preview = fullPreview;
  }, assert.fail, assert.fail, () => {});
  connection.resized(scroller, 400);
  connection.detach(scroller);
  assert.equal(paneSheetDragLimit(800, 0, extent, 400, preview), 736);

  connection.setIndependentPreview(true);
  assert.equal(paneSheetRestExtent(800, 0, extent, true), 736);
  assert.equal(paneSheetDragLimit(800, 0, extent, 400, preview), 736);
  connection.setIndependentPreview(false);
  assert.equal(paneSheetRestExtent(800, 0, extent, true), 736);

  connection.resized({ contentSize: () => ({ height: 80 }) }, 400);
  assert.equal(paneSheetRestExtent(800, 0, extent, true), 736);
});

test('only inertia released below the maximum sheet height is consumed', () => {
  const scroller = { contentSize: () => ({ height: 700 }), offset: () => ({ yOffset: 0 }) };
  const drag = new PaneSheetDrag();
  const connection = new PaneSheetScrollConnection(() => {}, (offset, position) => drag.consume(offset, position, 736),
    velocity => {
      const belowMaximum = drag.extent < 736;
      drag.settle(velocity, 736, false, assert.fail);
      return belowMaximum;
    }, () => {});
  connection.resized(scroller, 400);
  drag.begin(400);
  assert.equal(connection.drag(scroller, 45, ScrollSource.DRAG), 0);
  connection.release(scroller, -700);
  assert.equal(connection.drag(scroller, 30, ScrollSource.FLING), 0);
  assert.equal(connection.drag(scroller, 30, ScrollSource.OTHER_USER_INPUT), 30);
  connection.cancel(scroller);
  assert.equal(connection.drag(scroller, 30, ScrollSource.FLING), 30);

  drag.begin(736);
  assert.equal(connection.drag(scroller, 45, ScrollSource.DRAG), 45);
  connection.release(scroller, -700);
  assert.equal(connection.drag(scroller, 30, ScrollSource.FLING), 30);
});

test('a fast downward gesture that began inside the list still needs 72vp of sheet movement', () => {
  let dismissed = 0;
  const drag = new PaneSheetDrag();
  drag.begin(736, 160);
  assert.equal(drag.consume(-176, 160, 736), -160);
  assert.equal(drag.settle(1200, 736, true, assert.fail), true);
  drag.begin(736, 160);
  drag.consume(-232, 160, 736);
  drag.settle(1200, 736, true, () => { dismissed += 1; });
  assert.equal(dismissed, 1);
});

test('a short replacement question keeps the chosen height and uses only the reported height', () => {
  let measured = 0;
  const scroller = { contentSize: () => ({ height: 9999 }) };
  const connection = new PaneSheetScrollConnection((content, viewport, _preview, chrome) => {
    measured = content + (chrome ?? viewport);
  }, assert.fail, assert.fail, () => {});
  connection.setContentExtent(870);
  connection.resized(scroller, 580);
  assert.equal(measured, 870);
  assert.equal(paneSheetRestExtent(800, 0, measured, true), 736);
  connection.setContentExtent(210);
  connection.resized(scroller, 400);
  connection.measure();
  assert.equal(measured, 210);
  assert.equal(paneSheetRestExtent(800, 0, measured, true), 736);
  assert.equal(paneSheetRestExtent(500, 300, measured, false), 400);
  assert.equal(paneSheetRestExtent(800, 0, measured, false), 400);
});

test('a downward fling still scrolls a list that is partway through its content at half height', () => {
  const scroller = { contentSize: () => ({ height: 700 }), offset: () => ({ yOffset: 180 }) };
  const drag = new PaneSheetDrag();
  const connection = new PaneSheetScrollConnection(() => {}, (offset, position) => drag.consume(offset, position, 736),
    velocity => {
      drag.settle(velocity, 736, false, assert.fail);
      return true;
    }, () => {});
  connection.resized(scroller, 400);
  drag.begin(400, 180);
  assert.equal(connection.drag(scroller, -55, ScrollSource.DRAG), -55);
  connection.release(scroller, 750);
  assert.equal(connection.drag(scroller, -90, ScrollSource.FLING), -90);
});

test('reading and showing a shorter file both preserve the chosen height', async () => {
  const workdirSource = readFileSync(new URL('../entry/src/main/ets/pages/files/WorkdirBrowser.ets', import.meta.url), 'utf8');
  const methods = ['readPreview', 'readTextPreview', 'releaseTextPages'].map(name =>
    workdirSource.match(new RegExp('  private (?:async )?' + name + '\\([\\s\\S]*?\\n  }'))[0].replace('private ', '')).join('\n');
  const Preview = Function('workdirPreviewKind', 'WorkdirRequest', 'recordOrEmpty', 'readStr', 'WORKDIR_DOWNLOAD_MAX_BYTES',
    'return ' + stripTypeScriptTypes('(class { ' + methods + ' })'))(() => 'text', class {}, value => value ?? {}, (row, key) => row[key], Infinity);
  const browser = new Preview();
  let complete;
  browser.call = () => new Promise(resolve => { complete = resolve; });
  browser.current = () => true;
  browser.previewSeq = 0;
  let pending = false;
  let loaded;
  const loadFinished = new Promise(resolve => { loaded = resolve; });
  Object.defineProperty(browser, 'textPreviewPending', {
    get: () => pending,
    set: value => {
      if (pending && !value) loaded();
      pending = value;
    },
  });
  let extent = 0;
  const connection = new PaneSheetScrollConnection(content => { extent = content; }, assert.fail, assert.fail, () => {});
  const listing = { contentSize: () => ({ height: 680 }) };
  connection.resized(listing, 650);
  browser.readPreview({ path: 'file.txt', line: 0 });
  assert.equal(browser.body, '正在读取…');
  assert.equal(browser.textPreviewPending, true);
  connection.detach(listing);
  connection.measure();
  assert.equal(paneSheetRestExtent(800, 0, extent, true), 736);
  complete({ data: { content: 'actual content' } });
  await loadFinished;
  assert.equal(browser.textPreviewPending, false);
  assert.equal(browser.body, 'actual content');
  connection.resized({ contentSize: () => ({ height: 50 }) }, 650);
  assert.equal(paneSheetRestExtent(800, 0, extent, true), 736);
});

for (const outerFirst of [true, false]) {
  test('a small overflow stays expanded when the ' + (outerFirst ? 'outer pane' : 'scroll viewport') + ' lays out first', () => {
    let outer = 390;
    const scroller = { contentSize: () => ({ height: 395 }) };
    const connection = new PaneSheetScrollConnection((content, viewport) => {
      const measured = content + Math.max(0, outer - viewport) + 2;
      assert.equal(paneSheetRestExtent(800, 0, measured, true), 736);
    }, assert.fail, assert.fail, () => {});
    connection.resized(scroller, 380);
    if (outerFirst) {
      outer = 726;
      connection.measure();
      connection.resized(scroller, 716);
    } else {
      connection.resized(scroller, 716);
      outer = 726;
      connection.measure();
    }
  });
}

test('the pane handles downward pulls from blank or unscrollable content and upward pulls from the list end', () => {
  assert.equal(paneSheetUsesEdgePan(16, 0, true, 400, 400), true);
  assert.equal(paneSheetUsesEdgePan(16, 120, true, 400, 736), false);
  assert.equal(paneSheetUsesEdgePan(-16, 320, true, 400, 736), true);
  assert.equal(paneSheetUsesEdgePan(-16, 320, true, 736, 736), false);

  const scroller = { contentSize: () => ({ height: 700 }), offset: () => ({ yOffset: 320 }) };
  const connection = new PaneSheetScrollConnection(() => {}, assert.fail, assert.fail, () => {});
  connection.resized(scroller, 400);
  connection.setPanePan(true);
  assert.equal(connection.drag(scroller, 52, ScrollSource.DRAG), 0);
  connection.release(scroller, -500);
  connection.setPanePan(false);
  assert.equal(connection.drag(scroller, 52, ScrollSource.OTHER_USER_INPUT), 52);
});

test('a touch ending on the list does not prevent the next header drag from expanding or dismissing', () => {
  const code = readFileSync(new URL('../entry/src/main/ets/components/common/UiPaneSheet.ets', import.meta.url), 'utf8');
  const methods = ['parallelScroll', 'startPan', 'movePan', 'endPan', 'beginDrag', 'dragBy', 'finishDrag']
    .map(name => code.match(new RegExp('  private ' + name + '\\([\\s\\S]*?\\n  }'))[0].replace('private ', ''));
  const onTouch = code.match(/    \.onTouch\((.*\n[\s\S]*?)\)\n    \.shouldRecognizerParallelWith/)[1];
  const TouchType = { Down: 0, Up: 1, Cancel: 2 };
  const recognizer = { getType: () => 1, isBuiltIn: () => true, getEventTargetInfo: () => ({}) };
  const Pane = Function('TouchType', 'GestureControl', 'paneSheetUsesEdgePan', 'UI_MOTION_FAST', 'UI_CURVE_ENTER',
    stripTypeScriptTypes(`class Pane { ${methods.join('\n')} touch(event) { (${onTouch})(event); } }`) +
    '\nreturn Pane;')(TouchType, { GestureType: { PAN_GESTURE: 1 } }, paneSheetUsesEdgePan, 0, 0);
  const pane = new Pane();
  let contentOffset = 90;
  let closes = 0;
  pane.drag = new PaneSheetDrag();
  pane.expanded = false;
  pane.restExtent = () => pane.expanded ? 736 : 400;
  pane.maximumDragExtent = () => 736;
  pane.onRequestClose = () => { closes++; };
  pane.getUIContext = () => ({ animateTo: (_options, update) => update() });
  pane.scroll = {
    measure() {}, setPanePan() {}, isAtEnd: () => false, matchesTarget: () => true,
    offset: () => contentOffset, scrollBy() {},
  };

  pane.parallelScroll([recognizer]);
  pane.touch({ type: TouchType.Down });
  pane.startPan(-40);
  assert.equal(pane.panePan, false);
  pane.endPan();
  pane.touch({ type: TouchType.Up });
  pane.startPan(-180);
  pane.endPan({ offsetY: -180, velocityY: 0 });
  assert.equal(pane.expanded, true);

  pane.parallelScroll([recognizer]);
  pane.touch({ type: TouchType.Cancel });
  pane.startPan(170);
  pane.endPan({ offsetY: 170, velocityY: 0 });
  assert.equal(closes, 1);
});

test('revealing an input uses the nearest viewport edge and leaves a visible input in place', () => {
  assert.equal(paneSheetInputScrollDelta(70, 20, 100, 100), -30);
  assert.equal(paneSheetInputScrollDelta(210, 30, 100, 100), 40);
  assert.equal(paneSheetInputScrollDelta(140, 30, 100, 100), 0);
});

test('after keyboard layout the sheet scrolls just enough to reveal the currently focused field', () => {
  const code = readFileSync(new URL('../entry/src/main/ets/components/common/UiPaneSheet.ets', import.meta.url), 'utf8');
  const callback = code.match(/^class PaneSheetLayoutCallback[\s\S]*?\n}/m)[0];
  const methods = ['scheduleInputReveal', 'revealFocusedInput'].map(name =>
    code.match(new RegExp('  private ' + name + '\\([\\s\\S]*?\\n  }'))[0].replace('private ', ''));
  const Pane = Function('FrameCallback', 'paneSheetInputScrollDelta', stripTypeScriptTypes(
    `${callback}\nclass Pane { ${methods.join('\n')} }`) + '\nreturn Pane;')(class {}, paneSheetInputScrollDelta);
  const pane = new Pane();
  const calls = [];
  const positions = { viewport: [200, 240], name: [390, 80], search: [175, 64], visible: [260, 64] };
  let frame;
  let keyboardInset = 0;
  pane.mounted = true;
  pane.scrollBody = true;
  pane.bodyScrollId = 'viewport';
  pane.bodyScroller = { scrollBy: (x, y) => calls.push([x, y]) };
  pane.effectiveKeyboardInset = () => keyboardInset;
  pane.getUIContext = () => ({
    px2vp: px => px / 2,
    postFrameCallback: callback => { frame = callback; },
    getComponentUtils: () => ({ getRectangleById: id => ({ windowOffset: { y: positions[id][0] }, size: { height: positions[id][1] } }) }),
  });

  pane.focusedInputId = 'name';
  pane.scheduleInputReveal();
  assert.equal(frame, undefined);
  keyboardInset = 320;
  pane.scheduleInputReveal();
  frame.onIdle(10);
  assert.deepEqual(calls, [[0, 15]]);

  pane.focusedInputId = 'name';
  pane.scheduleInputReveal();
  pane.focusedInputId = 'search';
  pane.scheduleInputReveal();
  frame.onIdle(10);
  assert.deepEqual(calls, [[0, 15], [0, -12.5]]);

  pane.focusedInputId = 'visible';
  pane.scheduleInputReveal();
  frame.onIdle(10);
  assert.equal(calls.length, 2);
});
