import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { stripTypeScriptTypes } from 'node:module';

const read = path => readFileSync(new URL('../entry/src/main/ets/' + path, import.meta.url), 'utf8');
function methods(path, names) {
  const source = read(path);
  return names.map(name => {
    const start = source.search(new RegExp('^  (private )?(async )?' + name + '\\(', 'm'));
    assert.notEqual(start, -1);
    return source.slice(start, source.indexOf('\n  }', start) + 4);
  }).join('\n');
}

const categories = read('core/settings/SettingsCategories.ets').replace(/^export /gm, '');
const navigation = methods('pages/SettingsPage.ets', ['settingsSplit', 'openCategory', 'onBackPress', 'categoryShown', 'openDetails', 'homeShown', 'detailShown', 'paneShown', 'returnFromSubscreen', 'closeRename', 'closeHostedPane', 'resizeSettings', 'flushRename']);
const { Settings, settingsDetail, settingsSubscreenOpen, settingsSidebarWidth, settingsFollowsCategory } = Function(stripTypeScriptTypes(categories + 'class Settings {hostedPaneBacks = {};' + navigation + '}') +
  '\nreturn {Settings, settingsDetail, settingsSubscreenOpen, settingsSidebarWidth, settingsFollowsCategory};')();
const detailKey = page => settingsDetail(page.settingsSplit(), page.screen, page.category);
const view = page => {
  if (settingsSubscreenOpen(page.screen)) return 'over:' + page.screen;
  const detail = detailKey(page);
  return detail === 'home' ? detail : (page.settingsSplit() ? 'right:' : 'page:') + detail;
};

function openAccounts(pageWidth) {
  const page = Object.assign(new Settings(), { pageWidth, screen: 'main', category: 'notifications' });
  page.openCategory('accounts');
  return page;
}

test('wide account selection stays in split settings and does not consume system back', () => {
  const page = openAccounts(600);
  assert.equal(view(page), 'right:accounts');
  assert.equal(page.onBackPress(), false);
});

test('narrow account detail survives unfolding and folding, then back returns to settings home', () => {
  const page = openAccounts(599);
  assert.equal(view(page), 'page:accounts');
  page.resizeSettings(940);
  assert.equal(view(page), 'right:accounts');
  page.resizeSettings(459);
  assert.equal(view(page), 'page:accounts');
  assert.equal(page.onBackPress(), true);
  assert.equal(view(page), 'home');
});

test('folding keeps the open detail instance and subscreens stay beside the sidebar', () => {
  for (const category of ['usage', 'appearance', 'sharing', 'devices', 'voice']) {
    const page = Object.assign(new Settings(), { pageWidth: 800, screen: 'main', category: 'about', usageFormId: '', usageOverlayFormId: '' });
    page.openCategory(category);
    assert.equal(detailKey(page), category);
    page.resizeSettings(390);
    assert.equal(detailKey(page), category);
    page.resizeSettings(800);
    assert.equal(detailKey(page), category);
  }
});

for (const [screen, category] of [['voice', 'voice'], ['rename', 'connection']]) {
  test(screen + ' opens over its category page, and system back closes it before anything inside that page', () => {
    for (const pageWidth of [390, 800]) {
      let inner = 0;
      const page = Object.assign(new Settings(), { pageWidth, screen: 'main', category: 'about', usageFormId: '', usageOverlayFormId: '',
        pageVisible: true, renameTimer: -1, renameDraft: '', hostedPaneBacks: { [category]: () => { inner++; return true; } } });
      page.openCategory(category);
      assert.equal(page.paneShown(), true);
      page.screen = screen;
      assert.deepEqual([view(page), detailKey(page), page.paneShown()], ['over:' + screen, category, false]);
      page.resizeSettings(pageWidth === 390 ? 800 : 390);
      assert.deepEqual([view(page), detailKey(page)], ['over:' + screen, category]);
      page.resizeSettings(pageWidth);
      assert.equal(page.onBackPress(), true);
      assert.deepEqual([view(page), inner], [(pageWidth === 390 ? 'page:' : 'right:') + category, 0]);
      assert.equal(page.onBackPress(), true);
      assert.equal(inner, 1);
      page.screen = screen;
      page.openCategory('about');
      assert.equal(view(page), (pageWidth === 390 ? 'page:' : 'right:') + 'about');
    }
  });
}

test('exactly one settings layer can be seen, tapped and read, and narrow pages open over a home that stays mounted', () => {
  const build = read('pages/SettingsPage.ets').match(/^  build\(\) \{[\s\S]*?^  \}/m)[0];
  const start = build.indexOf('if (!this.settingsSplit()) {'), details = build.indexOf('ForEach(this.openDetails()');
  const layers = { home: build.slice(start, details), detail: build.slice(details, build.indexOf('this.subscreen()')) };
  assert.ok(start > 0 && layers.home.includes('this.homeScreen()'));
  assert.equal(read('pages/SettingsPage.ets').match(/this\.homeScreen\(\)/g).length, 2);
  const shown = (page, layer) => {
    const state = attribute => Function('Visibility', 'return ' + layers[layer].match(new RegExp(`\\.${attribute}\\((.*)\\)`))[1])
      .call(page, { Visible: true, Hidden: false });
    assert.equal(state('accessibilityLevel'), state('visibility') ? 'auto' : 'no-hide-descendants');
    return state('visibility');
  };
  for (const pageWidth of [390, 800]) {
    for (const [screen, category] of [['main', 'about'], ['category', 'about'], ['provider_shares', 'sharing'], ['voice', 'voice'],
      ['rename', 'connection'], ['deletion', 'about']]) {
      const page = Object.assign(new Settings(), { pageWidth, screen, category });
      const split = page.settingsSplit(), over = settingsSubscreenOpen(screen);
      assert.equal(!split && shown(page, 'home'), !split && screen === 'main');
      assert.equal(shown(page, 'detail'), !over && (split || screen !== 'main'));
      assert.deepEqual(page.openDetails(), !split && ['main', 'deletion'].includes(screen) ? [] : [category]);
    }
  }
});

test('narrow categories are created on opening and dropped on return', () => {
  const page = Object.assign(new Settings(), { pageWidth: 390, screen: 'main', category: 'usage' });
  for (const category of ['about', 'voice', 'sharing']) {
    page.openCategory(category);
    assert.deepEqual([page.openDetails(), page.homeShown()], [[category], false]);
    assert.equal(page.onBackPress(), true);
    assert.deepEqual([page.openDetails(), page.homeShown()], [[], true]);
  }
});

test('choosing another category while renaming saves the draft and leaves the editor', () => {
  const saved = [];
  const page = Object.assign(new Settings(), { pageWidth: 800, screen: 'rename', category: 'connection', renameTimer: -1,
    renameDraft: ' Phone ', deviceName: () => 'Cindy', saveRename: (name, closed) => saved.push([name, closed]) });
  page.openCategory('about');
  assert.deepEqual(saved, [['Phone', true]]);
  assert.equal(view(page), 'right:about');
});

test('system back on account deletion returns to the previous settings level and leaves a running request alone', () => {
  for (const [pageWidth, expected] of [[390, 'home'], [800, 'right:about']]) {
    const page = Object.assign(new Settings(), { pageWidth, screen: 'deletion', category: 'about', deletionBusy: true });
    assert.deepEqual([view(page), detailKey(page)], ['over:deletion', expected.replace('right:', '')]);
    assert.equal(page.onBackPress(), true);
    assert.equal(view(page), expected);
    assert.equal(page.deletionBusy, true);
    assert.equal(page.onBackPress(), false);
  }
});

test('the push key can be saved only when it changed or its last submission failed', () => {
  const Push = Function(stripTypeScriptTypes('class Push {' + methods('pages/SettingsPage.ets', ['pushKeySubmittable']) + '}') + '\nreturn Push;')();
  const submittable = (pushPublicKey, savedPushKey, pushBridgeError = '') =>
    Object.assign(new Push(), { pushPublicKey, savedPushKey, pushBridgeError }).pushKeySubmittable();
  assert.deepEqual([submittable('', ''), submittable('key ', 'key'), submittable('', '', 'SAVE_FAILED')], [false, false, false]);
  assert.deepEqual([submittable('new', 'key'), submittable('', 'key'), submittable('key', 'key', 'PUSH_FAILED')], [true, true, true]);
});

test('only the row directly below the selected category in the same card drops its divider', () => {
  const below = selected => ['accounts', 'devices', 'plugins', 'giftCard', 'usage', 'notifications', 'developer']
    .filter(category => settingsFollowsCategory(category, selected));
  assert.deepEqual(['accounts', 'plugins', 'giftCard', 'usage', 'developer'].map(below),
    [['devices'], ['giftCard'], [], ['notifications'], []]);
});

test('sidebar takes forty percent of the window between 280 and 440', () => {
  assert.deepEqual([600, 700, 800, 1000, 1100, 1600].map(settingsSidebarWidth), [280, 280, 320, 400, 440, 440]);
});

for (const category of ['devices', 'plugins', 'giftCard', 'appearance', 'voice']) {
  test(category + ' keeps its pane and inner page across folding, and back leaves the inner page first', () => {
    let inner = true;
    const page = Object.assign(new Settings(), {
      pageWidth: 800, screen: 'main', category: 'notifications', usageFormId: '', usageOverlayFormId: '',
      hostedPaneBacks: { [category]: () => { const handled = inner; inner = false; return handled; } },
    });
    page.openCategory(category);
    assert.equal(view(page), 'right:' + category);
    page.resizeSettings(390);
    assert.equal(view(page), 'page:' + category);
    page.resizeSettings(800);
    assert.equal(view(page), 'right:' + category);
    page.resizeSettings(390);
    assert.equal(inner, true);
    assert.equal(page.onBackPress(), true);
    assert.equal(view(page), 'page:' + category);
    assert.equal(page.onBackPress(), true);
    assert.equal(view(page), 'home');
    page.resizeSettings(800);
    page.openCategory(category);
    assert.equal(page.onBackPress(), false);
    page.closeHostedPane();
    assert.equal(page.category, 'usage');
  });
}

test('account list shows local rows before refresh and a cancelled running-task warning leaves them intact', async () => {
  const refresh = Promise.withResolvers();
  const auth = {
    activeMembership: 'current', savedAccounts: [{ id: 'current' }],
    prepareAdditionalLogin: async () => {}, refreshAccounts: () => refresh.promise,
  };
  let confirmations = 0;
  const source = methods('components/auth/AccountControls.ets', ['openAccounts', 'chooseAccount']);
  const Accounts = Function('AppServices', 'runningTasks', 'uiConfirm', 'uiConfirmCopy', '$r',
    stripTypeScriptTypes('class Accounts {' + source + '}') + '\nreturn Accounts;')(
    { instance: { auth } }, () => true, async () => { confirmations++; return false; }, () => ({}), key => key);
  const page = Object.assign(new Accounts(), { getUIContext: () => ({}) });
  const loading = page.openAccounts();
  await Promise.resolve();
  assert.deepEqual(page.rows, [{ id: 'current' }]);
  auth.savedAccounts.push({ id: 'other' });
  refresh.resolve();
  await loading;
  await page.chooseAccount('current');
  assert.equal(confirmations, 0);
  await page.chooseAccount('other');
  assert.equal(confirmations, 1);
  assert.equal(page.busy, false);
  assert.equal(page.currentId, 'current');
  assert.deepEqual(page.rows, auth.savedAccounts);
});

test('login and profile avatars stay with the matching membership across delayed replies', async () => {
  const apiMethods=methods('core/auth/AuthApi.ets',['parseLoginOutcome','readString','profileAvatar'])
  const Api=Function('LoginOutcome','AppConfig',stripTypeScriptTypes('class Api {'+apiMethods+'}')+';return Api')(class {},{authApiBaseUrl:'https://example.com'})
  const api=new Api()
  const membership={id:'A',avatarUrl:'https://example.com/a.png'}
  assert.equal(api.parseLoginOutcome({membership}).avatarUrl,membership.avatarUrl)
  let requests=0
  api.http={requestJson:async(url,method)=>{
    requests++
    assert.equal(url,'https://example.com/api/me')
    assert.equal(method,'GET')
    return {statusCode:200,body:JSON.stringify({membership})}
  }}
  const Store=Function(stripTypeScriptTypes('class Store {'+methods('core/auth/AuthStore.ets',['refreshAvatar'])+'}')+';return Store')()
  const saved=[]
  const store=Object.assign(new Store(),{api,avatarRequests:new Set(),authEpoch:1,activeMembership:'A',serialize:fn=>fn(),notifyChanged(){},vault:{saveAvatar:url=>saved.push(url)}})
  await store.refreshAvatar('')
  await store.refreshAvatar('')
  assert.equal(requests,1)
  store.activeMembership='C'
  membership.id='C'
  const late=store.refreshAvatar('')
  store.authEpoch++
  store.activeMembership='B'
  await late
  await store.refreshAvatar('')
  membership.id='B'
  membership.avatarUrl=null
  await store.refreshAvatar('')
  assert.equal(requests,3)
  assert.deepEqual(saved,['https://example.com/a.png'])
  store.activeMembership=''
  store.relayUserId='legacy'
  membership.avatarUrl='https://example.com/legacy.png'
  await store.refreshAvatar('')
  await store.refreshAvatar('')
  assert.equal(store.legacyAvatar,membership.avatarUrl)
  assert.equal(requests,4)
})


test('a warm usage card stays in the foreground settings page and direct back skips the category list',()=>{
  const services={consumeUsageCardTarget:()=>({formId:'123'})}
  const calls=[]
  const router={getState:()=>({name:'SettingsPage'}),back:()=>calls.push('back'),replaceUrl:()=>calls.push('replace')}
  const src=methods('pages/SettingsPage.ets',['onPageShow','openDirectUsage','leaveUsage','aboutToDisappear'])+methods('entryability/EntryAbility.ets',['onNewWant', 'openHomeForWant'])
  const Page=Function('AppServices','router','isIncomingShareWant',stripTypeScriptTypes(categories+'class Page {'+navigation+src+'}')+';return Page')({instance:services},router,()=>false)
  const page=Object.assign(new Page(),{screen:'main',pageWidth:390,hostedPaneBacks:{},renameTimer:-1,renameDraft:'',acceptUsageCardWant:()=>true})
  page.onPageShow()
  page.onNewWant({})
  assert.deepEqual([page.screen,page.usageOverlayFormId,calls],['main','123',[]])
  page.onBackPress()
  assert.deepEqual([page.screen,page.usageOverlayFormId,calls],['main','',[]])
  for (const origin of ['main','category']) {
    page.screen=origin
    page.category='notifications'
    page.onNewWant({})
    page.resizeSettings(800)
    assert.deepEqual([page.category,page.usageFormId,page.usageOverlayFormId],['usage','123',''])
    page.resizeSettings(390)
    assert.deepEqual([page.screen,page.category,page.usageOverlayFormId],[origin,'notifications','123'])
    assert.equal(page.onBackPress(),true)
    assert.deepEqual([page.screen,page.category,page.usageOverlayFormId,calls],[origin,'notifications','',[]])
  }
  page.onNewWant({})
  page.resizeSettings(800)
  page.openCategory('general')
  page.resizeSettings(390)
  assert.deepEqual([page.category,page.usageOverlayFormId],['general',''])
  page.openDirectUsage('initial')
  page.onNewWant({})
  assert.deepEqual([page.category,page.usageFormId,page.usageOverlayFormId,calls],['usage','123','',[]])
  page.onBackPress()
  page.leaveUsage()
  assert.deepEqual(calls,['back','back'])
  page.openCategory('usage')
  page.onBackPress()
  assert.equal(page.screen,'main')
  assert.equal(page.usageFormId,'')
  page.pageWidth=800
  page.openDirectUsage('456')
  assert.equal(page.onBackPress(),false)
  assert.equal(calls.length,2)
  const retiring=Object.assign(new Page(),{pushUnsubscribe:null,deepLinkUnsubscribe:null,statusUnsubscribe:null,
    taskUnsubscribe:null,voiceUnsubscribe:null,authUnsubscribe:null})
  retiring.onPageShow()
  page.onPageShow()
  retiring.aboutToDisappear()
  for(const screen of ['main','category']) {
    page.screen=screen
    page.openCategory('notifications')
    services.visibleUsageSettings('456')
    services.visibleUsageSettings('789')
    assert.deepEqual([page.category,page.usageFormId,page.usageOverlayFormId],['usage','789',''])
    page.openCategory('general')
    assert.equal(page.category,'general')
  }
  for(const screen of ['rename','deletion','voice','provider_shares']) {
    page.screen=screen
    page.category='general'
    page.bubbleOpen=true
    services.visibleUsageSettings('456')
    assert.equal(page.bubbleOpen,false)
    services.visibleUsageSettings('789')
    assert.equal(page.usageOverlayFormId,'789')
    assert.equal(page.onBackPress(),true)
    assert.deepEqual([page.screen,page.category,page.usageOverlayFormId],[screen,'general',''])
  }
  assert.equal(calls.length,2)
})


test('profile failure allows the next request and logout resets a successful avatar lookup',async()=>{
  const keys=['KEY_ACCESS','KEY_REFRESH','KEY_RELAY_USER_ID','KEY_ACCOUNT_NAME','KEY_ACCOUNT_EMAIL','KEY_ACCOUNT_DELETION_RECEIPT']
  const code=methods('core/auth/AuthStore.ets',['refreshAvatar','clearSession'])
  const Store=Function(...keys,stripTypeScriptTypes('class Store {'+code+'}')+';return Store')(...keys)
  let calls=0
  const storage={remove:async()=>{}}
  const store=Object.assign(new Store(),{authEpoch:1,activeMembership:'A',avatarRequests:new Set(),vault:{clear:async()=>{}},
    notifyChanged(){},store:storage,secrets:storage,api:{profileAvatar:async()=>{if(++calls===1) throw new Error('offline');return ''}}})
  await store.refreshAvatar('')
  await store.refreshAvatar('')
  await store.refreshAvatar('')
  assert.equal(calls,2)
  await store.clearSession(false)
  await store.refreshAvatar('')
  assert.equal(calls,3)
})

test('Hello follows the system icon at launch and changes with the settings selection',async()=>{
  const file='components/auth/AppIconChoice.ets'
  const source=read(file)
  const shared=source.slice(source.indexOf('export const CURRENT_APP_ICON'),source.indexOf('@Component')).replaceAll('export ','')
  const page=read('pages/NewSessionPage.ets')
  const render=page.match(/Image\((appIconResource\(this\.helloIcon\))\)/)[1]
  const state=new Map()
  let selected='cat'
  const system={getAlternateIcons:async()=>['cat','mark','wordmark'].map(iconName=>({iconName,enabled:selected===iconName})),
    setAlternateIcon:async name=>{selected=name}}
  const code=shared+'class Choice {'+methods(file,['choose','read'])+'}'
  const {choice,hello}=Function('bundleManager','AppStorage','$r',stripTypeScriptTypes(code)+
    ';return {choice:new Choice(),hello:function(){return '+render+'}}')(system,{setOrCreate:(key,value)=>state.set(key,value)},key=>key)
  const view={get helloIcon(){return state.get('cindyCurrentAppIcon')}}
  await choice.read()
  assert.equal(hello.call(view),'app.media.icon_cat')
  for(const [name,resource] of [['wordmark','icon_wordmark'],['mark','icon_mark'],['','mobile_app_icon']]) {
    await choice.choose(name)
    assert.equal(hello.call(view),'app.media.'+resource)
  }
})


test('settings opens quota in the wide detail and keeps the narrow category list',()=>{
  const initial=Function(stripTypeScriptTypes(categories)+';return settingsInitialCategory')()
  for(const pageWidth of [390,800]) {
    const page=Object.assign(new Settings(),{pageWidth,category:initial(false),screen:'main'})
    assert.equal(detailKey(page),pageWidth===390?'home':'usage')
    assert.equal(page.onBackPress(),false)
  }
  assert.equal(initial(true),'connection')
})

test('B4 greeting measures the title and wrapped prompt before choosing the logo size',()=>{
  const tokens=read('components/common/UiSurfaceTokens.ets')+read('components/UiKit.ets')
  const values=tokens.match(/^export const (?:HELLO_LOGO(?:_COMPACT)?|UI_SPACE_(?:PAGE|SECTION|GROUP|INLINE)|CHAT_COMPOSER_MAX_WIDTH|UI_FONT_(?:TITLE_L|BODY)) = .*$/gm).join('\n').replaceAll('export ','')
  const Page=Function('FontWeight',stripTypeScriptTypes(values+'\nclass Page {'+methods('pages/NewSessionPage.ets',['measureGreeting'])+'}')+';return Page')({Bold:1})
  let title=36,prompt=22
  const measureTextSize=({maxLines})=>({height:2*(maxLines===1?title:prompt)})
  const page=Object.assign(new Page(),{helloName:'Ada',taskCopy:key=>key,getUIContext:()=>({getMeasureUtils:()=>({measureTextSize}),px2vp:px=>px/2})})
  const size=height=>{page.measureGreeting({width:460,height});return page.helloLogoSize}
  assert.deepEqual([194,193,92,91].map(size),[64,44,44,0])
  title=52
  prompt=60
  assert.deepEqual([248,194,107].map(size),[64,44,0])
})

test('B4 waits through keyboard and picker resize frames and remeasures font changes at fixed bounds',()=>{
  const timers=new Map()
  let id=0,scale=1
  const source=methods('pages/NewSessionPage.ets',['onGreetingCoverChanged','refreshGreeting'])
  const Page=Function('setTimeout','clearTimeout','UI_MOTION_FAST',stripTypeScriptTypes('class Page {'+source+'}')+';return Page')(
    fn=>{timers.set(++id,fn);return id},key=>timers.delete(key),150)
  const page=Object.assign(new Page(),{greetingTimer:-1,paneKeyboardInset:0,deviceMenuOpen:false,
    composerPickerOpen(){return this.deviceMenuOpen},measureGreeting(area){this.helloLogoSize=area.height>=200*scale?64:44}})
  for(const cover of ['paneKeyboardInset','deviceMenuOpen']) {
    page[cover]=cover==='paneKeyboardInset'?300:true
    page.onGreetingCoverChanged()
    page[cover]=cover==='paneKeyboardInset'?0:false
    page.onGreetingCoverChanged()
    for(const height of [105,160,220]) {
      page.greetingArea={height}
      page.refreshGreeting()
      assert.equal(page.helloLogoSize,0)
      assert.equal(timers.size,1)
    }
    timers.get(id)()
    timers.clear()
    assert.equal(page.helloLogoSize,64)
  }
  scale=1.5
  page.refreshGreeting()
  assert.equal(page.helloLogoSize,44)
})

test('warm file and usage wants return to the existing home and keep only one home in the stack', async () => {
  const home = 'pages/TaskListPage'
  for (const kind of ['share', 'usage']) {
    const stack = [home, 'pages/SettingsPage', 'pages/FileBrowserPage']
    const router = {
      getState: () => ({ name: stack.at(-1).split('/').at(-1) }),
      getStateByUrl: url => stack.filter(page => page === url),
      back: ({ url }) => { stack.splice(stack.lastIndexOf(url) + 1) },
      replaceUrl: ({ url }) => { stack[stack.length - 1] = url },
    }
    const services = {
      auth: { isLoggedIn: true }, receiveIncomingShare: async () => true,
      hasPendingRelayLink: () => false,
    }
    const path = 'entryability/EntryAbility.ets'
    const src = methods(path, ['onNewWant', 'openHomeForWant'])
    const Ability = Function('AppServices', 'router', 'isIncomingShareWant',
      stripTypeScriptTypes('class Ability {' + src + '}') + ';return Ability')(
      { instance: services }, router, () => kind === 'share')
    const ability = Object.assign(new Ability(), {
      acceptUsageCardWant: () => kind === 'usage', acceptDeepLinkWant: () => kind === 'task',
    })
    ability.onNewWant({})
    await Promise.resolve()
    assert.deepEqual(stack, [home])
  }
})

test('returning to the resident home runs a launcher quick action once', async () => {
  const homeUrl = 'pages/TaskListPage';
  const stack = [homeUrl, 'pages/SettingsPage', 'pages/FileBrowserPage'];
  const launched = [];
  const services = {
    taskAccountTransition: { active: false }, auth: { isLoggedIn: true, sessionEpoch: 1 }, usageCardOwner: 'owner',
    providerShareLinks: { takePresentation: () => false }, hasGiftUri: () => false, consumeSharedTaskOpen: () => null,
    consumeModuleInvitation: () => null, hasPendingRelayLink: () => false, peekPendingDeepLink: () => null,
    tasks: { deviceList: [] },
  };
  const router = {
    getState: () => ({ name: stack.at(-1).split('/').at(-1) }),
    getStateByUrl: url => stack.filter(page => page === url),
    back: ({ url }) => { stack.splice(stack.lastIndexOf(url) + 1); home.onPageShow(); },
  };
  const quick = read('core/shortcuts/QuickAction.ets').replace(/^export /gm, '');
  const source = quick + '\nclass Home {' + methods('pages/TaskListPage.ets', ['onPageShow', 'tryOpenPendingDeepLink', 'openQuick']) +
    '}\nclass Services {' + methods('core/AppServices.ets', ['acceptQuickAction', 'dropPendingTargets']) +
    '}\nclass Ability {' + methods('entryability/EntryAbility.ets', ['onNewWant', 'openHomeForWant', 'acceptUsageCardWant']) + '}';
  const { Home, Ability, Services } = Function('AppServices', 'router', 'isIncomingShareWant', '$r',
    stripTypeScriptTypes(source) + ';return { Home, Ability, Services }')({ instance: services }, router, () => false, key => key);
  Object.setPrototypeOf(services, Services.prototype);
  const home = Object.assign(new Home(), { opening:{clear(){}}, beginTarget() {}, draftHost: {},
    pageActive: true, routeVisit: 0, updateKeyboardAvoidance() {}, selectedDeviceId: '', tryOpenUsageCard() {}, scheduleErrorExpiry() {}, adoptSplitRouteSelection() {}, configureInbox() {},
    openNewSession: device => launched.push(device),
  });
  new Ability().onNewWant({ parameters: { quickAction: 'new' } });
  await Promise.resolve();
  assert.deepEqual(stack, [homeUrl]);
  assert.deepEqual(launched, ['']);
  home.onPageShow();
  assert.deepEqual(launched, ['']);
});

const homeUrl = 'pages/TaskListPage';
const settingsUrl = 'pages/SettingsPage';
const relayUri = 'cindy://app/relay';
const feedbackUri = 'cindy://public-group/cindy';

function setupWantRoutes(initial) {
  const stack = [...initial];
  const navigation = [];
  const router = {
    getParams: () => undefined,
    getState: () => ({ name: stack.at(-1).split('/').at(-1) }),
    getStateByUrl: url => stack.filter(page => page === url),
    back: ({ url } = {}) => {
      navigation.push('back');
      if (url === undefined) stack.pop();
      else stack.splice(stack.lastIndexOf(url) + 1);
    },
    replaceUrl: ({ url }) => { navigation.push('replace'); stack[stack.length - 1] = url; },
  };
  const appPath = 'core/AppServices.ets';
  const appSource = read(appPath);
  const invitationStart = appSource.indexOf('export class AppModuleInvitation');
  const invitation = appSource.slice(invitationStart, appSource.indexOf('\n}', invitationStart) + 2);
  const src = ['core/navigation/SessionDeepLink.ets', 'core/chat/ChatInviteLink.ets',
    'core/notifications/TaskCompletionPushModels.ets', 'core/shortcuts/QuickAction.ets'].map(read).join('\n') +
    '\n' + invitation + '\nclass Services {' + methods(appPath, ['onDeepLink', 'hasPendingRelayLink',
      'acceptDeepLinkUri', 'acceptModuleInvitation', 'receiveIncomingShare', 'acceptQuickAction', 'dropPendingTargets', 'announceTarget']) + '}\n' +
    'class Settings {' + methods('pages/SettingsPage.ets', ['aboutToAppear', 'openOfficialFeedback']) + '}\n' +
    'class Ability {' + methods('entryability/EntryAbility.ets', ['onNewWant', 'openHomeForWant', 'homeOnScreen',
      'acceptDeepLinkWant', 'acceptUsageCardWant']) + '}';
  const app = {};
  const { Services, Settings, Ability } = Function('AppServices', 'router', 'isIncomingShareWant', 'parseRelayJoinLink',
    'bundleManager', 'formInfo', '$r', stripTypeScriptTypes(src.replace(/^import .*$/gm, '').replace(/^export /gm, '')) +
    ';return { Services, Settings, Ability };')(
    app, router, want => want.action === 'ohos.want.action.sendData', uri => uri === relayUri,
    { BundleFlag: {}, getBundleInfoForSelfSync: () => ({ name: 'cindy' }) }, { FormParam: {} }, key => key);
  const changes = { onChanged: () => () => {} };
  const received = [];
  const services = app.instance = Object.assign(new Services(), {
    deepLinkListeners: [], pendingRelayLink: '', usageCardOwner: 'owner', taskAccountTransition: { active: false },
    auth: { ...changes, isLoggedIn: true, ensureDeviceId: async () => 'phone' },
    tasks: changes, voiceDictionary: changes, onStatus: changes.onChanged, loadDevices() {},
    taskCompletionPushPreference: {}, taskCompletionPush: { ...changes, refreshNotificationStatus() {} },
    acceptProviderShareUri: () => false, sharedInvitationKind: () => '', ensureIncomingShare: async () => {},
    incomingReceiver: { receive: async (want, bundle) => { received.push([want, bundle]); return true; } },
  });
  const settings = Object.assign(new Settings(), { syncPageState() {}, hydrateVoiceDictionary() {}, refreshDeletionAvailability() {} });
  if (initial.includes(settingsUrl)) settings.aboutToAppear();
  const ability = new Ability();
  return { stack, navigation, services, settings, ability, received };
}

test('a share delivered through the active settings listener and ability leaves a single home route', async () => {
  const shareWant = { action: 'ohos.want.action.sendData' };
  const sessionWant = { uri: 'cindy://session/task?deviceId=computer' };
  for (const [want, initial, expected, moves] of [
    [shareWant, [homeUrl, settingsUrl], [homeUrl], ['back']],
    [shareWant, [settingsUrl], [homeUrl], ['replace']],
    [sessionWant, [homeUrl, settingsUrl], [homeUrl], ['back']],
    [{ uri: relayUri }, [homeUrl, settingsUrl], [homeUrl, settingsUrl], ['replace', 'replace']],
  ]) {
    const { stack, navigation, services, ability, received } = setupWantRoutes(initial);
    const receive = services.receiveIncomingShare.bind(services);
    let receiving;
    services.receiveIncomingShare = (...args) => receiving = receive(...args);
    ability.onNewWant(want);
    if (want === shareWant) {
      assert.equal(await receiving, true);
      assert.deepEqual(received, [[want, 'cindy']]);
    }
    assert.deepEqual(stack, expected);
    assert.deepEqual(navigation, moves);
    assert.equal(services.hasPendingRelayLink(), want.uri === relayUri);
    if (want === sessionWant) assert.equal(services.pendingDeepLink.sessionId, 'task');
  }
});

test('official feedback from settings returns to home through the listener exactly once', () => {
  const { stack, navigation, settings, services } = setupWantRoutes([homeUrl, settingsUrl]);
  settings.openOfficialFeedback();
  assert.equal(services.pendingModuleInvitation.invitation, feedbackUri);
  assert.deepEqual(navigation, ['back']);
  assert.deepEqual(stack, [homeUrl]);
});

test('a public group want bypasses the settings listener and opens the existing home through the ability', t => {
  const { stack, navigation, ability, services } = setupWantRoutes([homeUrl, settingsUrl]);
  const openHome = t.mock.method(ability, 'openHomeForWant');
  ability.onNewWant({ uri: feedbackUri });
  assert.equal(services.pendingModuleInvitation.invitation, feedbackUri);
  assert.deepEqual(openHome.mock.calls.map(call => call.arguments), [[false]]);
  assert.deepEqual(navigation, ['back']);
  assert.deepEqual(stack, [homeUrl]);
});

test('a task notification clicked on the terminal goes back to the existing home', () => {
  const { stack, navigation, ability, services } = setupWantRoutes([homeUrl, 'pages/TerminalPage']);
  ability.onNewWant({ parameters: { version: 1, type: 'task_completed', sessionId: 'task' } });
  assert.equal(services.pendingDeepLink.sessionId, 'task');
  assert.deepEqual(stack, [homeUrl]);
  assert.deepEqual(navigation, ['back']);
});
