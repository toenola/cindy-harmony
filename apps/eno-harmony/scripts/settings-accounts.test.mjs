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
