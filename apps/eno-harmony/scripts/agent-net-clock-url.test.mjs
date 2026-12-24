import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
import { URL as NativeUrl } from 'node:url';
import { connect, installUrlParser } from '../entry/src/main/ets/core/device-link/portable/index.js';
import { installSharingWebApis } from '../entry/src/main/ets/core/shared-tasks/portable/sharing.js';

const parseUrl = value => {
  const url = new NativeUrl(value);
  const { protocol, hostname, host, username, password, search, hash, pathname, href, origin } = url;
  return JSON.stringify({ protocol, hostname, host, username, password, search, hash, pathname, href, origin });
};

test('Harmony URL installation preserves origins and a native 401 retries once on relay time', async t => {
  const originalUrl = globalThis.URL;
  try {
    const installPlatform = () => installUrlParser(parseUrl, () => '{}');
    const installSharing = () => installSharingWebApis(parseUrl, () => '[]');
    for (const install of [[installPlatform, installSharing], [installSharing, installPlatform]]) {
      delete globalThis.URL;
      for (const run of install) run();
      assert.equal(new URL('https://relay.example:8443/api/agent-net/info').origin, 'https://relay.example:8443');
    }

    const localTime = Date.UTC(2026, 11, 24);
    const relayTime = localTime - 120_000;
    t.mock.timers.enable({ apis: ['Date'], now: localTime });
    const key = 'A'.repeat(43);
    const identity = { deviceId: 'phone', signingKey: key, transportKey: key };
    const certificate = { v: 2, networkId: 'network', subject: 'owner', ...identity, role: 'owner',
      issuedAt: localTime - 300_000, expiresAt: localTime + 300_000, serial: 'serial', signature: 'fixture' };
    const source = readFileSync(new NativeUrl('../entry/src/main/ets/core/device-link/AgentNetSocket.ets', import.meta.url), 'utf8');
    const wireSource = source.slice(source.indexOf('class AgentNetWire'), source.indexOf('export class AgentNetSocket implements'));
    const timestamps = [];
    const fakeWebSocket = {
      createWebSocket() {
        const events = new Map();
        return {
          on(name, callback) { events.set(name, callback); },
          async connect(_url, options) {
            const token = options.header.authorization.split(' ')[1];
            timestamps.push(JSON.parse(Buffer.from(token, 'base64url')).proof.at);
            queueMicrotask(() => events.get('error')({ code: 200, data: '401' }));
          },
          async close() {},
        };
      },
    };
    const AgentNetWire = new Function('webSocket', stripTypeScriptTypes(wireSource, { mode: 'transform' }) + '\nreturn AgentNetWire;')(fakeWebSocket);
    const relay = 'https://relay.example:8443';
    let probes = 0;
    await assert.rejects(connect(JSON.stringify({ baseUrl: relay, certificate, rootPublicKey: key, accountId: 'owner' }), {
      parseUrl,
      check() {},
      destroy() {},
      command(text) {
        const values = { identity, verify: true, sign: 'fixture', random: key };
        return JSON.stringify({ ok: true, value: values[JSON.parse(text).op] });
      },
      sha256: () => key,
      socket: (address, headers, callbacks) => new AgentNetWire(address, headers, callbacks),
      async binaryRequest(address) {
        probes++;
        assert.equal(address, relay + '/api/agent-net/info');
        return JSON.stringify({ status: 200, headers: { date: new Date(relayTime).toUTCString() }, body: '' });
      },
    }), /AGENT_NET_UPGRADE_401/);
    assert.deepEqual(timestamps, [localTime, relayTime]);
    assert.equal(probes, 1);
  } finally {
    globalThis.URL = originalUrl;
  }
});
