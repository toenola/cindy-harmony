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
const navigation = methods('pages/SettingsPage.ets', ['settingsSplit', 'openCategory', 'activeScreen', 'onBackPress']);
const Settings = Function(stripTypeScriptTypes(categories + 'class Settings {' + navigation + '}') + '\nreturn Settings;')();

function openAccounts(pageWidth) {
  const page = Object.assign(new Settings(), {
    pageWidth, screen: 'main', category: 'notifications',
    mainScreen() { this.view = this.settingsSplit() ? 'right:' + this.category : 'home'; },
    categoryScreen() { this.view = 'page:' + this.category; },
  });
  page.openCategory('accounts');
  page.activeScreen();
  return page;
}

test('wide account selection stays in split settings and does not consume system back', () => {
  const page = openAccounts(600);
  assert.equal(page.view, 'right:accounts');
  assert.equal(page.onBackPress(), false);
});

test('narrow account detail survives unfolding and folding, then back returns to settings home', () => {
  const page = openAccounts(599);
  assert.equal(page.view, 'page:accounts');
  page.pageWidth = 940;
  page.activeScreen();
  assert.equal(page.view, 'right:accounts');
  page.pageWidth = 459;
  page.activeScreen();
  assert.equal(page.view, 'page:accounts');
  assert.equal(page.onBackPress(), true);
  page.activeScreen();
  assert.equal(page.view, 'home');
});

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
  const src=methods('pages/SettingsPage.ets',['onPageShow','openDirectUsage','leaveUsage'])+methods('entryability/EntryAbility.ets',['onNewWant'])
  const Page=Function('AppServices','router',stripTypeScriptTypes(categories+'class Page {'+navigation+src+'}')+';return Page')({instance:services},router)
  const page=Object.assign(new Page(),{pageWidth:390,acceptUsageCardWant:()=>true})
  page.onPageShow()
  page.onNewWant({})
  assert.deepEqual([page.category,page.usageFormId,calls],['usage','123',[]])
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
})
