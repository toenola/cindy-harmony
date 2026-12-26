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
  const settings = read('components/chat/settings/GroupSettingsSheet.ets');
  const cloud = read('pages/chat/ChatWorkspace.ets');
  const hosted = read('pages/chat/ChatResourceWorkspace.ets');
  for (const source of [settings, cloud, hosted]) {
    assert.match(source, /UiPaneSheet\(\{/);
  }
  assert.match(read('components/common/UiPaneSheet.ets'), /\.align\(Alignment.TopStart\)/);
  assert.match(cloud, /maxWidth: UI_CONVERSATION_SEGMENT_MAX_WIDTH/);
  assert.match(cloud, /topicScope = index/);
  assert.match(settings, /headerAction: \(\): void => this\.headerAction\(\)/);
  assert.match(settings, /headerLeading: \(\): void => this\.headerLeading\(\)/);
  assert.match(read('components/chat/settings/GroupSettingsHome.ets'), /GroupChoiceRow\(\{ label: \$r\('app\.string\.group169_notifications'\)/);
  assert.match(read('components/chat/settings/GroupManagePage.ets'),
    /group169_member_mention_all'\), switchValue: this\.data\.allowMemberMentionAll/);
  const panel = read('components/chat/ChatHomePanel.ets');
  assert.match(panel, /new CloudGroupSettings\(/);
  assert.match(panel, /new HostGroupSettings\(/);
  assert.equal(panel.match(/GroupSettingsSheet\(\{/g).length, 1);
  assert.match(panel, /if\(old\)\{this\.settingsOpen=false;/);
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

function settingsSheet() {
  const source = read('components/chat/settings/GroupSettingsSheet.ets');
  const names = ['private async requestClose', 'private draftChanged', 'private page', 'private back', 'private reachable',
    'private companion', 'private successor', 'private open', 'private returnHome', 'private sync', 'private canSave', 'private async save',
    'private async run', 'private act', 'headerAction'];
  const methods = names.map(name => source.slice(source.indexOf(`  ${name}(`)).match(/^[\s\S]+?^  \}/m)[0]);
  const model = read('components/chat/settings/GroupSettingsModel.ets');
  const helpers = ['groupSelf', 'groupOwnBots', 'groupMembership', 'groupSettingsConflict', 'groupSettingsErrorCode']
    .map(name => model.match(new RegExp(`^export function ${name}\\([\\s\\S]+?^}`, 'm'))[0].replace('export ', ''));
  const seen = { dialogs: 0, saves: [], feedback: undefined, settle: undefined, closed: 0 };
  const progress = { width: () => progress, height: () => progress, accessibilityText: text => { seen.feedback = text; } };
  const sheet = Function('confirmGroupSettingsDiscard', 'LoadingProgress', 'UI_ICON_SIZE_STANDARD', '$r', 'UiActionButton', 'UiActionKind',
    stripTypeScriptTypes(`class GroupMembership { canLeave = false; mustTransfer = false; mustDissolve = false; candidates = []; }
      class ChatHttpError extends Error {}
      ${helpers.join('\n')}\nclass Settings { ${methods.join('\n')} }`) + 'return new Settings();')(
    () => { seen.dialogs++; return new Promise(resolve => { seen.settle = resolve; }); },
    () => progress, 24, key => key, options => { seen.saves.push(options.actionEnabled); }, { Primary: 'primary' });
  const person = (id, role, extra = {}) => ({ id, role, bot: false, own: false, self: false, assistant: false, nickname: '', ...extra });
  const data = { name: 'Project', topic: '', description: '', serverBacked: true, manager: true, writable: true, selfWritable: true,
    archived: false, dissolved: false, revision: 7,
    canInviteBots: true, support: { profile: true, ownBots: true, joinControl: true },
    members: [person('me', 'owner', { self: true, nickname: 'Ada' }), person('guest', 'member'), person('lead', 'admin'),
      person('bot', 'member', { bot: true, own: true })] };
  Object.assign(sheet, { data, pages: [], error: '', busy: false, confirming: false, memberId: '', successorId: '',
    source: { read: () => sheet.next ?? data, candidates: () => [] },
    getUIContext: () => ({ getFocusController: () => ({ clearFocus() {} }) }), onClose: () => { seen.closed++; } });
  sheet.errorMessage = error => error.message;
  return { sheet, seen, data };
}

test('leaving an edited group settings page keeps the draft until discard is confirmed', async () => {
  for (const [page, field] of [['edit', 'name'], ['edit', 'topic'], ['edit', 'description'], ['profile', 'nickname']]) {
    const { sheet, seen } = settingsSheet();
    sheet.open(page);
    sheet[field] = 'Changed';

    sheet.busy = true;
    await sheet.requestClose();
    sheet.headerAction();
    assert.equal(sheet.page(), page);
    assert.equal(seen.feedback, 'app.string.task_detail_saving');
    assert.equal(seen.dialogs, 0);

    sheet.busy = false;
    const pending = sheet.requestClose();
    await sheet.requestClose();
    assert.equal(seen.dialogs, 1);
    seen.settle(false);
    await pending;
    assert.equal(sheet.page(), page);
    assert.equal(sheet[field], 'Changed');

    const discard = sheet.requestClose();
    seen.settle(true);
    await discard;
    assert.equal(sheet.page(), 'home');
    assert.equal(seen.closed, 0);
  }
});

test('the close button leaves group settings from any page but still asks before dropping a draft', async () => {
  const { sheet, seen } = settingsSheet();
  sheet.open('manage');
  sheet.open('joinRequests');
  await sheet.requestClose(true);
  assert.equal(seen.closed, 1);

  const edited = settingsSheet();
  edited.sheet.open('edit');
  edited.sheet.name = 'Renamed';
  const kept = edited.sheet.requestClose(true);
  edited.seen.settle(false);
  await kept;
  assert.equal(edited.seen.closed, 0);
  assert.equal(edited.sheet.page(), 'edit');
  const dropped = edited.sheet.requestClose(true);
  edited.seen.settle(true);
  await dropped;
  assert.equal(edited.seen.closed, 1);
  assert.match(read('components/chat/settings/GroupSettingsSheet.ets'),
    /onHeaderClose: \(\): void => \{ void this\.requestClose\(true\); \}/);
});

test('a settings page opens at its top and going back returns to where the previous page was left', () => {
  const source = read('components/common/UiPaneSheet.ets');
  const method = source.match(/^  private restoreContentPosition[\s\S]+?^  \}/m)[0];
  const pane = Function('PaneSheetLayoutCallback', stripTypeScriptTypes(`class Pane { ${method} }`) + 'return new Pane();')(
    class { constructor(run) { this.run = run; } });
  let offset = 0;
  const frames = [];
  Object.assign(pane, { contentDepth: 0, shownDepth: 0, contentOffsets: [], mounted: true,
    bodyScroller: { currentOffset: () => ({ yOffset: offset }), scrollTo: options => { offset = options.yOffset; } },
    getUIContext: () => ({ postFrameCallback: callback => frames.push(callback) }) });
  const show = depth => {
    pane.contentDepth = depth;
    pane.restoreContentPosition();
    while (frames.length) frames.shift().run();
    return offset;
  };
  offset = 320;
  assert.equal(show(1), 0);
  offset = 90;
  assert.equal(show(2), 0);
  assert.equal(show(1), 90);
  assert.equal(show(0), 320);
  assert.equal(show(1), 0);
  assert.equal(show(0), 320);
  assert.match(read('components/chat/settings/GroupSettingsSheet.ets'), /contentDepth: this\.pages\.length/);
});

test('opening and closing group editing ignores absent names and equivalent surrounding whitespace', async () => {
  for (const [name, draft] of [['', ''], ['  Project  ', 'Project'], ['Project', ' Project ']]) {
    const { sheet, seen, data } = settingsSheet();
    data.name = name;
    sheet.open('edit');
    sheet.name = draft;
    sheet.headerAction();
    await sheet.requestClose();
    assert.equal(sheet.page(), 'home');
    assert.deepEqual(seen.saves, []);
    assert.equal(seen.dialogs, 0);
  }
  const { sheet, seen } = settingsSheet();
  sheet.open('edit');
  sheet.name = 'Renamed';
  sheet.headerAction();
  sheet.name = ' ';
  sheet.headerAction();
  assert.deepEqual(seen.saves, [true, false]);
});

test('group settings go back one page at a time and leave pages that are no longer allowed', async () => {
  const { sheet, seen, data } = settingsSheet();
  sheet.open('manage');
  sheet.open('joinRequests');
  await sheet.requestClose();
  assert.equal(sheet.page(), 'manage');
  await sheet.requestClose();
  assert.equal(sheet.page(), 'home');
  assert.equal(seen.closed, 0);
  await sheet.requestClose();
  assert.equal(seen.closed, 1);

  sheet.open('companion', 'bot');
  assert.equal(sheet.page(), 'companion');
  sheet.next = { ...data, members: data.members.filter(member => member.id !== 'bot') };
  sheet.sync();
  assert.equal(sheet.page(), 'home');

  sheet.open('manage');
  sheet.next = { ...data, manager: false };
  sheet.sync();
  assert.equal(sheet.page(), 'home');
});

test('losing the computer connection keeps the group draft and only disables saving', async () => {
  const { sheet, seen, data } = settingsSheet();
  sheet.open('edit');
  sheet.name = 'Renamed';
  sheet.next = { ...data, writable: false };
  sheet.sync();
  sheet.headerAction();
  assert.equal(sheet.page(), 'edit');
  assert.equal(sheet.name, 'Renamed');
  sheet.next = data;
  sheet.sync();
  sheet.headerAction();
  assert.deepEqual(seen.saves, [false, true]);
});

test('only a version conflict lets the next save replace the version read when editing began', async () => {
  const { sheet, data } = settingsSheet();
  const sent = [];
  let failure = 'NETWORK_FAILED';
  sheet.source.perform = async (type, input) => { sent.push([type, input]); if (failure) throw new Error(failure); };
  sheet.open('edit');
  sheet.name = 'Renamed';
  sheet.next = { ...data, revision: 8 };
  sheet.sync();
  await sheet.save();
  await sheet.save();
  failure = '[INVALID_PARAMS] PRECONDITION_FAILED';
  await sheet.save();
  assert.equal(sheet.page(), 'edit');
  assert.equal(sheet.name, 'Renamed');
  failure = '';
  await sheet.save();
  const pinned = ['update', { name: 'Renamed', expectedRevision: 7 }];
  assert.deepEqual(sent, [pinned, pinned, pinned, ['update', { name: 'Renamed' }]]);
  assert.equal(sheet.page(), 'home');
});

function hostedSettings(group, actions) {
  const strip = source => stripTypeScriptTypes(source.replace(/^import [\s\S]+?;$/gm, '').replace(/^export (type|interface) /gm, '$1 ').replace(/^export /gm, ''));
  const tasks = read('core/tasks/TaskModels.ets');
  const readers = ['recordOrEmpty', 'readStr', 'readNum']
    .map(name => tasks.match(new RegExp(`^export function ${name}\\([\\s\\S]+?^}`, 'm'))[0].replace('export ', ''));
  const join = read('core/chat/ChatJoinControl.ets').match(/^export function hostedJoinControlAvailable[\s\S]+?^}/m)[0].replace('export ', '');
  const sent = [];
  const host = { groupId: 'group', error: '', resource: actions ? { actions } : {}, groupData: () => group,
    perform: async (action, input) => { sent.push([action, input]); } };
  const settings = Function('host', '$r', stripTypeScriptTypes(readers.join('\n') + '\n' + join) + `
    class TeammateRosterEntry {}
    const hostedJoinPolicy = () => undefined;
    ${strip(read('core/chat/ChatMemberAvatar.ets'))}
    ${strip(read('components/chat/settings/GroupSettingsModel.ets'))}
    ${strip(read('components/chat/settings/HostGroupSettings.ets'))}
    return new HostGroupSettings(host, 'mac', () => true, () => [], () => []);`)(host, key => key);
  return { settings, host, sent };
}

const hostedGroup = (role, extra = {}) => ({ name: 'Project', serverBacked: true, revision: 5, archived: false,
  supportsSettingsManagement: true, supportsGroupLeave: true, supportsDissolve: true, supportsMemberRemoval: true, supportsOwnBotRemoval: true,
  supportsNotificationSettings: true, notificationMode: 'all', supportsJoinControl: true, supportsGroupAssistant: true,
  supportsAssistantManagement: true, assistantEnabled: true, assistantComputers: [{ id: 'mac', name: 'Mac' }], canInviteBots: true,
  round: { status: 'running', speakers: [{ botId: 'local-bot' }] },
  members: [{ botId: 'me', actorId: 'me', actorKind: 'human', isSelf: true, isOwned: true, role },
    { botId: 'local-bot', actorId: 'bot', actorKind: 'bot', isOwned: true, role: 'member' },
    { botId: 'other', actorId: 'other', actorKind: 'human', isOwned: false, role: role === 'owner' ? 'member' : 'owner' }], ...extra });

test('hosted group entries follow declared support and role when the computer sends no action list', () => {
  const shown = (group, actions) => {
    const data = hostedSettings(group, actions).settings.read();
    return { data, on: Object.keys(data.support).filter(key => data.support[key]) };
  };
  const owner = shown(hostedGroup('owner'));
  assert.equal(owner.data.writable, true);
  assert.equal(owner.data.canInviteBots, true);
  for (const entry of ['rename', 'inviteBots', 'notifications', 'computers', 'removeMember', 'removeOwnBot', 'joinControl',
    'assistant', 'archive', 'leave', 'dissolve']) assert.ok(owner.on.includes(entry), entry);
  assert.deepEqual(owner.data.members.map(member => member.answering), [false, true, false]);

  const member = shown(hostedGroup('member'));
  assert.equal(member.data.manager, false);
  for (const entry of ['inviteBots', 'joinControl', 'archive']) assert.ok(!member.on.includes(entry), entry);
  assert.ok(member.on.includes('leave'));
  assert.ok(!shown(hostedGroup('admin')).on.includes('archive'));

  const flags = { supportsGroupLeave: 'leave', supportsDissolve: 'dissolve', supportsMemberRemoval: 'removeMember',
    supportsOwnBotRemoval: 'removeOwnBot', supportsNotificationSettings: 'notifications', assistantComputers: 'computers',
    supportsGroupAssistant: 'assistant', supportsJoinControl: 'joinControl', supportsSettingsManagement: 'archive' };
  for (const [flag, entry] of Object.entries(flags)) {
    assert.ok(!shown(hostedGroup('owner', { [flag]: undefined })).on.includes(entry), flag);
  }

  const archived = shown(hostedGroup('owner', { archived: true }));
  assert.equal(archived.data.writable, false);
  for (const entry of ['leave', 'dissolve']) assert.ok(archived.on.includes(entry), entry);
  for (const entry of ['inviteBots', 'removeOwnBot', 'joinControl']) assert.ok(!archived.on.includes(entry), entry);

  const local = shown({ name: 'Local', serverBacked: false, members: [{ botId: 'local-bot', name: 'Bot' }], round: { speakers: [] } });
  assert.equal(local.data.writable, true);
  assert.deepEqual(local.on, ['rename', 'speakingMode']);

  const disabled = shown(hostedGroup('owner'), [{ id: 'leave', disabled: true }, { id: 'dissolve' }]);
  assert.ok(!disabled.on.includes('leave'));
  assert.ok(disabled.on.includes('dissolve'));
  assert.ok(disabled.on.includes('notifications'));
});

test('hosted settings go read-only while the computer is offline and keep an edited version when saving', async () => {
  const { settings, host, sent } = hostedSettings(hostedGroup('owner'));
  host.error = 'SOURCE_OFFLINE';
  const offline = settings.read();
  assert.equal(offline.manager, true);
  assert.equal(offline.writable, false);
  await settings.perform('update', { name: 'Renamed', expectedRevision: 3 });
  await settings.perform('update', { responseMode: 'all' });
  assert.deepEqual(sent, [['update', { name: 'Renamed', expectedRevision: 3 }], ['update', { replyMode: 'all', expectedRevision: 5 }]]);
});

test('a sole group owner hands the group to a person before leaving, administrators first', () => {
  const { sheet, data } = settingsSheet();
  sheet.open('transferLeave');
  assert.equal(sheet.page(), 'transferLeave');
  assert.equal(sheet.successor(), 'lead');
  sheet.successorId = 'bot';
  assert.equal(sheet.successor(), 'lead');
  sheet.successorId = 'guest';
  assert.equal(sheet.successor(), 'guest');
  sheet.next = { ...data, members: data.members.filter(member => member.self || member.bot) };
  sheet.sync();
  assert.equal(sheet.page(), 'home');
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
    timelineScroll: { readIds: ids => Array.from(ids) },
    onRestoredInteraction: () => { reads.push('interaction'); },
    store: { markRead: (...args) => { reads.push(args); } },
    updateMentionRead() {},
  });
  await workspace.readVisible();
  assert.deepEqual(reads, []);
  workspace.markTranscriptInteraction();
  assert.deepEqual(reads, ['interaction', [['new'], true, true]]);
});

test('segmented activation skips the selected and disabled labels and allows available labels', () => {
  const segmented = read('components/common/UiSegmented.ets');
  const method = segmented.match(/^  private activate\([\s\S]+?^  \}/m)[0];
  const create = Function(stripTypeScriptTypes('class Segmented {' + method + '}') + 'return new Segmented();');
  const activations = [];
  const view = Object.assign(create(), { selectedIndex: 0, disabledIndexes: [2],
    onSelectionChange: index => activations.push(index) });
  view.activate(0);
  view.activate(2);
  view.activate(1);
  view.selectedIndex = 1;
  view.activate(1);
  assert.deepEqual(activations, [1]);
});
