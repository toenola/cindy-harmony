import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path, import.meta.url), 'utf8');
const task = read('pages/TaskPage.ets');
const method = name => task.match(new RegExp('  (?:private )?' + name + '\\([\\s\\S]*?\\n  }'))[0];

function searchView() {
  const back = task.match(/registerComposerBack\?\.\(\((\): boolean => \{[\s\S]*?\n    })\);/)[1];
  return Function('ScrollAlign', 'setTimeout', 'uiAnimateState', stripTypeScriptTypes(`
    class View {
      ${['updateSearchQuery', 'focusSearchHit', 'closeSearch', 'closeFilePreview', 'releaseFilePreviewPages'].map(method).join('\n')}
      back = (${back}
    }`) + '\nreturn new View();')({ CENTER: 'center' }, () => 0, (_context, change) => change());
}

test('the search bar and status strips are layered over transcript rows that scroll past the list top', () => {
  const content = read('components/ConversationScaffold.ets').match(/  private content\(\)[\s\S]*?\n  }/)[0];
  const layer = content.match(/Column\(\) \{ this\.beforeMessages\(\) \}([^\n]*)\n\s*this\.messageArea\(\)/)[1];
  const dock = content.match(/this\.composer\(\)\n\s*\}([^\n]*)/)[1];
  const depth = chain => Number(chain.match(/\.zIndex\((\d+)\)/)[1]);
  assert.ok(depth(layer) > 0 && depth(layer) < depth(dock));
  assert.match(layer, /\.backgroundColor\(this\.surface\)/);
  assert.match(method('messageArea'), /\.clip\(false\)/);
});

test('back closes task search after open panels and leaves other back actions alone', () => {
  const view = searchView();
  let picker = true;
  Object.assign(view, { previewImages: [], searchOpen: true, searchQuery: 'refund', fullScreenInput: false,
    mermaidViewerSource: '', filePreviewOpen: false, filePreviewGeneration: 0,
    activePaneSheet: () => '', getUIContext: () => ({}), dismissActiveComposerPicker: () => picker });
  assert.equal(view.back(), true);
  assert.equal(view.searchOpen, true);
  picker = false;
  assert.equal(view.back(), true);
  assert.deepEqual([view.searchOpen, view.searchQuery], [false, '']);
  assert.equal(view.back(), false);
});

test('back closes the topmost preview before the layers behind it, with or without task search', () => {
  for (const searchOpen of [true, false]) {
    const view = searchView();
    let sheet = 'message';
    Object.assign(view, { previewImages: [], searchOpen, searchQuery: '', fullScreenInput: false,
      mermaidViewerSource: 'graph TD', filePreviewOpen: true, filePreviewGeneration: 0, filePreviewText: 'report',
      activePaneSheet: () => sheet, closePaneSheet: () => { sheet = ''; },
      getUIContext: () => ({}), dismissActiveComposerPicker: () => false });
    const layers = () => [view.mermaidViewerSource, sheet, view.filePreviewOpen, view.searchOpen];
    assert.equal(view.back(), true);
    assert.deepEqual(layers(), ['', 'message', true, searchOpen]);
    assert.equal(view.back(), true);
    assert.deepEqual(layers(), ['', '', true, searchOpen]);
    assert.equal(view.back(), true);
    assert.deepEqual([...layers(), view.filePreviewText], ['', '', false, searchOpen, '']);
    assert.equal(view.back(), searchOpen);
    assert.equal(view.searchOpen, false);
  }
});

test('typing a task search query moves to its first match like iOS', () => {
  const view = searchView();
  const scrolls = [];
  Object.assign(view, { questionReadingSection: null, sendTail: { review() {} }, followingLatest: true,
    searchHits: () => view.searchQuery ? [{ itemKey: 'second', sourceKey: 'b' }] : [],
    currentReadingItems: () => [{ key: 'first' }, { key: 'second' }], currentReadingListIndex: index => index,
    currentReadingScroller: () => ({ scrollToIndex: (...args) => scrolls.push(args) }) });
  view.updateSearchQuery('refund');
  assert.deepEqual(scrolls, [[1, true, 'center']]);
  assert.deepEqual([view.focusedSearchItemKey, view.followingLatest], ['second', false]);
  view.updateSearchQuery('');
  assert.equal(scrolls.length, 1);
  assert.equal(view.focusedSearchItemKey, '');
});

test('file and diagram previews reserve touches from the task drawer on their outermost layer', () => {
  const preview = method('taskFilePreview');
  const diagram = read('components/MessageDiagramViewer.ets').match(/  build\(\)[\s\S]*?\n  }/)[0];
  for (const [source, indent] of [[preview, '      '], [diagram, '    ']]) {
    const outer = source.slice(source.lastIndexOf('\n' + indent + '}\n'));
    assert.match(outer, /\.onTouch\(\(event: TouchEvent\): void => DrawerGesture\.reserve\(event\)\)/);
  }
});
