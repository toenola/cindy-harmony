import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path, import.meta.url), 'utf8');
const browser = read('pages/files/WorkdirBrowser.ets');
const files = read('core/files/WorkdirFiles.ets');
const paths = ['workdirName', 'workdirParent'].map(name => {
  const start = files.indexOf('function ' + name + '(');
  return files.slice(start, files.indexOf('\n}', start) + 2);
}).join('\n');
const methods = ['headerTitle', 'back', 'go', 'atRoot', 'showStats', 'transferring', 'statsInset'].map(name => {
  const start = browser.indexOf('  private ' + name + '(');
  return browser.slice(start, browser.indexOf('\n  }', start) + 4);
}).join('\n');
const Browser = Function('getContext', 'harmonyV12String', 'UI_SPACE_INLINE',
  stripTypeScriptTypes(paths + '\nclass Browser {' + methods + '}') + '\nreturn Browser;')(
  () => ({}), (_, key) => key === 'task_detail_folder' ? '项目文件夹' : '', 8);

function view() {
  return Object.assign(new Browser(), {
    workdir: '/project/cindy-harmony/', path: '', bottomInset: 0, preview: null, panelEmbedded: true,
    searching: false, drawing: false, entries: [], thumbVisible: new Set(), cache: new Map(),
    previewSeq: 0, searchSeq: 0, current: () => true, reload: () => {},
  });
}

test('folder heading reflects the current directory and file preview', () => {
  const page = view();
  assert.equal(page.headerTitle(), '项目文件夹 · cindy-harmony');
  page.go('apps/mobile');
  assert.equal(page.headerTitle(), '项目文件夹 · mobile');
  page.preview = { name: 'readme.md' };
  assert.equal(page.headerTitle(), 'readme.md');
  page.back();
  assert.equal(page.headerTitle(), '项目文件夹 · mobile');
});

test('header back unwinds annotation, preview, search and directories before delegating to the host', () => {
  const page = view();
  const actions = [];
  page.closeDrawing = () => { page.drawing = false; };
  page.leavePanel = () => actions.push('panel');
  page.close = () => actions.push('sheet');
  page.go('apps/mobile');
  page.searching = true;
  page.preview = { name: 'image.jpg' };
  page.drawing = true;
  page.back();
  assert.equal(page.preview.name, 'image.jpg');
  page.back();
  assert.equal(page.searching, true);
  page.back();
  assert.equal(page.path, 'apps/mobile');
  page.back();
  assert.equal(page.path, 'apps');
  page.back();
  assert.equal(page.atRoot(), true);
  assert.deepEqual(actions, []);
  page.back();
  page.panelEmbedded = false;
  page.back();
  assert.deepEqual(actions, ['panel', 'sheet']);
});

test('directory statistics reserve scroll space only while visible', () => {
  const page = view();
  page.loading = true;
  page.statsHeight = 36;
  assert.equal(page.statsInset(), 0);
  page.entries = [{ folder: true }];
  for (const listMode of [false, true]) {
    page.listMode = listMode;
    assert.equal(page.statsInset(), 52);
    page.searching = true;
    assert.equal(page.statsInset(), 0);
    page.searching = false;
    page.preview = { name: 'image.jpg' };
    assert.equal(page.showStats(), false);
    page.preview = null;
    page.drawing = true;
    assert.equal(page.showStats(), false);
    page.drawing = false;
  }
});

function pageMethod(file, name) {
  const source = read('pages/' + file + '.ets');
  const start = source.search(new RegExp('^  (private )?' + name + '\\(', 'm'));
  assert.notEqual(start, -1);
  return source.slice(start, source.indexOf('\n  }', start) + 4);
}

test('folder system back closes menus before navigating, then restores split before closing a full pane', () => {
  const state = read('pages/TaskAuxPaneState.ets').replace(/^export /gm, '');
  const code = ['handleFolderBack', 'returnToLead'].map(name => pageMethod('TaskPage', name)).join('\n');
  const { Detail, TaskAuxPaneState } = Function(stripTypeScriptTypes(state + '\nclass Detail {' + code +
    'setAux(next){this.aux=next;}}') + '\nreturn {Detail, TaskAuxPaneState};')();
  for (const [allowSideBySide, expanded] of [[false, false], [true, false], [true, true]]) {
    const page = view();
    const detail = Object.assign(new Detail(), {
      allowSideBySide, aux: new TaskAuxPaneState('folder', expanded),
      panelMenuOpen: true, folderBack: () => page.back(),
    });
    page.leavePanel = () => detail.returnToLead();
    page.go('src/ui');
    detail.handleFolderBack();
    assert.equal(detail.panelMenuOpen, false);
    page.headerMenu = 'path';
    detail.handleFolderBack();
    assert.equal(page.headerMenu, '');
    page.itemMenuKey = 'item';
    detail.handleFolderBack();
    assert.equal(page.itemMenuKey, '');
    assert.equal(page.path, 'src/ui');
    detail.handleFolderBack();
    assert.equal(page.path, 'src');
    detail.handleFolderBack();
    assert.equal(page.atRoot(), true);
    assert.equal(detail.aux.content, 'folder');
    detail.handleFolderBack();
    if (expanded) {
      assert.equal(detail.aux.content, 'folder');
      assert.equal(detail.aux.expanded, false);
      detail.handleFolderBack();
    }
    assert.equal(detail.aux.content, '');
    detail.aux = new TaskAuxPaneState('workers');
    assert.equal(detail.handleFolderBack(), false);
  }
});

test('home system back exits preview and search, then parent directories before dismissing', () => {
  const Home = Function(stripTypeScriptTypes('class Home {' + pageMethod('TaskListPage', 'onBackPress') +
    '}') + '\nreturn Home;')();
  const page = view();
  const home = Object.assign(new Home(), { projectFolderOpen: true, projectFolderBack: () => page.back() });
  page.panelEmbedded = false;
  page.close = () => { home.projectFolderOpen = false; };
  page.go('src');
  page.searching = true;
  page.preview = { name: 'test.txt' };
  home.onBackPress();
  assert.equal(page.preview, null);
  home.onBackPress();
  assert.equal(page.searching, false);
  home.onBackPress();
  assert.equal(page.atRoot(), true);
  assert.equal(home.projectFolderOpen, true);
  home.onBackPress();
  assert.equal(home.projectFolderOpen, false);
});

test('navigation inset is added once to both scrolling modes and both make room for a running download', () => {
  const page = view();
  page.entries = [{ folder: true }];
  page.statsHeight = 36;
  page.bottomInset = 28;
  for (const listMode of [false, true]) {
    page.listMode = listMode;
    assert.equal(page.statsInset(), 80);
    page.downloadPhase = 'saving';
    assert.equal(page.statsInset(), 80);
    page.searching = true;
    assert.equal(page.statsInset(), 28);
    page.downloadPhase = 'downloading';
    page.statsHeight = 44;
    assert.equal(page.statsInset(), 88);
    page.downloadPhase = '';
    page.searching = false;
    page.statsHeight = 36;
  }
});

test('split folder back dismisses a lead overlay before navigating the folder',()=>{
  const source=read('pages/TaskPage.ets')
  const start=source.indexOf('this.registerBack?.(',source.indexOf('struct OrcaTaskDetail'))
  const register=source.slice(start,source.indexOf(';',start)+1)
  const Detail=Function(stripTypeScriptTypes('class Detail { bind(){'+register+'}'+pageMethod('TaskPage','handleFolderBack')+'}')+';return Detail')()
  const actions=[]
  const detail=Object.assign(new Detail(),{
    registerBack(handler){this.back=handler},aux:{content:'folder'},closeCollaborationWorkerSheet:()=>false,
    workerVisible:()=>false,partnerKind:()=>'',leadVisible:()=>true,
    leadComposerBack:()=>{if(actions.length)return false;actions.push('overlay');return true},
    folderBack:()=>actions.push('folder')
  })
  detail.bind()
  detail.back()
  assert.deepEqual(actions,['overlay'])
  detail.back()
  assert.deepEqual(actions,['overlay','folder'])
})

test('directory layout switches at the measured full title including its arrow and follows resizing', () => {
  const method = browser.match(/  onMeasureSize\([\s\S]*?\n  }/)[0];
  const Title = Function('UI_SPACE_TIGHT', 'UI_FONT_SECONDARY', 'UI_FONT_TITLE_S', 'UI_FONT_LIST_TITLE', 'FontWeight',
    stripTypeScriptTypes('class Title {' + method + '}') + '\nreturn Title;')(4, '14fp', '20fp', '18fp', {});
  const title = new Title();
  let parentWidth;
  const row = width => ({
    width,
    measure({ maxWidth }) {
      this.rendered = Math.min(this.width, maxWidth, parentWidth);
      return { width: this.rendered, height: 24 };
    },
  });
  const full = row(216);
  const short = row(102);
  title.getUIContext = () => ({
    getMeasureUtils: () => ({ measureTextSize: () => ({ width: (full.width - 18) * 2.75 }) }),
    fp2px: fp => fp * 2.75, px2vp: px => px / 2.75,
  });
  const layout = maxWidth => {
    parentWidth = maxWidth;
    const result = title.onMeasureSize({}, [full, short], { maxWidth });
    return [result.width, full.rendered, short.rendered];
  };
  assert.deepEqual(layout(260), [216, 216, 0]);
  assert.deepEqual(layout(215), [102, 0, 102]);
  assert.deepEqual(layout(80), [80, 0, 80]);
  assert.deepEqual(layout(216), [216, 216, 0]);
  assert.deepEqual(layout(216), [216, 216, 0]);
  full.width = 285.09;
  assert.deepEqual(layout(227.27), [102, 0, 102]);
  assert.deepEqual(layout(289.27), [285.09, 285.09, 0]);
  full.width = 248;
  assert.deepEqual(layout(216), [102, 0, 102]);
});

test('folder icon frames are shorter while all file previews keep a stable height', () => {
  const token = read('components/UiKit.ets').match(/const UI_TOUCH_TARGET_MIN = \d+;/)[0];
  const height = browser.match(/const THUMB_HEIGHT = \d+;/)[0];
  const frame = browser.match(/function workdirThumbHeight\([\s\S]*?\n}/)[0];
  const getHeight = Function(stripTypeScriptTypes(token + height + frame) + '\nreturn workdirThumbHeight;')();
  assert.equal(getHeight({ folder: true }), 44);
  for (const name of ['photo.png', 'notes.md', 'archive.zip']) {
    assert.equal(getHeight({ folder: false, name }), 96);
  }
});
