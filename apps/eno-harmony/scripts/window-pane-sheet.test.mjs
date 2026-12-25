import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const root = new URL('../entry/src/main/ets/', import.meta.url);
const source = name => readFileSync(new URL(name + '.ets', root), 'utf8');

const optionsCode = source('components/common/UiWindowPaneSheet')
  .match(/export function uiWindowPaneSheetOptions[\s\S]*?\n}/)[0].replace('export ', '');
const makeOptions = Function('Color', 'ModalTransition', stripTypeScriptTypes(optionsCode) +
  '\nreturn uiWindowPaneSheetOptions;')({ Transparent: 0 }, { NONE: 0 });

test('a window back request shares the close guard and never dismisses independently', async () => {
  const create = source('components/companions/CompanionCreateMenu');
  const methods = ['requestCreateClose', 'closeCreateSheet'].map(name =>
    create.match(new RegExp('  private ' + name + '\\([\\s\\S]*?\\n  }'))[0].replace('private ', ''));
  let answer;
  let prompts = 0;
  const confirm = () => {
    prompts++;
    return new Promise(resolve => { answer = resolve; });
  };
  const Menu = Function('uiConfirm', 'uiConfirmCopy', stripTypeScriptTypes('class Menu { ' + methods.join('\n') +
    ' }') + '\nreturn Menu;')(confirm, () => ({}));
  const menu = new Menu();
  menu.createOpen = true;
  menu.createState = { busy: true, dirty: true };
  menu.getUIContext = () => ({});
  menu.copy = key => key;
  const requestClose = () => menu.closeCreateSheet();
  const options = makeOptions(requestClose);
  const back = () => options.onWillDismiss({ dismiss: assert.fail });
  requestClose();
  back();
  assert.equal(menu.createOpen, true);
  assert.equal(prompts, 0);

  menu.createState.busy = false;
  back();
  assert.equal(prompts, 1);
  answer(false);
  await Promise.resolve();
  assert.equal(menu.createOpen, true);
  requestClose();
  answer(true);
  await Promise.resolve();
  assert.equal(menu.createOpen, false);
});

test('dangerous confirmation uses red text on the regular system button and preserves both actions', async () => {
  const code = source('components/common/UiOverlay').match(/^export function uiConfirm\([\s\S]*?\n}/m)[0];
  const style = { DEFAULT: 0, HIGHLIGHT: 1 };
  const confirm = Function('DialogButtonStyle', '$r', stripTypeScriptTypes(code.replace('export ', '')) +
    '\nreturn uiConfirm;')(style, name => name);
  let dialog;
  const context = { showAlertDialog: options => { dialog = options; } };
  const copy = { title: 'Discard?', message: 'Edits are unsaved', confirm: 'Discard', cancel: 'Cancel' };

  const discard = confirm(context, { ...copy, destructive: true });
  assert.equal(dialog.secondaryButton.style, style.DEFAULT);
  assert.equal(dialog.secondaryButton.fontColor, 'app.color.danger');
  dialog.secondaryButton.action();
  assert.equal(await discard, true);

  const keep = confirm(context, { ...copy, destructive: true });
  dialog.cancel();
  assert.equal(await keep, false);

  const normal = confirm(context, { ...copy, destructive: false });
  assert.equal(dialog.secondaryButton.style, style.HIGHLIGHT);
  assert.equal(dialog.secondaryButton.fontColor, undefined);
  dialog.primaryButton.action();
  assert.equal(await normal, false);
});

test('only the agreed native entries retain bindSheet', () => {
  const bindings = [];
  for (const file of readdirSync(root, { recursive: true }).filter(name => name.endsWith('.ets'))) {
    const code = source(file.slice(0, -4));
    for (const match of code.matchAll(/\.bindSheet\(\$\$this\.(\w+),/g)) bindings.push(file + ':' + match[1]);
    assert.doesNotMatch(code, /\.bindSheet\((?!\$\$this\.)/, file);
  }
  assert.deepEqual(bindings.sort(), [
    'components/companions/CompanionCreateMenu.ets:sheetOpen',
    'pages/NewSessionPage.ets:contextSheetOpen',
    'pages/TaskListPage.ets:quickOpen',
    'pages/TaskPage.ets:contextSheetOpen',
    'pages/chat/ChatResourceWorkspace.ets:attachmentMenu',
    'pages/chat/ChatWorkspace.ets:attachmentMenu',
  ]);
});


test('each window sheet is bound to a separate host node', () => {
  const code = source('pages/TaskListPage');
  for (const flag of ['cloudHistoryOpen', 'prSheetOpen', 'timeSheetOpen']) {
    assert.match(code, new RegExp("Column\\(\\)\\.width\\(0\\)\\.height\\(0\\)\\s*\\.bindContentCover\\(\\$\\$this\\." + flag));
  }
  for (const file of readdirSync(root, { recursive: true }).filter(name => name.endsWith('.ets'))) {
    assert.doesNotMatch(source(file.slice(0, -4)), /\.bindContentCover\([^\n]*\)(?:\n[ \t]*(?:uiWindowPaneSheetOptions[^\n]*))?\s*\.bindContentCover\(/, file);
  }
});

const method = (code, name) => code.match(new RegExp(`^  (?:private )?(?:async )?${name}\\([\\s\\S]*?\\n  }`, 'm'))[0]
  .replace(/^  (?:private )?/, '');
const composer = source('components/ConversationComposer');
const previewExit = composer.match(/^class ComposerPreviewExit[\s\S]*?\n}/m)[0];

test('pane scrims cover their own status bar without widening into an adjacent pane', () => {
  const paneSource = source('components/common/UiPaneSheet');
  const scrimEdges = method(paneSource, 'scrimEdges');
  assert.doesNotMatch(paneSource, /statusBarScrim/);
  const edges = { TOP: 'top', BOTTOM: 'bottom', START: 'start', END: 'end' };
  const Pane = Function('SafeAreaEdge', stripTypeScriptTypes(`class Pane { ${scrimEdges} }`) + '\nreturn Pane;')(edges);
  const pane = new Pane();
  pane.coversSystemBottom = () => true;
  assert.deepEqual(pane.scrimEdges(), ['top', 'bottom']);
  pane.coversSystemBottom = () => false;
  assert.deepEqual(pane.scrimEdges(), ['top']);
  pane.windowScrim = true;
  pane.coversSystemBottom = () => true;
  assert.deepEqual(pane.scrimEdges(), ['top', 'start', 'end', 'bottom']);
});

test('a sheet above the open drawer replaces the drawer scrim instead of dimming the page twice', () => {
  const list = source('pages/TaskListPage');
  const sheets = [...list.matchAll(/if \(this\.(\w+)\) \{\s*(?:Column\(\) \{\s*)?UiPaneSheet\(/g)].map(match => match[1]);
  const fill = list.match(/\.backgroundColor\(([^?]+) \? Color\.Transparent : \$r\('app\.color\.overlay'\)\)\s*\.animation\([^)]*\)\.opacity\(this\.drawerProgress\)/)[1];
  assert.deepEqual(sheets, ['homeOptionsOpen', 'projectFolderOpen']);
  const cleared = Function('return function(){ return ' + fill + ' }')();
  for (const sheet of sheets) assert.ok(cleared.call({ [sheet]: true }), sheet);
  assert.ok(!cleared.call({}));
});

function windowTransitionCallback(owner) {
  const builder = method(source('components/common/UiWindowPaneSheet'), 'build');
  const declaration = builder.slice(builder.lastIndexOf('.transition(')).split(/\n[ \t]*\}\)/, 1)[0] + '\n})';
  const effect = { animation(options) { assert.equal(Object.hasOwn(options, 'onFinish'), false); return this; } };
  const register = Function('TransitionEffect', 'UI_MOTION_FAST', 'UI_CURVE_EXIT',
    'return ' + stripTypeScriptTypes(`(function () { this${declaration}; });`))({
      asymmetric: () => effect, IDENTITY: effect, OPACITY: effect,
    }, 1, 0);
  let callback;
  register.call({ onExitFinished: owner.onExitFinished, transition(_effect, finish) { callback = finish; } });
  assert.equal(typeof callback, 'function');
  return callback;
}

test('the window sheet transition invokes cleanup only after exit', () => {
  let exits = 0;
  const finish = windowTransitionCallback({ onExitFinished: () => { exits++; } });
  finish(true);
  assert.equal(exits, 0);
  finish(false);
  assert.equal(exits, 1);
});

test('each share close entry releases resources immediately and allows another preview', async () => {
  const page = source('pages/TaskPage');
  const methods = ['shareConversationAsImage', 'cancelConversationShare', 'closePaneSheet', 'activePaneSheet']
    .map(name => method(page, name)).join('\n');
  const flowCode = source('core/sharing/ShareResourceLifecycle').replace(/^export /gm, '');
  const cancelButton = method(page, 'shareOverlayFooter').match(/this\.interactionSecondaryButton\((\{[\s\S]*?\n      \})\)/)[1];
  const paneClose = page.match(/this\.activePaneSheet\(\) === 'share'\) \{\s*UiPaneSheet\(\{[^\n]*\n\s*onRequestClose: (.*),/)[1];
  const registeredBack = page.match(/this\.registerComposerBack\?\.\((\(\): boolean => \{[\s\S]*?\n    \})\);/)[1];
  const makePage = Function('freezeShareProjection', 'collapsedUserMessageLineLimit', 'shareSegmentStartIndicesByHeight',
    'ShareSegmentRequest', 'SHARE_CANVAS_PADDING_VP', 'SHARE_ITEM_GAP_VP', 'SHARE_MAX_SEGMENTS', stripTypeScriptTypes(`
      ${flowCode}
      class Page {
        ${methods}
        footerCancel() { return (${cancelButton}).action; }
        paneClose() { return ${paneClose}; }
        registeredBack() { return ${registeredBack}; }
      }
    `) + '\nreturn { Page, ShareFlowState };');
  const { Page, ShareFlowState } = makePage(items => ({ items, omittedCollapsedContent: false }), () => 4,
    () => [0], class {}, 0, 0, 1);
  const task = new Page();
  const flow = new ShareFlowState();
  const released = [];
  Object.assign(task, {
    shareStage: flow.currentStage(), shareSelection: { isActive: () => true },
    pageLifecycleGeneration: 1, pendingInteractions: [], previewImages: [], mermaidViewerSource: '', subagentDetailKey: '', messageActionItemKey: '',
    v12String: key => key,
    activeInteractionIndex: () => 0, composerPickerOpen: () => false,
    selectedShareableMessages: () => [{}], readingItemsStreaming: () => false, shareVisibleUserTextOverrides: () => new Map(),
    shareContentWidthVp: () => 300, measureShareItemHeightsPx: () => [100], shareContentHeightPx: () => 100,
    measureShareFooterReservePx: () => 0, getUIContext: () => ({ vp2px: value => value, getHostContext: () => ({}) }),
    isCurrentPageLifecycle: generation => generation === 1, exitShareSelection() {},
    shareService: {
      begin: () => flow.begin(), currentStage: () => flow.currentStage(), isCurrent: generation => flow.isCurrent(generation),
      plan: () => ({ requiresNarrowing: false, segments: 1, segmentHeightPx: 200, snapshotHeightLimitPx: 200 }),
      renderSegments: async (_context, generation) => {
        flow.resources().noteBitmap('bitmap-' + generation);
        flow.resources().noteFile('preview.png');
        return { ok: true, files: ['preview.png'] };
      },
      settlePreview: generation => flow.settlePreview(generation),
      release: () => { released.push(flow.finish()); },
    },
  });
  for (const close of [task.footerCancel(), task.paneClose(), task.registeredBack()]) {
    await task.shareConversationAsImage();
    assert.equal(task.activePaneSheet(), 'share');
    assert.deepEqual(task.shareRenderedFiles, ['preview.png']);
    const releaseCount = released.length;
    const bitmap = 'bitmap-' + flow.currentGeneration();
    close();
    assert.equal(task.activePaneSheet(), '');
    assert.equal(task.sharePreviewOpen, false);
    assert.deepEqual(task.shareRenderedFiles, []);
    assert.equal(released.length, releaseCount + 1);
    assert.deepEqual(released.at(-1).bitmaps, [bitmap]);
    assert.deepEqual(released.at(-1).files, ['preview.png']);
  }
  await task.shareConversationAsImage();
  assert.equal(task.activePaneSheet(), 'share');
  assert.equal(task.sharePreviewOpen, true);
});

test('reopening annotation during exit preserves both pending and already loaded images', async () => {
  const methods = ['clearMarking', 'startMarking', 'closeMarking', 'finishMarkingExit', 'markingOverlay'];
  let load;
  let sheet;
  const makeComposer = Function('annotationSource', 'imageDraftId', 'UiWindowPaneSheet',
    stripTypeScriptTypes(`${previewExit}\nclass Composer { ${methods.map(name => method(composer, name)).join('\n')} }`) +
    '\nreturn new Composer();');
  const editor = makeComposer(() => new Promise(resolve => { load = resolve; }), item => item.uri, options => { sheet = options; });
  editor.markingGeneration = 0;
  editor.markedSources = new Map();
  editor.markedStrokes = new Map();
  editor.images = [{ uri: 'first' }, { uri: 'second' }, { uri: 'third' }];
  const released = [];
  const pixels = name => ({ getImageInfo: async () => ({ size: { width: 1, height: 1 } }), release: () => { released.push(name); } });
  const first = editor.startMarking(editor.images[0]);
  load(pixels('first'));
  await first;
  editor.markingOverlay(editor.markingExit);
  sheet.onRequestClose();
  const second = editor.startMarking(editor.images[1]);
  windowTransitionCallback(sheet)(false);
  assert.deepEqual(released, ['first']);
  load(pixels('second'));
  await second;
  assert.equal(editor.marking, true);
  assert.equal(editor.markingTarget, 'second');

  editor.markingOverlay(editor.markingExit);
  sheet.onRequestClose();
  const third = editor.startMarking(editor.images[2]);
  load(pixels('third'));
  await third;
  windowTransitionCallback(sheet)(false);
  assert.deepEqual(released, ['first', 'second']);
  assert.equal(editor.markingTarget, 'third');
});

test('an attachment exit only clears the closed file and keeps a reopened attachment', () => {
  const methods = ['openDraftFilePreview', 'closeDraftFilePreview', 'finishDraftFileExit', 'draftFileOverlay'];
  let sheet;
  const editor = Function('UiWindowPaneSheet', stripTypeScriptTypes(
    `${previewExit}\nclass Composer { ${methods.map(name => method(composer, name)).join('\n')} }`) +
    '\nreturn new Composer();')(options => { sheet = options; });
  const first = { name: 'first' };
  const second = { name: 'second' };
  for (const replacement of [second, first, null]) {
    editor.openDraftFilePreview(first);
    editor.draftFileOverlay(editor.draftFileExit);
    sheet.onRequestClose();
    assert.equal(editor.draftFile, first);
    const finish = windowTransitionCallback(sheet);
    if (replacement !== null) {
      editor.openDraftFilePreview(replacement);
      editor.draftFileOverlay(editor.draftFileExit);
      sheet.onRequestClose();
    }
    finish(false);
    assert.equal(editor.draftFile, replacement);
    if (replacement !== null) {
      windowTransitionCallback(sheet)(false);
      assert.equal(editor.draftFile, null);
    }
  }
});

test('late project profile updates reveal Add Directory and refresh the default directory label', () => {
  const panel = source('components/projects/ProjectSettingsPanel');
  const build = method(panel, 'build');
  const gate = build.match(/if \(([^\n]*)\) \{\n\s*UiActionButton\(\{ label: this\.labels\.addDirectory/)[1];
  const label = build.match(/Text\(([^\n]+)\)\.fontSize\(UI_FONT_SECONDARY\)[^\n]*copyOption/)[1];
  const enabled = build.match(/label: this\.labels\.addDirectory, actionEnabled: ([^\n]+?), onAction:/)[1];
  const Panel = Function('projectCreationFolderName', stripTypeScriptTypes(`
    class Panel {
      ${method(panel, 'syncProfileState')}
      ${method(panel, 'directoryLabel')}
      renderDirectory() { return [${gate}, ${enabled}, ${label}]; }
    }
  `) + '\nreturn Panel;')(name => name);
  const settings = new Panel();
  Object.assign(settings, {
    create: true, projectKey: '', name: 'Example', directories: [], onChooseDirectory() {},
    initialize() {}, logSaveState() {}, store: { saving: false },
  });
  settings.syncProfileState();
  assert.deepEqual(settings.renderDirectory(), [false, true, '']);

  const store = settings.store;
  store.snapshot = { settingsVersion: 6, creationRoot: '/projects' };
  settings.syncProfileState();
  delete settings.store;
  assert.deepEqual(settings.renderDirectory(), [true, true, '/projects/Example']);

  settings.store = store;
  store.snapshot.creationRoot = '/work';
  store.saving = true;
  settings.syncProfileState();
  delete settings.store;
  assert.deepEqual(settings.renderDirectory(), [true, false, '/work/Example']);
});

test('plugin settings shows the chosen plugin and computer through the exit animation', async () => {
  assert.match(source('components/PluginSettingsSheet'),
    /Scroll\(this\.settingsScroller\) \{[\s\S]*?\n\s*\}[^\n]*\.align\(Alignment\.TopStart\)\s*\.attributeModifier\(paneSheetScroll\(this\.sheetScroll, this\.settingsScroller\)\)/);
  const panel = source('components/plugin-market/PluginMarketPanel');
  const body = method(panel, 'settingsBody');
  const overlay = method(panel, 'settingsBodyOverlay');
  const gate = body.match(/if \(([^\n]+)\) \{/)[1];
  const label = body.match(/Text\(([^\n]+)\)/)[1];
  const close = overlay.match(/onRequestClose: ([^\n]+),/)[1];
  const exit = overlay.match(/onExitFinished: ([^\n]+),/)[1];
  const Panel = Function(stripTypeScriptTypes(`
    class Panel {
      ${method(panel, 'computerName')}
      ${method(panel, 'run')}
      label() { return ${gate} ? ${label} : ''; }
      overlay() { return { onRequestClose: ${close}, onExitFinished: ${exit} }; }
    }
  `) + '\nreturn Panel;')();
  const settings = new Panel();
  settings.host = '';
  settings.hosts = [{ device: { deviceId: 'a', name: 'Laptop' } }, { device: { deviceId: 'b', name: 'Studio' } }];
  settings.workspace = {
    liveRow: (device, id) => device === 'b' && id === 'demo' ? { id, name: 'Demo', enabled: true } : undefined,
  };
  await settings.run('b', 'settings', 'demo');
  assert.equal(settings.label(), 'Demo · Studio');
  settings.hosts = settings.hosts.slice(1);
  assert.equal(settings.label(), 'Demo · Studio');
  const sheet = settings.overlay();
  sheet.onRequestClose();
  assert.equal(settings.settingsOpen, false);
  assert.equal(settings.label(), 'Demo · Studio');
  windowTransitionCallback(sheet)(false);
  assert.equal(settings.label(), '');
});

test('a window pane opens at half height by default and at its maximum when requested', () => {
  const pane = source('components/common/UiPaneSheet');
  const windowPane = source('components/common/UiWindowPaneSheet');
  const initial = pane.match(/@Prop initiallyExpanded: boolean = (false|true);/)?.[1] === 'true';
  const extent = source('components/common/PaneSheetExtent').split('export function paneSheetUsesEdgePan')[0]
    .replace(/^export /gm, '');
  const Pane = Function('window', stripTypeScriptTypes(extent + 'class Pane {' +
    method(pane, 'aboutToAppear') + method(pane, 'restExtent') + '}') + ';return Pane')({
    getLastWindow: () => Promise.resolve({ getWindowAvoidArea: () => ({ bottomRect: { height: 0 } }) }),
    AvoidAreaType: { TYPE_NAVIGATION_INDICATOR: 0 },
  });
  for (const [expand, expected] of [[initial, 400], [true, 736]]) {
    const panel = Object.assign(new Pane(), {
      expanded: false, initiallyExpanded: expand, paneExtent: 800,
      getUIContext: () => ({ getHostContext() {}, px2vp: size => size }),
      syncKeyboardGap() {}, effectiveKeyboardInset: () => 0, measuredExtent: () => 900,
    });
    panel.aboutToAppear();
    assert.equal(panel.restExtent(), expected);
  }
  assert.match(windowPane, /@Prop initiallyExpanded: boolean = false/);
  assert.match(windowPane, /initiallyExpanded: this\.initiallyExpanded/);
  assert.match(source('components/IncomingShareSurface'), /UiWindowPaneSheet\(\{[^\n]+initiallyExpanded: true/);
});
