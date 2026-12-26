import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/core/' + path + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '');
const models = read('resources/ResourceModels');
const makeRuntime = Function('setTimeout', 'clearTimeout', 'Date', stripTypeScriptTypes(
  'const recordOrEmpty = value => value ?? {}; const readStr = (row,key) => typeof row[key] === "string" ? row[key] : "";' +
  'const readNum = (row,key,fallback) => typeof row[key] === "number" ? row[key] : fallback; class TeammateRosterEntry {}\n' +
  models + read('chat/HomeGroupRows') + read('chat/ChatResourceAdapter') + read('chat/HomeGroupDirectory') + read('chat/HomeGroupSnapshot')) +
  ';return {HomeGroupDirectory, HomeGroupSnapshot, HomeGroupRow, hostedGroupRow, homeGroups, mergeHomeGroups, HomeCompanionOrder, orderHomeCompanions, groupAvatarSlots, homeSearchNeedle, matchesHomeGroup}');
const runtime = makeRuntime(setTimeout, clearTimeout, Date);

function group(id, name, ts, member = 'Ada') {
  return { ref: { collectionId:'bot-groups', kind:'bot-group', id }, revision:'1',
    display:{ title:name, timestamp:ts, lastReadAt:1, lastReplyAt:2, avatar:{kind:'image',value:'https://example.com/group.png'} },
    links:[{ rel:'member', label:member, target:{kind:'resource',ref:{collectionId:'teammates',kind:'bot',id:'ada'}} }] };
}

test('home groups page through the owned host directory, preserve identity, and deduplicate cloud mirrors',async()=>{
  const calls=[];
  let rows=[];
  const directory=new runtime.HomeGroupDirectory(async(device,channel,[request])=>{
    calls.push([device,channel,request.cursor]);
    return {collectionId:'bot-groups',items:[request.cursor ? group('same','Mirror',50) : group('native','Dev',20)],
      nextCursor:request.cursor ? '' : 'next'};
  },result=>{rows=result});
  directory.reconcile(['computer'],'en');
  await new Promise(setImmediate);
  assert.deepEqual(calls,[['computer','maker:remote-resources:list',undefined],['computer','maker:remote-resources:list','next']]);
  const cloud=runtime.homeGroups([],[{id:'same',kind:'group',name:'Cloud'}],[{roomId:'same',text:'Ada: Cloud reply',unread:3,mentioned:true,timestamp:80}],'');
  const twin=Object.assign(new runtime.HomeGroupRow(),rows[0],{deviceId:'other'});
  const result=runtime.mergeHomeGroups([...rows,twin],cloud,'');
  const native=runtime.mergeHomeGroups(rows,cloud,'Ａｄａ')[0];
  assert.deepEqual([native.id,native.deviceId,native.unread,native.picture],['native','computer',1,'https://example.com/group.png']);
  assert.deepEqual(result.map(row=>[row.id,row.deviceId,row.unread,row.mentioned]),[['native','computer',1,false],['same','',3,true]]);
  const order=result.map(row=>new runtime.HomeCompanionOrder(row.key(),row.deviceId?1:0,row.timestamp,true));
  order.push(new runtime.HomeCompanionOrder('companion',0,40));
  assert.deepEqual(runtime.orderHomeCompanions(order),['companion',native.key(),cloud[0].key()]);
  directory.reconcile([],'en');
  assert.equal(rows.length,2);
  directory.remove('computer');
  assert.deepEqual(rows,[]);
});

test('group avatars keep iOS front-left back ordering and limit the orbit to five members',()=>{
  const slots=runtime.groupAvatarSlots;
  assert.deepEqual(slots(0,36,26),[]);
  assert.deepEqual(slots(2,36,26).map(s=>[s.index,s.size,s.x,s.y,s.ring]),[[1,26,0,0,0],[0,26,6,6,2]]);
  assert.deepEqual([3,4,8].map(n=>slots(n,44,30).map(s=>[s.index,Math.round(s.size*10)])),
    [[[2,224],[1,224],[0,224]],[[3,202],[2,202],[1,202],[0,202]],[[4,180],[3,180],[2,180],[1,180],[0,180]]]);
});

function fakeDirectoryClock() {
  let now = 100;
  let sequence = 0;
  const timers = new Map();
  const runtime = makeRuntime((run,delay) => { timers.set(++sequence,{at:now+delay,run});return sequence },
    id => timers.delete(id), {now:() => now});
  return {runtime, timers, async advance(ms) {
    now += ms;
    for (const [id, timer] of timers) if (timer.at <= now) { timers.delete(id);timer.run() }
    await new Promise(setImmediate);
  }};
}

test('host changes coalesce before and during a read, and malformed pages retry at the backoff deadline', async()=>{
  const {runtime, advance} = fakeDirectoryClock();
  const calls = [];
  let rows = [];
  const directory = new runtime.HomeGroupDirectory(() => {
    const gate = Promise.withResolvers();calls.push(gate);return gate.promise;
  }, result=>{rows=result});
  const valid = {collectionId:'bot-groups',items:[group('valid','Build',10)]};
  directory.reconcile(['pc'],'en');
  calls[0].resolve(valid);
  await advance(0);
  for(let i=0;i<10;i++) directory.changedOnHost('pc','en');
  await advance(249);
  assert.equal(calls.length,1);
  await advance(1);
  assert.equal(calls.length,2);
  for(let i=0;i<10;i++) directory.changedOnHost('pc','en');
  await advance(500);
  assert.equal(calls.length,2);
  calls[1].resolve({collectionId:'bot-groups'});
  await advance(0);
  assert.equal(rows[0].id,'valid');
  for(let i=0;i<10;i++) directory.reconcile(['pc'],'en');
  await advance(899);
  assert.equal(calls.length,2);
  await advance(1);
  assert.equal(calls.length,3);
  calls[2].resolve({collectionId:'bot-groups',items:[]});
  await advance(0);
  assert.deepEqual(rows,[]);
});

test('cold cache restores the scoped minimal roster before any network read and clears in write order', async()=>{
  const store = new Map();
  const storage = {async get(key,fallback){return store.get(key)??fallback},async put(key,value){store.set(key,value)},
    async delete(key){store.delete(key)},async flush(){}};
  const old = new Map([['home.hostedGroups.v1','old snapshot'],['other.preference','keep']]);
  const deleted = [];
  const legacy = {async get(key,fallback){return old.get(key)??fallback},async remove(key){deleted.push(key);old.delete(key)}};
  const cache = new runtime.HomeGroupSnapshot();
  await cache.init(storage,legacy);
  const source = Object.assign(new runtime.HomeGroupRow(),{id:'group',deviceId:'pc',title:'Build',picture:'https://example.com/avatar?transient=1',subtitle:'unnecessary',working:true});
  cache.save('owner/relay',[source]);
  await new Promise(setImmediate);
  const reloaded = new runtime.HomeGroupSnapshot();
  await reloaded.init(storage,legacy);
  assert.deepEqual(deleted,['home.hostedGroups.v1']);
  assert.deepEqual([...old],[['other.preference','keep']]);
  assert.deepEqual(reloaded.restore('owner/other-relay'),[]);
  let rows = [];
  const directory = new runtime.HomeGroupDirectory(()=>assert.fail('cold restore cannot fetch'), result=>{rows=result});
  directory.restore(reloaded.restore('owner/relay'));
  assert.deepEqual(rows.map(row=>[row.id,row.title,row.picture,row.subtitle,row.working]),[['group','Build','','',false]]);
  cache.save('owner/relay',[Object.assign(source,{title:'new name'})]);
  await cache.clear();
  assert.equal(store.size,0);
});

test('known offline hides the cached group, reconnect reveals it before refresh, and removal prunes it',async()=>{
  const taskStore=read('tasks/TaskStore');
  const confirmed=taskStore.match(/  confirmedComputerOffline\(.*?[\s\S]*?\n  }/)[0];
  const page=readFileSync(new URL('../entry/src/main/ets/pages/TaskListPage.ets',import.meta.url),'utf8');
  const reconcile=page.match(/  private reconcileGroupDirectory\(\)[\s\S]*?\n  }/)[0];
  const confirmedOnline=taskStore.match(/  confirmedComputerOnline\(.*?[\s\S]*?\n  }/)[0];
  const tasks=Function(stripTypeScriptTypes('class Tasks {'+confirmed+confirmedOnline+'}')+';return new Tasks()')();
  const host={deviceId:'pc',remoteControlEnabled:true,online:false};
  Object.assign(tasks,{devices:new Map([['pc',host]]),deviceList:[host],directoryRevision:0,connectionDeviceEvidence:new Set()});
  const stored=Object.assign(new runtime.HomeGroupRow(),{id:'group',deviceId:'pc',title:'Cached'});
  const viewed=new Map([['owner',['pc','group']]]);
  const app={tasks,auth:{cacheAccountId:'owner'},taskListPreferences:{
    read:()=>({lastGroupViewed:viewed}),rememberGroupView:owner=>viewed.delete(owner),
  },homeGroupCacheScope:'owner/route',homeGroupSnapshot:{restore:()=>[stored]}};
  const visible=page.match(/  private refreshGroupMap\([\s\S]*?\n  }/)[0];
  const canOpen=page.match(/  private canOpenDrawerGroupHost\([\s\S]*?\n  }/)[0];
  const toasts=[];
  const view=Function('AppServices','AppConfig','mergeHomeGroups','uiToast','$r',stripTypeScriptTypes('class View {'+reconcile+visible+canOpen+'}')+';return new View()')(
    {instance:app},{locale:'en'},runtime.mergeHomeGroups,(_context,label)=>toasts.push(label),key=>key);
  view.getUIContext=()=>null;
  view.cloudGroups=[];
  const calls=[];
  const persisted=[];
  const fresh=Promise.withResolvers();
  view.groupHosts=()=>host.online?['pc']:[];
  view.hostedGroups=[];
  view.groupDirectory=new runtime.HomeGroupDirectory(async device=>{
    calls.push(device);return fresh.promise;
  },(rows,persist)=>{view.hostedGroups=rows;view.refreshGroupMap();if(persist)persisted.push(rows.map(row=>row.title))});
  view.reconcileGroupDirectory();
  assert.deepEqual([...view.visibleGroupMap.values()].map(row=>row.title),['Cached']);
  assert.equal(view.canOpenDrawerGroupHost('pc'),false);
  assert.deepEqual(toasts,['app.string.sys_connecting']);
  tasks.connectionDeviceEvidence.add('pc');
  view.reconcileGroupDirectory();
  assert.equal(view.visibleGroupMap.size,0);
  assert.deepEqual(view.hostedGroups.map(row=>row.title),['Cached']);
  assert.equal(view.canOpenDrawerGroupHost('pc'),false);
  assert.equal(toasts.at(-1),'app.string.v138_offline');
  assert.deepEqual(persisted,[]);
  assert.deepEqual(viewed.get('owner'),['pc','group']);
  assert.deepEqual(calls,[]);
  let restored=false;
  view.restoreHostedGroupWhenOnline=()=>{restored ||= tasks.confirmedComputerOnline('pc')};
  const hiddenIndex=view.visibleGroupMap;
  view.reconcileGroupDirectory();
  assert.equal(view.visibleGroupMap,hiddenIndex);
  assert.equal(restored,false);
  host.online=true;
  view.reconcileGroupDirectory();
  assert.deepEqual([...view.visibleGroupMap.values()].map(row=>row.title),['Cached']);
  assert.deepEqual(view.groupOnlineDevices,['pc']);
  assert.equal(restored,true);
  assert.equal(view.canOpenDrawerGroupHost('pc'),true);
  assert.deepEqual(calls,['pc']);
  fresh.resolve({collectionId:'bot-groups',items:[group('group','Fresh',1)]});
  await new Promise(setImmediate);
  assert.deepEqual([...view.visibleGroupMap.values()].map(row=>row.title),['Fresh']);
  host.online=false;
  tasks.deviceList=[];
  tasks.directoryRevision++;
  view.reconcileGroupDirectory();
  assert.deepEqual(view.hostedGroups,[]);
  assert.deepEqual(persisted,[['Fresh'],[]]);
  assert.equal(viewed.has('owner'),false);
});

test('drawer search keeps matching companions ahead of pinned or newer groups',()=>{
  const page=readFileSync(new URL('../entry/src/main/ets/pages/TaskListPage.ets',import.meta.url),'utf8');
  const keys=page.match(/  private companionGroupKeys\([\s\S]*?\n  }/)[0];
  const view=Function('HomeCompanionOrder','orderHomeCompanions','conversationPins','homeSearchNeedle','matchesHomeGroup','AppConfig',
    stripTypeScriptTypes('class View {'+keys+'}')+';return new View()')(
    runtime.HomeCompanionOrder,runtime.orderHomeCompanions,{time:id=>id==='pinnedGroup'?200:id==='pinnedCompanion'?100:0},runtime.homeSearchNeedle,runtime.matchesHomeGroup,{locale:'en'});
  const group=new runtime.HomeGroupRow();
  Object.assign(group,{id:'pinnedGroup',title:'Build',timestamp:400});
  const newer=Object.assign(new runtime.HomeGroupRow(),{id:'newerGroup',title:'Build updates',timestamp:500});
  Object.assign(view,{pinRevision:1,teammateKey:row=>row.id,visibleGroupMap:new Map([[newer.key(),newer],[group.key(),group]]),
    visibleTeammates:[{id:'recent',name:'Build helper',timestamp:200},{id:'pinnedCompanion',name:'Build partner',timestamp:50},
      {id:'other',name:'Unrelated',preview:'Build',timestamp:900}]});
  assert.deepEqual(view.companionGroupKeys('ＢＵＩＬＤ'),['pinnedCompanion','recent',group.key(),newer.key()]);
  group.subtitle='Release';
  group.members=[{name:'Ada'}];
  assert.deepEqual(view.companionGroupKeys('release'),[group.key()]);
  assert.deepEqual(view.companionGroupKeys('Ａｄａ'),[group.key()]);
});

test('group layouts fit inside the companion strip diameter',()=>{
  for(const [diameter,duo] of [[44,30],[50,50*26/36]]) {
  assert.equal(runtime.groupAvatarSlots(1,diameter,duo)[0].size,diameter);
  for (const count of [2,3,4,5]) {
    const slots=runtime.groupAvatarSlots(count,diameter,duo);
    assert.equal(slots.length,count);
    for(const {size, x, y, ring} of slots) {
      assert.ok(x>=0 && y>=0 && x+size+ring*2<=diameter && y+size+ring*2<=diameter);
    }
  }
  }
});

test('drawer groups and partners share a row with the host, preview and group attention in their proper slots', async () => {
  const page = readFileSync(new URL('../entry/src/main/ets/pages/TaskListPage.ets', import.meta.url), 'utf8');
  const builders = ['drawerCompanionEntry', 'teammateIdentityRow', 'drawerGroupRow'].map(name =>
    page.match(new RegExp('  ' + name + '\\([\\s\\S]*?\\n  }'))[0]);
  const rows = [];
  const deck = Function('DrawerCompanionRow', 'ResponseType', 'conversationPins', '$r', 'homeTeammateKey',
    stripTypeScriptTypes(`class Drawer {\n${builders.join('\n')}\n}`) + '\nreturn new Drawer()')(
    props => { rows.push(props); return { bindContextMenu() {} }; }, { LongPress: 1 }, { time: () => 0 }, key => key, () => 'partner');
  const hostedSource = group('hosted', 'Build', 1);
  Object.assign(hostedSource.display, { subtitle: 'Ada', preview: 'Ada: Ready\nfor review' });
  const hosted = runtime.hostedGroupRow('pc', hostedSource, 'en');
  const cloudRoom = { id: 'cloud', kind: 'group', name: 'Cloud' };
  const [cloud] = runtime.homeGroups([], [cloudRoom], [
    { roomId: 'cloud', text: 'Bob: Shipping today', unread: 2, mentioned: true, timestamp: 2 },
  ], '');
  const teammate = { name: 'Ada', deviceId: 'pc', session: { id: 'session' }, preview: 'I am available' };
  const opened = [];
  Object.assign(deck, {
    visibleGroupMap: new Map([[cloud.key(), cloud], [hosted.key(), hosted]]),
    visibleTeammateByKey: new Map([['partner', teammate]]),
    companionDeviceLabel: () => 'eno-work',
    teammateRunning: () => false,
    groupOnlineDevices: [], visibleTeammates: [], partnerAlerts: [], partnerDone: [],
    teammateAvatarOnline: () => true, teammateOfflineDeviceIds: () => [],
    teammateStatusLabel: () => '',
    pinnedTeammates: [],
    teammateKey: () => 'partner', openThreadKeys: [], threadsAvailable: () => true,
    companionMenu() {},
    drawerGroupBadge: ({ row }) => [row.unread, row.mentioned],
    openDrawerGroup: row => opened.push(row.id),
  });
  deck.teammateRow = binding => deck.teammateIdentityRow(binding);
  for (const key of ['partner', hosted.key(), cloud.key()]) deck.drawerCompanionEntry(key);
  assert.deepEqual(rows.map(({ title, deviceLabel, preview }) => [title, deviceLabel, preview]), [
    ['Ada', 'eno-work', 'I am available'],
    ['Build', 'eno-work', 'Ada: Ready for review'],
    ['Cloud', '', 'Bob: Shipping today'],
  ]);
  assert.deepEqual(rows[2].badge(), [2, true]);
  rows[1].onOpen();
  rows[2].onOpen();
  assert.deepEqual(opened, ['hosted', 'cloud']);

  for (const [summary, failures] of [[[], new Set()], [[{ roomId: 'cloud', text: '' }], new Set()], [[], new Set(['cloud'])]]) {
    const [updated] = runtime.homeGroups([], [cloudRoom], summary, '', failures);
    deck.visibleGroupMap.set(updated.key(), updated);
    deck.drawerCompanionEntry(updated.key());
  }
  assert.deepEqual(rows.slice(-3).map(row => row.preview), [
    '', 'app.string.v165_group_no_messages', 'app.string.v165_group_preview_unavailable',
  ]);
  const makeSummary = Function('TeammateRosterEntry', 'chatDisplayName',
    stripTypeScriptTypes(read('chat/ChatMemberAvatar') + read('chat/ChatConversationSummary')) + ';return chatConversationSummary;');
  const summarize = makeSummary(class {}, (_snapshot, _id, name) => name);
  const snapshotWithAvatar = { room: cloudRoom, messages: [], members: [
    { id: 'cindy', name: 'Cindy', state: 'joined', assistant: true },
    { id: 'ada', name: 'Ada', state: 'joined', avatar: 'https://example.com/ada.png', groupAvatar: 'https://example.com/group-ada.png' },
    { id: 'bob', name: 'Bob', state: 'joined', avatar: 'cindy://avatar/preset/dash' },
  ] };
  const summary = summarize(snapshotWithAvatar, 'me', () => '');
  assert.deepEqual(summary.avatars, ['https://example.com/group-ada.png']);
  const [updated] = runtime.homeGroups([], [cloudRoom], [summary], '');
  deck.visibleGroupMap.set(updated.key(), updated);
  deck.drawerCompanionEntry(updated.key());
  assert.equal(rows.at(-1).group?.key(), cloud.key());
  assert.deepEqual(rows.at(-1).group.members.map(member => [member.avatarKind, member.avatarValue]), [
    ['asset', 'cindy://avatar/preset/cindy'], ['image', 'https://example.com/group-ada.png'], ['asset', 'cindy://avatar/preset/dash'],
  ]);
  deck.visibleTeammateByKey.set('partner', { ...teammate, avatarValue: 'https://example.com/replaced.png' });
  deck.teammateAvatarOnline = () => false;
  deck.teammateOfflineDeviceIds = () => ['pc'];
  deck.drawerCompanionEntry('partner');
  assert.equal(rows.at(-1).teammate.avatarValue, 'https://example.com/replaced.png');
  assert.equal(rows.at(-1).avatarOnline, false);
  assert.equal(rows.at(-1).avatarDimmed, true);
  const cachedDisk = new Map();
  const write = Promise.withResolvers();
  const preferences = { get: async key => cachedDisk.get(key) ?? '', put: async (key, value) => cachedDisk.set(key, value),
    flush: async () => { write.resolve(); } };
  const legacy = { get: async () => '' };
  const snapshot = new runtime.HomeGroupSnapshot();
  await snapshot.init(preferences, legacy);
  snapshot.save('owner', [hosted]);
  await write.promise;
  const restarted = new runtime.HomeGroupSnapshot();
  await restarted.init(preferences, legacy);
  const [restored] = restarted.restore('owner');
  deck.visibleGroupMap.set(restored.key(), restored);
  deck.drawerCompanionEntry(restored.key());
  assert.equal(rows.at(-1).preview, 'app.string.v165_group_no_messages');
});

test('drawer group detail keeps the list hidden during loading and closes back to the drawer', async () => {
  const readView = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8');
  const body = (source, name) => source.match(new RegExp('  private (?:async )?' + name + '\\([\\s\\S]*?\\n  }'))[0];
  const page = readView('pages/TaskListPage');
  const chat = readView('components/chat/ChatHomePanel');
  const workspace = readView('pages/chat/ChatWorkspace');
  const view = (name, methods) => stripTypeScriptTypes(`class ${name} {\n${methods.join('\n')}\n}`) +
    `\nreturn new ${name}()`;
  const drawerMethods = ['openDrawerGroup', 'openDrawerChats', 'cancelDeferredHostedGroupRestore'].map(name => body(page, name));
  drawerMethods.push(page.match(/  private readonly closeChatDetail:[\s\S]*?\n  };/)[0]);
  const drawer = Function('HomeModuleRequest', view('Drawer', drawerMethods))(class HomeModuleRequest {});
  const panelMethods = ['openGroupDetail', 'directGroup', 'pendingHostGroup', 'groupBack', 'syncCloudVisibility',
    'closeGroup', 'retryGroup', 'hostOpenFailed']
    .map(name => body(chat, name));
  const makePanel = Function(view('Chat', panelMethods));
  const listVisible = Function(view('Workspace', [body(workspace, 'showConversationList')]))().showConversationList;
  const group = { id: 'group', title: 'Build', deviceId: '' };
  const calls = [];
  const room = Promise.withResolvers();
  const store = {
    page: null,
    async open(id) { calls.push(['cloud', id]); this.page = await room.promise; },
    closePage() { this.page = null; },
  };
  Object.assign(drawer, {
    drawerOpen: true, search: 'Build', selectedSessionId: 'session',
    listPaneShown() { return this.drawerOpen; },
    setDrawer(open) { this.drawerOpen = open; },
    canOpenDrawerGroupHost: () => true,
    updateKeyboardAvoidance() {},
    selectGroupDetail() {},
  });
  const panelForRequest = () => Object.assign(makePanel(), {
    alive: true, foreground: true, ready: true, mode: 'cloud', reviewingCreate: false, cloudStore: store,
    initialCloudRoomId: drawer.chatDetailRequest.cloudRoomId,
    initialGroupId: drawer.chatDetailRequest.groupId,
    selectedDevice: drawer.chatDetailRequest.deviceId,
    onCloudVisibility: (_visible, list) => calls.push(['list', list]),
    getUIContext: () => ({ getFocusController: () => ({ clearFocus() {} }) }),
    onGroupSelection() {},
    openHost: async (id, device = drawer.chatDetailRequest.deviceId) => { calls.push(['host', id, device]); },
    releaseHost: () => {},
    onClose: drawer.closeChatDetail,
  });

  drawer.openDrawerGroup(group);
  const direct = panelForRequest();
  assert.equal(drawer.drawerOpen, false);
  assert.equal(drawer.chatDetailRequest.cloudRoomId, group.id);
  assert.equal(drawer.moduleRequest, null);
  assert.match(page, /detailPane\(\)[\s\S]+ForEach\(this\.chatDetailRequest/);
  assert.equal(listVisible.call({ conversationOnly: direct.directGroup(), store }), false);
  assert.equal(direct.groupBack(), false);
  drawer.closeChatDetail();
  assert.deepEqual([drawer.drawerOpen, drawer.search, drawer.selectedSessionId], [true, 'Build', 'session']);

  drawer.openDrawerGroup(group);
  const cloud = panelForRequest();
  const opening = cloud.openGroupDetail();
  cloud.syncCloudVisibility();
  assert.deepEqual(calls, [['cloud', group.id], ['list', false]]);
  room.resolve({ id: group.id });
  await opening;
  assert.equal(listVisible.call({ conversationOnly: cloud.directGroup(), store }), false);
  cloud.closeGroup();
  assert.equal(drawer.chatDetailRequest, null);
  assert.equal(drawer.drawerOpen, true);

  const hosted = { ...group, deviceId: 'pc' };
  drawer.openDrawerGroup(hosted);
  const hostedDirect = panelForRequest();
  assert.equal(hostedDirect.pendingHostGroup(), true);
  hostedDirect.closeGroup();
  assert.equal(drawer.chatDetailRequest, null);
  assert.equal(drawer.drawerOpen, true);

  drawer.openDrawerGroup(hosted);
  const failedHost = panelForRequest();
  failedHost.mode = 'host';
  failedHost.hostOpenFailed('SOURCE_OFFLINE');
  assert.equal(failedHost.pendingHostGroup(), true);
  failedHost.retryGroup();
  assert.equal(failedHost.error, '');
  assert.deepEqual(calls.at(-1), ['host', group.id, 'pc']);

  drawer.closeChatDetail();
  drawer.openDrawerGroup(group);
  const failedCloud = panelForRequest();
  failedCloud.retryGroup();
  assert.deepEqual(calls.at(-1), ['cloud', group.id]);
  assert.equal(listVisible.call({ conversationOnly: failedCloud.directGroup(), store }), false);
});

test('canceling group creation or an invitation returns to the existing drawer without showing the legacy list', async () => {
  const source = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8');
  const body = (text, name) => text.match(new RegExp('  private ' + name + '\\([\\s\\S]*?\\n  }'))[0];
  const panel = source('components/chat/ChatHomePanel');
  const home = source('pages/TaskListPage');
  const drawer = Function('HomeModuleRequest', stripTypeScriptTypes('class Home {' +
    ['openGroupCreate', 'openGroupInvitation', 'openDrawerChats', 'cancelDeferredHostedGroupRestore'].map(name => body(home, name)).join('\n') +
    home.match(/  private readonly closeChatDetail:[\s\S]*?\n  };/)[0] + '}') + ';return new Home()')(class {});
  Object.assign(drawer, { drawerOpen: true, groupCreateToken: 0, chatDetailVisit: 0, moduleDevice: () => 'pc',
    setDrawer(open) { this.drawerOpen = open; }, listPaneShown() { return this.drawerOpen; },
    updateKeyboardAvoidance() {}, selectGroupDetail() {} });
  const make = Function(stripTypeScriptTypes('class Panel {' +
    ['closeCreate', 'closeInvitation', 'closeGroup', 'groupBack', 'syncCloudVisibility', 'pendingHostGroup', 'creationSurface']
      .map(name => body(panel, name)).join('\n') + panel.match(/  private async showCreate\([\s\S]*?\n  }/)[0] + '}') + ';return new Panel()');
  const createHeader = panel.slice(panel.indexOf('else if(this.creationSurface()){SettingsHeader('));
  const backAction = createHeader.match(/goBack: (.*),/)[1];
  const cancelCreate = Function(stripTypeScriptTypes('function cancel() { (' + backAction + ')(); }') + ';return cancel')();
  for (const mode of ['create', 'invite']) {
    if (mode === 'create') drawer.openGroupCreate('pc');
    else drawer.openGroupInvitation('https://example.test/invite');
    const panel = Object.assign(make(), { mode, alive: true, foreground: true, reviewingCreate: false, onClose: drawer.closeChatDetail,
      cloudStore: { page: null }, onCloudVisibility: (_visible, listVisible) => assert.equal(listVisible, false),
      services: { invitation: { phase: 'joining' } } });
    panel.syncCloudVisibility();
    assert.equal(drawer.drawerOpen, false);
    if (mode === 'create') cancelCreate.call(panel);
    else {
      assert.equal(panel.groupBack(), true);
      assert.ok(drawer.chatDetailRequest, 'an invitation stays open while joining');
      panel.services.invitation.phase = 'preview';
      assert.equal(panel.groupBack(), true);
    }
    assert.equal(drawer.drawerOpen, true);
    assert.equal(drawer.chatDetailRequest, null);
  }
  for (const phase of ['loading', 'failed']) {
    drawer.openGroupCreate('pc');
    let answer;
    const view = Object.assign(make(), { mode: 'cloud', initialCreate: drawer.chatDetailRequest.createToken, selectedDevice: 'pc',
      alive: true, foreground: true, reviewingCreate: false, cloudStore: { page: null }, onCloudVisibility() {},
      directory: { probe: () => new Promise(resolve => { answer = resolve; }) },
      onClose() { this.alive = false; drawer.closeChatDetail(); } });
    const probing = view.showCreate();
    if (phase === 'failed') {
      answer(false);
      await probing;
    }
    assert.deepEqual([view.createLoading, view.error], phase === 'loading' ? [true, ''] : [false, 'UNSUPPORTED_OPERATION']);
    assert.equal(view.creationSurface(), true);
    assert.equal(drawer.drawerOpen, false);
    cancelCreate.call(view);
    assert.equal(drawer.drawerOpen, true);
    assert.equal(drawer.chatDetailRequest, null);
    answer(true);
    await probing;
    assert.equal(view.mode, 'cloud');
  }
  for (const state of [{ mode: 'invite', initialCreate: 1 }, { mode: 'cloud', initialCreate: 1, reviewingCreate: true },
    { mode: 'cloud', initialCreate: 0 }]) {
    assert.equal(Object.assign(make(), { reviewingCreate: false }, state).creationSurface(), false);
  }
});

test('canceling creation or an invitation restores the originating group only until a new group is selected', async t => {
  const page = readFileSync(new URL('../entry/src/main/ets/pages/TaskListPage.ets', import.meta.url), 'utf8');
  const methods = ['openDrawerGroup', 'openGroupCreate', 'openGroupInvitation', 'openDrawerChats', 'cancelDeferredHostedGroupRestore',
    'showRestoredGroup', 'selectGroupDetail', 'tryOpenPendingDeepLink']
    .map(name => page.match(new RegExp('  private ' + name + '\\([\\s\\S]*?\\n  }'))[0]).join('\n');
  const close = page.match(/  private readonly closeChatDetail:[\s\S]*?\n  };/)[0];
  const binding = page.slice(page.indexOf('ForEach(this.chatDetailRequest ?'));
  const selected = binding.slice(binding.indexOf('onGroupSelection:') + 'onGroupSelection:'.length, binding.indexOf(',\n          onLocalCompanion:'));
  const resolveSelection = Function(stripTypeScriptTypes('function select(request) { return ' + selected + '; }') + '\nreturn select;')();
  const make = Function('AppServices', 'HomeModuleRequest', 'QuickActions', stripTypeScriptTypes('class Page {' + methods + close + '}') + '\nreturn new Page();');
  const cloud = { id: 'cloud', title: 'Cloud Group', deviceId: '' };
  const hosted = { id: 'hosted', title: 'Computer Group', deviceId: 'pc' };
  const app = readFileSync(new URL('../entry/src/main/ets/core/AppServices.ets', import.meta.url), 'utf8');
  const notificationMethods = ['queueGroupPush', 'consumeModuleInvitation']
    .map(name => app.match(new RegExp('  ' + name + '\\([\\s\\S]*?\\n  }'))[0]).join('\n');
  const makeService = Function('AppModuleInvitation', 'Date',
    stripTypeScriptTypes('class Service {' + notificationMethods + '}') + '\nreturn new Service();');
  const service = Object.assign(makeService(class {}, { now: () => 1 }), {
    auth: { cacheAccountId: 'owner', sessionEpoch: 1 }, taskAccountTransition: { active: false }, usageCardOwner: 'owner',
    client: { getStatus: () => 'online' }, tasks: { deviceList: [{ deviceId: 'pc' }] },
    providerShareLinks: { takePresentation: () => false }, hasGiftUri: () => false, consumeSharedTaskOpen: () => null,
  });
  const remembered = new Map();
  service.taskListPreferences = {
    read: () => ({ lastGroupViewed: remembered }),
    rememberGroupView: (owner, device, group) => {
      if (group) remembered.set(owner, [device, group]);
      else remembered.delete(owner);
    },
  };
  const view = Object.assign(make({ instance: service }, class {}, { take: () => undefined }), {
    pageActive: true, residentAccountEpoch: 1, drawerOpen: true, chatDetailVisit: 0, groupCreateToken: 0, groupOnlineDevices: ['pc'],
    selectedGroupKey: '', moduleDevice: () => 'pc', canOpenDrawerGroupHost: () => true, updateKeyboardAvoidance() {},
    listPaneShown() { return this.drawerOpen; }, setDrawer(open) { this.drawerOpen = open; },
  });

  view.openDrawerGroup(cloud);
  view.setDrawer(true);
  view.openGroupCreate('pc');
  const createVisit = view.chatDetailRequest.presentationId;
  view.closeChatDetail();
  assert.equal(view.chatDetailRequest?.cloudRoomId, 'cloud');
  assert.notEqual(view.chatDetailRequest.presentationId, createVisit);
  assert.equal(view.chatDetailRequest.passiveGroupRestore, true);
  assert.equal(view.drawerOpen, false);

  view.openDrawerGroup(hosted);
  view.setDrawer(true);
  view.openGroupInvitation('https://example.test/invite');
  view.closeChatDetail();
  assert.equal(view.chatDetailRequest?.groupId, 'hosted');
  assert.equal(view.chatDetailRequest.deviceId, 'pc');

  view.setDrawer(true);
  view.openGroupCreate('pc');
  resolveSelection.call(view, view.chatDetailRequest)('pc', 'new');
  view.closeChatDetail();
  assert.equal(view.chatDetailRequest, null);

  view.openDrawerGroup(hosted);
  view.setDrawer(true);
  view.openGroupInvitation('https://example.test/invite');
  view.groupOnlineDevices = [];
  view.closeChatDetail();
  assert.equal(view.chatDetailRequest, null);

  view.groupOnlineDevices = ['pc'];
  await t.test('a group opened by its notification remains the return target', () => {
    for (const open of [() => view.openGroupCreate('pc'), () => view.openGroupInvitation('https://example.test/invite')]) {
      service.queueGroupPush({ kind: 'chat', deviceId: 'pc', groupId: 'notified' });
      view.tryOpenPendingDeepLink();
      assert.equal(view.chatDetailRequest?.groupId, 'notified');
      view.setDrawer(true);
      open();
      view.closeChatDetail();
      assert.equal(view.chatDetailRequest?.groupId, 'notified');
      assert.equal(view.chatDetailRequest.deviceId, 'pc');
    }
    const selectedGroup = view.selectedGroupKey;
    service.queueGroupPush({ kind: 'chat', deviceId: 'pc' });
    view.tryOpenPendingDeepLink();
    assert.equal(view.selectedGroupKey, '');
    assert.equal(view.chatDetailRequest?.groupId, '');
    assert.equal(view.chatDetailRequest?.returnGroup, undefined);
    assert.equal(remembered.has('owner'), true);
    assert.equal(JSON.stringify(['group', ...remembered.get('owner')]), selectedGroup);
  });

  await t.test('switching between create and invite flows preserves the original group', () => {
    for (const open of [() => view.openGroupCreate('other-pc'), () => view.openGroupInvitation('https://example.test/invite')]) {
      view.openDrawerGroup(cloud);
      view.setDrawer(true);
      view.openGroupCreate('pc');
      view.setDrawer(true);
      open();
      view.closeChatDetail();
      assert.equal(view.chatDetailRequest?.cloudRoomId, 'cloud');
    }
    view.openDrawerGroup(cloud);
    view.setDrawer(true);
    view.openGroupCreate('pc');
    view.setDrawer(true);
    view.openDrawerGroup(hosted);
    view.closeChatDetail();
    assert.equal(view.chatDetailRequest, null);
  });

  view.openDrawerGroup(cloud);
  view.setDrawer(true);
  view.openGroupCreate('pc');
  service.auth.sessionEpoch++;
  view.closeChatDetail();
  assert.equal(view.chatDetailRequest, null);
});

test('a group opened from the legacy list handles settings, mentions and topics before leaving the room', async () => {
  const source = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8');
  const body = (text, name, prefix = 'private ') => text.match(new RegExp('  ' + prefix + name + '\\([\\s\\S]*?\\n  }'))[0];
  const panel = source('components/chat/ChatHomePanel');
  const chat = source('pages/chat/ChatWorkspace');
  const panelMethods = ['openCloudSettings', 'openSettings', 'groupBack'].map(name => body(panel, name)).join('\n') +
    panel.match(/^  private cloudBack[^\n]+$/m)[0] + panel.match(/^  private inCloudConversation[^\n]+$/m)[0];
  const make = Function('CloudGroupSettings', stripTypeScriptTypes('class Panel {' +
    body(panel, 'aboutToAppear', '') + panelMethods + '}') + ';return new Panel()');
  const workspace = Function(stripTypeScriptTypes('class Chat {' +
    ['openHeaderSettings', 'handlePaneBack', 'closeMenu'].map(name => body(chat, name)).join('\n') + '}') + ';return new Chat()')();
  const store = { page: { snapshot: { room: { kind: 'group', id: 'team' } }, threadRootId: '' },
    closePage() { this.page = null; }, async open() { this.page.threadRootId = ''; }, onChanged() {} };
  let back;
  const view = Object.assign(make(class { constructor(store) { this.store = store; } }), {
    cloudStore: store, version: 0, mode: 'cloud', reviewingCreate: true, directGroup: () => false, reconcile() {},
    registerBack(handler) { back = handler; }, getUIContext: () => ({ getFocusController: () => ({ clearFocus() {} }) }),
    settingsClose() { this.settingsOpen = false; },
  });
  Object.assign(workspace, { store, gallery: [], publicImages: [], onSettings: () => view.openCloudSettings(),
    run(action) { return action(); } });
  view.cloudPaneBack = () => workspace.handlePaneBack();
  view.aboutToAppear();
  workspace.openHeaderSettings();
  assert.ok(view.settingsOpen);
  assert.equal(view.settingsSource.store, store);
  assert.equal(typeof back, 'function');
  assert.equal(back(), true);
  assert.equal(view.settingsOpen, false);
  workspace.menu = 'mentions';
  assert.equal(back(), true);
  assert.equal(workspace.menu, '');
  assert.ok(store.page);
  store.page.threadRootId = 'topic';
  assert.equal(back(), true);
  await Promise.resolve();
  assert.equal(store.page.threadRootId, '');
  assert.ok(store.page);
  assert.equal(back(), true);
  assert.equal(store.page, null);
  assert.equal(back(), false);
});

test('group presentation and the create form survive a transient link change', () => {
  const source = path => readFileSync(new URL('../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8');
  const panel = source('components/chat/ChatHomePanel');
  const homeModule = source('components/HomeModulePanel');
  const services = source('core/AppServices');
  const getters = ['catalogOwnerScope', 'moduleScope'].map(name =>
    services.match(new RegExp('  get ' + name + '\\([\\s\\S]+?\\n  }'))[0]).join('\n');
  const route = { generation: 1, cacheScope: account => account };
  const app = Function('RelayRoute', stripTypeScriptTypes('class Services {' + getters + '}') + ';return new Services()')({ instance: route });
  Object.assign(app, { auth: { sessionEpoch: 1, isLoggedIn: true, cacheAccountId: 'me' }, linkGeneration: 1 });
  const scope = homeModule.match(/(\w+): (AppServices\.instance\.\w+), selectedDevice: this\.request\.deviceId/);
  const scopeValue = Function('AppServices', 'return ' + scope[2]).bind(null, { instance: app });
  const methods = ['sourceChanged', 'push'].map(name => panel.match(new RegExp('  private ' + name + '\\([\\s\\S]*?\\n  }'))[0]).join('\n');
  const online = panel.match(/this\.subscribeStatus\?\.\(((?:[\s\S]*?)\n    })\)/)[1];
  const make = Function('ChatResourceAdapter', 'ChatHostDirectory', stripTypeScriptTypes('class Panel {' + methods +
    'statusCallback() { return ' + online + '; }}') + ';return new Panel()');

  for (const mode of ['host', 'create']) {
    const directory = { dispose: () => { disposed++; } };
    let disposed = 0;
    const adapter = { dispose() {} };
    const pending = [{ clientId: 'sent', state: 'sending' }];
    const host = { pending, groupId: 'group', disconnects: 0, refreshes: 0,
      disconnect() { this.disconnects++; }, refresh() { this.refreshes++; } };
    const view = Object.assign(make(class {}, class { onChanged() {} }), {
      alive: true, ready: true, selectedDevice: 'pc', activeHostDevice: 'pc', mode, foreground: true, directory, adapter,
      settingsOpen: mode === 'host', host: mode === 'host' ? host : null,
      current: () => true, resourceInvoke() {}, scopedInvoke() {}, syncCloudVisibility() {}, receiveInitialCreate() {},
      releaseHost() { this.host = null; this.settingsOpen = false; },
    });
    view[scope[1]] = scopeValue();
    view.hostSource = JSON.stringify([view[scope[1]], 'pc']);
    view.statusCallback()('offline');
    view.push('pc', 'link-closed', 'transport');
    const oldModuleScope = app.moduleScope;
    app.linkGeneration++;
    assert.notEqual(app.moduleScope, oldModuleScope);
    view[scope[1]] = scopeValue();
    view.sourceChanged();
    view.statusCallback()('online');
    assert.equal(view.mode, mode);
    assert.equal(view.directory, directory);
    assert.equal(view.adapter, adapter);
    assert.equal(disposed, 0);
    if (mode === 'host') {
      assert.equal(view.settingsOpen, true);
      assert.equal(view.host, host);
      assert.equal(view.host.pending, pending);
      assert.equal(host.refreshes, 1);
    }
    view.selectedDevice = 'other-pc';
    view.sourceChanged();
    assert.equal(view.mode, 'cloud');
    assert.equal(view.host, null);
    assert.equal(disposed, 1);
  }
});

test('creating a group displays loading until the capability probe settles and can retry an error', async () => {
  const panel = readFileSync(new URL('../entry/src/main/ets/components/chat/ChatHomePanel.ets', import.meta.url), 'utf8');
  const method = panel.match(/  private async showCreate\([\s\S]*?\n  }/)[0];
  const make = Function(stripTypeScriptTypes('class Panel {' + method + '}') + ';return new Panel()');
  const probe = Promise.withResolvers();
  const view = Object.assign(make(), { alive: true, selectedDevice: 'pc', mode: 'cloud', directory: { probe: () => probe.promise },
    syncCloudVisibility() {} });
  const first = view.showCreate();
  assert.equal(view.createLoading, true);
  assert.equal(view.mode, 'cloud');
  probe.reject(new Error('SOURCE_OFFLINE'));
  await first;
  assert.equal(view.createLoading, false);
  assert.equal(view.error, 'SOURCE_OFFLINE');
  view.directory.probe = async () => true;
  await view.showCreate();
  assert.equal(view.error, '');
  assert.equal(view.createLoading, false);
  assert.equal(view.mode, 'create');
});

test('a departing group cannot clear the new group’s registered back handler', () => {
  const page = readFileSync(new URL('../entry/src/main/ets/pages/TaskListPage.ets', import.meta.url), 'utf8');
  const start = page.indexOf('registerBack:', page.indexOf('ForEach(this.chatDetailRequest ?'));
  const callback = page.slice(start + 'registerBack:'.length, page.indexOf(',\n          onClose:', start));
  const register = Function(stripTypeScriptTypes('function register(request) { return ' + callback + '; }') + '\nreturn register;')();
  const old = { presentationId: 1 }, active = { presentationId: 2 };
  const pageState = { chatDetailRequest: old };
  const backOld = register.call(pageState, old);
  backOld(() => false);
  pageState.chatDetailRequest = active;
  const backActive = register.call(pageState, active);
  backActive(() => true);
  backOld(undefined);
  assert.equal(pageState.chatDetailBack?.(), true);
  backActive(undefined);
  assert.equal(pageState.chatDetailBack, undefined);
});

test('releasing an old invitation or conversation cannot close the active cloud page', () => {
  const source = readFileSync(new URL('../entry/src/main/ets/core/CloudChatRuntime.ets', import.meta.url), 'utf8');
  const methods = source.slice(source.indexOf('  claimNavigation()'), source.indexOf('  setVisible('));
  const runtime = Function(stripTypeScriptTypes(`class Runtime { ${methods} }`) + 'return new Runtime()')();
  let page = 'existing room';
  const visibility = [];
  Object.assign(runtime, {
    navigationOwner: 0,
    store: { closePage: () => { page = ''; } },
    setVisible: visible => visibility.push(visible),
  });
  const conversation = runtime.claimNavigation();
  assert.equal(page, '');
  const invitation = runtime.claimNavigation();
  assert.equal(runtime.ownsNavigation(conversation), false);
  page = 'joined room';
  runtime.releaseNavigation(conversation);
  assert.equal(page, 'joined room');
  assert.equal(runtime.ownsNavigation(invitation), true);
  runtime.releaseNavigation(invitation);
  assert.equal(page, '');
  assert.equal(runtime.ownsNavigation(invitation), false);
  assert.deepEqual(visibility, [false, false, false]);
});

test('the authoritative cloud refresh only dismisses the matching room while passive', () => {
  const source = readFileSync(new URL('../entry/src/main/ets/components/chat/ChatHomePanel.ets', import.meta.url), 'utf8');
  const check = source.match(/^  private checkCloudRestore[\s\S]+?^  \}/m)[0];
  const makePanel = Function(stripTypeScriptTypes(`class Panel { ${check} }`) + 'return new Panel()');
  let exits = 0;
  const panel = Object.assign(makePanel(), {
    initialCloudRoomId: 'room', passiveGroupRestore: true, current: () => true,
    onUnavailableRestore: () => { exits++; },
    cloudStore: { unavailableRoomId: '', page: { snapshot: { room: { id: 'room' }, members: [] } } },
  });
  panel.checkCloudRestore();
  assert.equal(exits, 0);
  panel.cloudStore.page = null;
  panel.cloudStore.unavailableRoomId = 'another room';
  panel.checkCloudRestore();
  assert.equal(exits, 0);
  panel.cloudStore.unavailableRoomId = 'room';
  panel.checkCloudRestore();
  assert.equal(exits, 1);
  panel.passiveGroupRestore = false;
  panel.checkCloudRestore();
  assert.equal(exits, 1);
});

test('hosted restore preserves transient load failures and exits only on resource results', async () => {
  const panelSource = readFileSync(new URL('../entry/src/main/ets/components/chat/ChatHomePanel.ets', import.meta.url), 'utf8');
  const panelMethod = panelSource.match(/^  private checkHostedRestore[\s\S]+?^  \}/m)[0];
  const hostSource = read('chat/ChatResourceStore');
  const load = hostSource.match(/^  private async load\(\)[\s\S]+?^  \}/m)[0];
  class DlError extends Error { constructor(code) { super(code); this.code = code; } }
  const makeHost = Function('DlError','chatError','chatHostMessages',
    stripTypeScriptTypes(`class Host { ${load} }`) + 'return () => new Host()')(DlError, error => error.message, () => []);
  const makePanel = Function(stripTypeScriptTypes(`class Panel { ${panelMethod} }`) + 'return new Panel()');
  for (const [error, expected] of [
    [new DlError('TIMEOUT'), false], [new DlError('PERMISSION_DENIED'), false],
    [Error('OWNER_CHANGED'), false], [Error('[NOT_FOUND] Resource unavailable'), true],
    [new DlError('FORBIDDEN'), true],
  ]) {
    let exits = 0;
    const host = Object.assign(makeHost(), {
      adapter: { async get() { throw error; } }, notify() {}, groupData() {},
    });
    await host.load();
    assert.equal(host.error, error.message);
    const panel = Object.assign(makePanel(), {
      host, passiveGroupRestore: true, current: () => true, onUnavailableRestore() { exits++; },
    });
    panel.checkHostedRestore(host);
    assert.equal(exits, Number(expected));
  }
});

test('a terminal authoritative refresh identifies the unavailable cached room', async () => {
  const source = read('chat/ChatStore');
  const refresh = source.slice(source.indexOf('  async refresh()'), source.indexOf('  async loadOlder()'));
  class ChatHttpError extends Error { constructor(status) { super('HTTP_' + status); this.status = status; } }
  const makeStore = Function('ChatHttpError','chatError',
    stripTypeScriptTypes(`class Store { ${refresh} }`) + 'return () => new Store()')(ChatHttpError, failure => failure.message);
  for (const status of [403, 404, 410, 503]) {
    const page = { snapshot: { room: { id: 'room' } }, threadRootId: '' };
    const store = Object.assign(makeStore(), {
      page, unavailableRoomId: '', navigation: 1, generation: 1,
      invalidateRead() {}, current: () => true, coalesce: (_key, read) => read(), notify() {},
      history: { async page() { throw new ChatHttpError(status); } },
    });
    await assert.rejects(store.refresh(), { message: 'HTTP_' + status });
    assert.equal(store.unavailableRoomId, status === 503 ? '' : 'room');
    assert.equal(store.page, status === 503 ? page : null);
  }
});

test('group creation shows each companion avatar and submits only the companions still selected', async () => {
  const panel = readFileSync(new URL('../entry/src/main/ets/components/chat/ChatGroupCreatePanel.ets', import.meta.url), 'utf8');
  const avatarSource = readFileSync(new URL('../entry/src/main/ets/core/chat/ChatMemberAvatar.ets', import.meta.url), 'utf8')
    .replace(/^import .*$/gm, '').replace(/^export /gm, '');
  const methods = ['create', 'candidates', 'avatarFor', 'toggle']
    .map(name => panel.match(new RegExp('  private (?:async )?' + name + '\\([\\s\\S]*?\\n  }'))[0]).join('\n');
  const view = Function('TeammateRosterEntry', stripTypeScriptTypes(avatarSource + 'class Panel {' + methods + '}') +
    ';return new Panel();')(class {});
  const requests = [];
  const local = { id: 'ada', deviceId: 'pc', avatarKind: 'media', avatarValue: 'cindy-media://ada' };
  const adapter = { deviceId: 'pc', create: async (name, bots) => {
    requests.push([name, bots]);
    return { effects: [{ kind: 'navigate', target: { kind: 'resource', ref: { collectionId: 'bot-groups', kind: 'bot-group', id: 'g' } } }] };
  } };
  const created = [];
  Object.assign(view, { adapter, name: 'Trip', selected: [], busy: false, unknown: false, mounted: true,
    companions: [local, { id: 'lin', deviceId: 'other' }], onCreated: (...args) => created.push(args), actors: [
      { id: 'a', kind: 'bot', externalId: 'ada', homeDeviceId: 'pc', name: 'Ada' },
      { id: 'b', kind: 'bot', externalId: 'lin', homeDeviceId: 'laptop', name: 'Lin', avatar: 'https://example.test/lin.png' },
      { id: 'c', kind: 'bot', externalId: 'kim', homeDeviceId: 'laptop', name: '金' },
      { id: 'd', kind: 'human', externalId: 'user', name: 'User' },
      { id: 'e', kind: 'bot', externalId: 'off', name: 'Off', disabled: true },
    ] });
  const candidates = view.candidates();
  assert.deepEqual(candidates.map(actor => actor.id), ['a', 'b', 'c']);
  const avatars = candidates.map(actor => view.avatarFor(actor));
  assert.equal(avatars[0], local);
  assert.deepEqual([avatars[1].avatarKind, avatars[1].avatarValue], ['image', 'https://example.test/lin.png']);
  assert.deepEqual([avatars[2].avatarKind, avatars[2].avatarFallback], [undefined, '金']);
  for (const id of ['c', 'a', 'b', 'b']) view.toggle(id);
  await view.create();
  assert.deepEqual(requests, [['Trip', ['ada', 'kim']]]);
  assert.deepEqual(created, [['g', 'pc']]);
});
