import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { runInNewContext } from 'node:vm';

const html = readFileSync(new URL('../entry/src/main/resources/rawfile/desktop/video.html', import.meta.url), 'utf8');
const program = html.slice(html.indexOf('<script>') + 8, html.lastIndexOf('</script>'));
const relay = { expiresAt: new Date(Date.now() + 600_000).toISOString(), iceServers: [{ urls: ['turn:relay.example.test:3478?transport=udp'], username: 'test', credential: 'test' }] };
const flush = async () => { for (let step = 0; step < 30; step++) await Promise.resolve(); };

function viewer() {
  const peers = [], messages = [], timers = new Map(), nodes = new Map();
  let nextTimer = 0;
  const schedule = (callback, delay) => { timers.set(++nextTimer, { callback, delay }); return nextTimer; };
  const cancel = id => timers.delete(id);
  const empty = () => {};
  const element = () => ({
    style: { setProperty: empty }, classList: { add: empty, remove: empty, toggle: empty },
    addEventListener: empty, removeEventListener: empty, removeAttribute(name) { delete this[name]; },
    setAttribute: empty, setSelectionRange: empty, blur: empty, focus: empty, getContext: () => null, getBoundingClientRect: () => ({width: 800, height: 600}),
    clientWidth: 800, clientHeight: 600, pause: empty, play: async () => {},
  });
  const getElementById = id => {
    if (!nodes.has(id)) nodes.set(id, element());
    return nodes.get(id);
  };
  class Peer {
    connectionState = 'new';
    iceGatheringState = 'complete';
    constructor(config) { this.config = config; peers.push(this); }
    createDataChannel() { return { readyState: 'open', close: empty }; }
    addTransceiver() {}
    async createOffer() { return { sdp: 'offer' }; }
    async setLocalDescription(description) { this.localDescription = description; }
    async setRemoteDescription(description) { this.remoteDescription = description; }
    async addIceCandidate() {}
    async getStats() { return new Map(); }
    close() { this.connectionState = 'closed'; }
  }
  const document = { getElementById, body: element(), documentElement: element(), ...element() };
  const window = { ...element(), navigator: {}, RTCPeerConnection: Peer,
    CindyVideo: { postMessage(raw) {
      const message = JSON.parse(raw);
      messages.push(message);
      if (message.type !== 'request') return;
      queueMicrotask(() => window.desktopVideo({ type: 'reply', id: message.id,
        value: message.message.op === 'iceConfig' ? relay : message.message.op === 'offer' ? { sdp: 'answer' } :
          { attemptId: message.message.attemptId, candidates: [], next: 0, complete: true } }));
    } } };
  runInNewContext(program, { window, document, RTCPeerConnection: Peer, performance, TextEncoder, URL, navigator: window.navigator,
    ResizeObserver: class { observe() {} },
    matchMedia: () => ({matches: false, addEventListener: empty, removeEventListener: empty}),
    setTimeout: schedule, clearTimeout: cancel, setInterval: schedule, clearInterval: cancel,
    requestAnimationFrame: callback => schedule(callback, 16), cancelAnimationFrame: cancel }, {displayErrors: false});
  let configuration = 0;
  const init = (route, quality = 'auto') => window.desktopVideo({ type: 'init', configuration: ++configuration, route,
    lease: { lease: 'lease', display: { width: 800, height: 600 } },
    caps: { trickleIce: true, iceTransportPolicy: true, videoSettings: true }, settings: { quality, fps: 30, audio: false } });
  const advance = delay => {
    const next = [...timers].find(([, entry]) => entry.delay === delay);
    assert.ok(next, 'timer ' + delay);
    cancel(next[0]); next[1].callback();
  };
  return { init, advance, peers, messages, timers, stop: () => window.desktopVideo({ type: 'stop' }),
    image: getElementById('image'), video: getElementById('video') };
}

function offers(run) { return run.messages.filter(row => row.message?.op === 'offer').map(row => row.message.iceRoute); }

test('the packaged viewer uses TURN after preferred direct fails and keeps direct-only retries direct', async () => {
  for (const [preference, nextRoute] of [['preferDirect', 'relay'], ['direct', 'direct']]) {
    const run = viewer();
    run.init(preference);
    await flush();
    assert.deepEqual(offers(run), ['direct']);
    run.advance(4000);
    assert.equal(run.messages.findLast(row => row.type === 'video').directFailed, preference === 'direct');
    run.advance(1000);
    await flush();
    assert.deepEqual(offers(run), ['direct', nextRoute]);
    assert.equal(run.peers[1].config.iceTransportPolicy === 'relay', nextRoute === 'relay');
  }
});

test('changing quality keeps preferred direct on its recovered TURN route until stopped', async () => {
  const run = viewer();
  run.init('preferDirect');
  await flush();
  run.advance(4000);
  run.advance(1000);
  await flush();
  assert.deepEqual(offers(run), ['direct', 'relay']);

  run.init('preferDirect', 'hd');
  await flush();
  assert.deepEqual(offers(run), ['direct', 'relay', 'relay']);
  assert.equal(run.messages.findLast(row => row.message?.op === 'offer').message.settings.quality, 'hd');

  run.stop();
  run.init('preferDirect');
  await flush();
  assert.deepEqual(offers(run), ['direct', 'relay', 'relay', 'direct']);
});

test('two direct first-frame timeouts switch preferred video to relay and stopping clears the picture', async () => {
  const run = viewer();
  run.init('preferDirect');
  await flush();
  for (const delay of [1000, 3000, 8000, null]) {
    const peer = run.peers.at(-1);
    peer.connectionState = 'connected';
    peer.onconnectionstatechange();
    run.advance(5000);
    if (delay !== null) { run.advance(delay); await flush(); }
  }
  assert.deepEqual(offers(run), ['direct', 'direct', 'relay', 'relay']);
  assert.ok(![...run.timers.values()].some(({delay}) => [1000, 3000, 8000].includes(delay)));
  run.image.src = 'last-image';
  run.video.srcObject = {};
  run.stop();
  assert.equal(run.image.src, undefined);
  assert.equal(run.video.srcObject, null);
});

test('a displayed frame breaks the run of direct first-frame timeouts',async()=>{
  const run=viewer()
  run.init('preferDirect')
  await flush()
  const connected=()=>{
    const peer=run.peers.at(-1)
    peer.connectionState='connected'
    peer.onconnectionstatechange()
  }
  connected()
  run.advance(5000);run.advance(1000);await flush()
  connected()
  Object.assign(run.video,{readyState:4,videoWidth:800,videoHeight:600})
  run.video.onplaying()
  for(let i=0;i<12&&!run.messages.some(m=>m.type==='video'&&m.active);i++)run.advance(16)
  assert.ok(run.messages.some(m=>m.type==='video'&&m.active))
  run.init('preferDirect','hd');await flush()
  connected()
  run.advance(5000);run.advance(1000);await flush()
  assert.equal(offers(run).at(-1),'direct')
})

test('only a streaming event for the active attempt acknowledges a picture',()=>{
  const source=readFileSync(new URL('../native/portable/desktopVideo.ts',import.meta.url),'utf8')
  let shown=0
  const event=Function('current','media','videoRoute','post',source.slice(source.indexOf('function event('),source.indexOf('const viewer ='))+';return event')(
    {lease:{lease:1}},{streaming:id=>id==='current'},{pictureShown(){shown++}},()=>{})
  for(const attemptId of ['stale','current'])event({type:'streaming',epoch:1,attemptId})
  assert.equal(shown,1)
})
