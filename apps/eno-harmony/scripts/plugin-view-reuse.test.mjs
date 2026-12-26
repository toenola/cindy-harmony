import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { registerHooks } from 'node:module';
import test from 'node:test';

const bundle = new URL('../entry/src/main/ets/core/plugin-view/view.js', import.meta.url).href;
registerHooks({
  resolve: (name, context, next) => name === '@ohos.url'
    ? { url: 'data:text/javascript,export default { URL }', shortCircuit: true } : next(name, context),
  load: (url, context, next) => url === bundle
    ? { format: 'module', source: readFileSync(new URL(url), 'utf8'), shortCircuit: true } : next(url, context),
});
const { McpAppMeasuredHeights, PluginView } = await import(bundle);

const sha256 = text => createHash('sha256').update(text).digest('hex');
const page = text => ('<p>' + text + '</p>').padEnd(20_000, 'x');
const origin = 'https://page.invalid';

function computer(html = page('first')) {
  const host = { html, opens: [], closed: [], fullPages: 0, forcedRef: '' };
  host.handle = async input => {
    if (input.op === 'poll') return new Promise(() => {});
    if (input.op === 'teardown') host.closed.push(input.viewId);
    if (input.op !== 'open') return undefined;
    host.opens.push(input);
    const document = { viewId: 'view-' + host.opens.length, csp: "default-src 'self'", html: host.html };
    if (input.htmlCacheHashes?.includes(sha256(host.html)))
      return { ...document, html: '', htmlRef: host.forcedRef || sha256(host.html) };
    host.fullPages += 1;
    return document;
  };
  return host;
}

function card(host, { owner, device = 'desk', keyboard = false, heights = new McpAppMeasuredHeights(null, () => {}),
  ownerCurrent = () => true, declaredHeight = 0 }) {
  const states = [];
  const view = new PluginView(owner, device, 'task', 'card', 'key', host.handle, () => {}, () => {},
    state => states.push(state), () => {},
    { ownerCurrent, digest: async text => sha256(text), keyboardVisible: () => keyboard, heights, declaredHeight });
  return {
    view, states, last: () => states.at(-1),
    open: async () => {
      await view.open('https://proxy.invalid/proxy.html', origin, 'light', 'en');
      return view.file(origin + '/resource.html').body;
    },
    send: (method, params = {}) => view.receive(JSON.stringify({ key: 'key', message: { jsonrpc: '2.0', method, params } })),
  };
}

async function openOnce(host, options) {
  const probe = card(host, options);
  try { return await probe.open(); } finally { probe.view.close(); }
}

test('an unchanged page is reopened by digest and a changed page is downloaded again', async () => {
  const host = computer();
  const first = await openOnce(host, { owner: 'reuse' });
  assert.equal(host.opens[0].htmlCacheHashes, undefined);
  assert.equal(await openOnce(host, { owner: 'reuse' }), first);
  assert.deepEqual(host.opens[1].htmlCacheHashes, [sha256(host.html)]);
  assert.equal(host.fullPages, 1);
  host.html = page('second');
  assert.ok((await openOnce(host, { owner: 'reuse' })).includes('<p>second</p>'));
  assert.equal(host.fullPages, 2);
});

test('a page is never offered to another computer or another account', async () => {
  const host = computer();
  await openOnce(host, { owner: 'a' });
  await openOnce(host, { owner: 'a', device: 'laptop' });
  await openOnce(host, { owner: 'b' });
  await openOnce(host, { owner: 'a' });
  assert.deepEqual(host.opens.map(input => input.htmlCacheHashes), [undefined, undefined, undefined, undefined]);
  assert.equal(host.fullPages, 4);
});

test('a page received while the account changes is neither shown nor kept', async () => {
  const host = computer();
  let current = true;
  const handle = host.handle;
  host.handle = async input => {
    const reply = await handle(input);
    if (input.op === 'open') current = false;
    return reply;
  };
  await assert.rejects(openOnce(host, { owner: 'leaving', ownerCurrent: () => current }), /MCP_APP_OWNER_CHANGED/);
  current = true;
  host.handle = handle;
  await openOnce(host, { owner: 'leaving' });
  assert.equal(host.opens[1].htmlCacheHashes, undefined);
});

test('a reference that does not match closes the view and reopens it in full once', async () => {
  const host = computer();
  await openOnce(host, { owner: 'mismatch' });
  host.closed = [];
  host.forcedRef = 'f'.repeat(64);
  const probe = card(host, { owner: 'mismatch' });
  assert.ok((await probe.open()).includes('<p>first</p>'));
  assert.deepEqual(host.closed, ['view-2']);
  assert.equal(host.opens.length, 3);
  assert.equal(host.opens[2].htmlCacheHashes, undefined);
  assert.equal(host.opens[2].viewPackage, 1);
  probe.view.close();
});

test('short pages are not kept', async () => {
  const host = computer('<p>short</p>');
  await openOnce(host, { owner: 'short' });
  await openOnce(host, { owner: 'short' });
  assert.equal(host.opens[1].htmlCacheHashes, undefined);
});

test('a ready page that reports no size expands to 320 after 1.5 seconds', async context => {
  const probe = card(computer(), { owner: 'grace' });
  probe.view.setWidth(360);
  context.mock.timers.enable({ apis: ['setTimeout'] });
  await probe.open();
  assert.deepEqual(probe.last(), { loading: true, height: 320, unmeasured: true });
  probe.send('ui/notifications/initialized');
  context.mock.timers.tick(1499);
  assert.deepEqual(probe.last(), { loading: false, height: 320, unmeasured: true });
  context.mock.timers.tick(1);
  assert.equal(probe.last().unmeasured, false);
  probe.view.close();
  context.mock.timers.reset();
});

test('a measured height is recorded per width and restored on reopening', async context => {
  const heights = new McpAppMeasuredHeights(null, () => {});
  const probe = card(computer(), { owner: 'height', heights });
  probe.view.setWidth(360);
  context.mock.timers.enable({ apis: ['setTimeout'] });
  await probe.open();
  probe.send('ui/notifications/size-changed', { height: 214 });
  context.mock.timers.tick(500);
  assert.deepEqual([probe.last().height, probe.last().unmeasured], [214, false]);
  probe.view.close();
  context.mock.timers.reset();
  const again = card(computer(), { owner: 'height', heights });
  again.view.setWidth(360);
  assert.deepEqual([again.last().height, again.last().unmeasured], [214, false]);
  const wide = card(computer(), { owner: 'height', heights });
  wide.view.setWidth(700);
  assert.deepEqual([wide.last().height, wide.last().unmeasured], [320, true]);
  heights.dispose();
});

test('a height measured while the keyboard is open is shown but not recorded', async context => {
  const heights = new McpAppMeasuredHeights(null, () => {});
  const probe = card(computer(), { owner: 'keyboard', heights, keyboard: true });
  probe.view.setWidth(360);
  context.mock.timers.enable({ apis: ['setTimeout'] });
  await probe.open();
  probe.send('ui/notifications/size-changed', { height: 150 });
  context.mock.timers.tick(500);
  assert.equal(probe.last().height, 150);
  assert.equal(heights.get(JSON.stringify(['desk', 'task', 'card']), 360), undefined);
  probe.view.close();
  context.mock.timers.reset();
});

test('a recorded height that loads after the card opened is applied', () => {
  const heights = new McpAppMeasuredHeights(undefined, () => {});
  const probe = card(computer(), { owner: 'late', heights });
  probe.view.setWidth(360);
  assert.equal(probe.last().unmeasured, true);
  heights.restore(JSON.stringify([[JSON.stringify(['desk', 'task', 'card']), 360, 412]]));
  probe.view.adoptRememberedHeight();
  assert.deepEqual([probe.last().height, probe.last().unmeasured], [412, false]);
});
