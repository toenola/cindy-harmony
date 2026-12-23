import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const root = new URL('../entry/src/main/ets/', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8');

test('task and group conversations share the immersive title, composer, context sheet and jump control', () => {
  const navigation = read('components/ConversationNavigation.ets');
  assert.match(navigation, /enableComponentSafeArea: true/);
  assert.match(navigation, /IMMERSIVE_GRADIENT_BLUR/);
  assert.match(navigation, /@Prop embedded: boolean = false/);
  assert.match(navigation, /enableScrollEffect: !this\.embedded/);
  assert.match(navigation, /@Prop surface: ResourceColor = \$r\('app.color.task_detail_surface'\)/);
  const boundScrollers = navigation.match(/\.bindToScrollable\(([^)]+)\)/)[1];
  const scrollables = Function('return ' + boundScrollers);
  const scroller = {}, questionReadingScroller = {};
  assert.deepEqual(scrollables.call({ scroller }), [scroller]);
  assert.deepEqual(scrollables.call({ scroller, questionReadingScroller }), [scroller, questionReadingScroller]);
  assert.match(navigation, /glassUnderlay: FLOATING_GLASS_LEVEL/);
  const scaffold = read('components/ConversationScaffold.ets');
  assert.match(scaffold, /ConversationNavigation\(\{/);
  assert.match(scaffold, /JumpToLatestButton\(\{/);
  for (const page of ['TaskPage', 'chat/ChatWorkspace', 'chat/ChatResourceWorkspace']) {
    const source = read('pages/' + page + '.ets');
    for (const component of ['ConversationScaffold', 'ConversationHeaderSurface', 'TaskCenteredHeader',
      'ConversationHeaderButton', 'ConversationComposer', 'ConversationContextSheet']) {
      assert.ok(source.includes(component + '({'), page + ' uses ' + component);
    }
    assert.ok(source.includes('conversationContextSheetOptions('), page + ' shares sheet detents and dimming');
  }
});

test('group settings and topics use the rounded pane sheet with top-leading content', () => {
  const settings = read('components/chat/ChatSettingsPanel.ets');
  const cloud = read('pages/chat/ChatWorkspace.ets');
  const hosted = read('pages/chat/ChatResourceWorkspace.ets');
  for (const source of [settings, cloud, hosted]) {
    assert.match(source, /UiPaneSheet\(\{/);
  }
  assert.match(read('components/common/UiPaneSheet.ets'), /\.align\(Alignment.TopStart\)/);
  assert.match(cloud, /maxWidth: UI_CONVERSATION_SEGMENT_MAX_WIDTH/);
  assert.match(cloud, /topicScope = index/);
  assert.match(settings, /headerAction: \(\): void => this\.profileActions\(\)/);
  assert.match(settings, /checkedRow: this\.notificationSelected\('mentions'\)/);
  assert.match(settings, /UiListRow\(\{ label: chatActionStrings\(this.locale\).mentionAll,[\s\S]+?switchValue:/);
});

test('task creation source appears and disappears on the same navigation when parent state changes', () => {
  const navigation = read('components/ConversationNavigation.ets');
  const task = read('pages/TaskPage.ets');
  const bottomBar = navigation.match(/  private bottomBar\(\)[\s\S]+?^  \}/m)[0];
  const visibility = task.match(/  private taskCreationSourceShown\(\)[\s\S]+?^  \}/m)[0];
  const showBottom = task.match(/showBottom: ([^,]+),\s*bottomContent: \(\): void => this\.taskCreationSourceLink\(\)/)[1];
  assert.match(navigation, /@Prop showBottom: boolean/);
  assert.match(navigation, /bottomBuilder: this\.bottomBar\(\)/);
  assert.match(task, /bottomContent: \(\): void => this\.taskCreationSourceLink\(\)/);

  const create = Function('UI_TOUCH_TARGET_MIN', stripTypeScriptTypes(`
    class Navigation { ${bottomBar} }
    class Task {
      ${visibility}
      isTeammateConversation() { return false; }
      sync(nav) { nav.showBottom = ${showBottom}; }
    }
  `) + 'return [new Task(), new Navigation()];');
  const [page, nav] = create(44);
  let opened = 0;
  nav.bottomContent = () => { opened++; };
  const update = () => { page.sync(nav); return nav.bottomBar(); };
  assert.equal(update(), undefined);
  page.shownTaskCreationSource = { title: 'Delegated task' };
  const bottom = update();
  assert.equal(bottom.height, 44);
  bottom.builder();
  assert.equal(opened, 1);
  page.collabEmbedded = true;
  assert.equal(update(), undefined);
  page.collabEmbedded = false;
  assert.ok(update());
  page.shareSelectionActive = true;
  assert.equal(update(), undefined);
  page.shareSelectionActive = false;
  page.shownTaskCreationSource = undefined;
  assert.equal(update(), undefined);
});

test('the context sheet title is available in every application locale', () => {
  const resources = new URL('../entry/src/main/resources/', import.meta.url);
  const locales = readdirSync(resources, { withFileTypes: true })
    .filter(entry => entry.isDirectory() && (entry.name === 'base' || entry.name.includes('_') || entry.name.length === 2));
  assert.equal(locales.length, 13);
  for (const locale of locales) {
    const strings = JSON.parse(readFileSync(new URL(`${locale.name}/element/string.json`, resources), 'utf8')).string;
    const title = strings.find(entry => entry.name === 'conversation_context_title')?.value;
    assert.ok(title, locale.name);
    assert.notEqual(title, strings.find(entry => entry.name === 'v165_group_untitled_attachment')?.value, locale.name);
  }
});

test('dismissing either group settings sheet preserves an edited draft until discard is confirmed', async () => {
  const cases = [
    ['ChatSettingsPanel', 'requestClose', 'profileActions', 'profileChanged', 'busy', 'confirmingClose', 'showJoinRequests'],
    ['ChatHomePanel', 'requestHostSettingsClose', 'hostSettingsAction', 'hostNameChanged', 'hostBusy', 'confirmingHostSettingsClose', 'showHostJoinRequests'],
  ];
  for (const [component, close, actions, changed, busy, confirming, visibility] of cases) {
    const source = read(`components/chat/${component}.ets`);
    const closeMethod = source.match(new RegExp(`  private async ${close}\\(\\)[\\s\\S]+?^  \\}`, 'm'))[0];
    const actionsMethod = source.match(new RegExp(`^  ${actions}\\(\\)[\\s\\S]+?^  \\}`, 'm'))[0];
    const visibilityMethod = source.slice(source.indexOf('  private ' + visibility + '()')).match(/^[\s\S]+?^  \}/m)[0];
    let settle;
    let dialogs = 0;
    let feedback;
    const progress = { width: () => progress, height: () => progress, accessibilityText: text => { feedback = text; } };
    const sheet = Function('confirmGroupSettingsDiscard', 'LoadingProgress', 'UI_ICON_SIZE_STANDARD', '$r',
      stripTypeScriptTypes(`class Settings { ${closeMethod} ${actionsMethod} ${visibilityMethod} }`) + 'return new Settings();')(() => {
      dialogs++;
      return new Promise(resolve => { settle = resolve; });
    }, () => progress, 24, key => key);
    sheet.getUIContext = () => ({});
    sheet.settingsOpen = true;
    sheet.onClose = () => { sheet.settingsOpen = false; };
    sheet[changed] = () => true;

    sheet[busy] = true;
    await sheet[close]();
    sheet[actions]();
    assert.equal(sheet.settingsOpen, true);
    assert.equal(feedback, 'app.string.task_detail_saving');
    assert.equal(dialogs, 0);
    sheet[busy] = false;
    const pending = sheet[close]();
    assert.equal(sheet[confirming], true);
    await sheet[close]();
    assert.equal(dialogs, 1);
    settle(false);
    await pending;
    assert.equal(sheet.settingsOpen, true);

    const discard = sheet[close]();
    settle(true);
    await discard;
    assert.equal(sheet.settingsOpen, false);
  }
});

test('opening and closing hosted settings ignores absent names and equivalent surrounding whitespace', async () => {
  const source = read('components/chat/ChatHomePanel.ets');
  const methods = ['private hostNameChanged', 'hostSettingsAction', 'private async requestHostSettingsClose', 'private showHostJoinRequests']
    .map(name => source.slice(source.indexOf(`  ${name}()`)).match(/^[\s\S]+?^  \}/m)[0]);
  const readStr = read('core/tasks/TaskModels.ets').match(/^export function readStr[\s\S]+?^}/m)[0].replace('export ', '');
  let dialogs = 0;
  let saveActions = 0;
  const sheet = Function('confirmGroupSettingsDiscard', 'UiActionButton', 'chatActionStrings', 'UiActionKind',
    stripTypeScriptTypes(`${readStr}\nclass Settings { ${methods.join('\n')} }`) + 'return new Settings();')(
    async () => { dialogs++; return false; },
    () => { saveActions++; },
    () => ({ save: 'Save' }),
    { Primary: 'primary' },
  );
  sheet.version = 0;
  sheet.getUIContext = () => ({});
  sheet.hostAction = () => true;
  for (const [group, draft] of [[{}, ''], [{ name: '  Project  ' }, 'Project'], [{ name: 'Project' }, ' Project ']]) {
    sheet.host = { groupData: () => group };
    sheet.hostName = draft;
    sheet.settingsOpen = true;
    sheet.hostSettingsAction();
    await sheet.requestHostSettingsClose();
    assert.equal(sheet.settingsOpen, false);
  }
  assert.equal(saveActions, 0);
  assert.equal(dialogs, 0);
  sheet.hostName = 'Renamed';
  sheet.settingsOpen = true;
  sheet.hostSettingsAction();
  await sheet.requestHostSettingsClose();
  assert.equal(saveActions, 1);
  assert.equal(dialogs, 1);
  assert.equal(sheet.settingsOpen, true);
});

test('message area resizes from a keyboard or dock change follow the tail only when already there', () => {
  const source = read('components/ConversationScaffold.ets');
  const method = source.match(/^  private messageAreaChanged[\s\S]+?^  \}/m)[0];
  const scaffold = Function('Edge', stripTypeScriptTypes(`class Scaffold { ${method} }`) + 'return new Scaffold()')({ Bottom: 'bottom' });
  const moves = [];
  Object.assign(scaffold, { atLatest: true, onMessageAreaChange() {}, scroller: { scrollEdge: edge => moves.push(edge) } });
  const area = height => ({ width: 400, height });
  scaffold.messageAreaChanged(area(0), area(600));
  scaffold.messageAreaChanged(area(600), area(600));
  assert.deepEqual(moves, []);
  scaffold.messageAreaChanged(area(600), area(350));
  scaffold.messageAreaChanged(area(350), area(600));
  assert.deepEqual(moves, ['bottom', 'bottom']);
  scaffold.atLatest = false;
  scaffold.messageAreaChanged(area(600), area(300));
  assert.deepEqual(moves, ['bottom', 'bottom']);
});

test('passive group restore stays unread until there is a transcript interaction', async () => {
  const source = read('pages/chat/ChatResourceWorkspace.ets');
  const interaction = source.match(/^  private markTranscriptInteraction[\s\S]+?^  \}/m)[0];
  const markRead = source.match(/^  private async readVisible[\s\S]+?\) \{\} \}/m)
    ?? source.match(/^  private async readVisible[\s\S]+?(?=^  private )/m);
  const create = Function(stripTypeScriptTypes(`class Workspace { ${interaction} ${markRead[0]} }`) + 'return new Workspace()');
  const reads = [];
  const workspace = Object.assign(create(), {
    passiveRestore: true, atEnd: true, foreground: true, visibleIds: new Set(['new']),
    onRestoredInteraction: () => { reads.push('interaction'); },
    store: { markRead: (...args) => { reads.push(args); } },
  });
  await workspace.readVisible();
  assert.deepEqual(reads, []);
  workspace.markTranscriptInteraction();
  assert.deepEqual(reads, ['interaction', [['new'], true, true]]);
});
