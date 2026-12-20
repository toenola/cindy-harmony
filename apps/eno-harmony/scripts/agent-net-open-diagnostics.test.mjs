import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = name => readFileSync(new URL('../entry/src/main/ets/core/device-link/' + name + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '');
const socket = read('AgentNetSocket');
const methods = socket.slice(socket.indexOf('  connect(_url:'), socket.indexOf('  /** The phone'));
const logging = socket.slice(0, socket.indexOf('class AgentNetSocketConfig'));
const code = stripTypeScriptTypes(read('AgentNetOpenDiagnostics') + logging + 'class Socket {' + methods +
  "watchNetwork() { fail('watch'); }}", { mode:'transform' });

function fixture(warn) {
  const events=[];
  let now=1000, failAt='', error=new TypeError('private https://relay.example/session');
  const kit={getDefaultNet:async()=>({netId:42}), getNetCapabilities:async()=>({bearerTypes:[1]}), NetBearType:{BEARER_WIFI:1}};
  const log=(_domain,tag,format,...fields)=>events.push({tag,format,fields});
  const Socket=Function('hilog','connection','Date','AgentNetEngineOptions','AgentNetEngine','connect','fail',code+';return Socket')(
    {warn:warn??log,info:log},kit,{now:()=>now},class {},{async create(){fail('engine');return {}}},
    async()=>{fail('portable');return {close(){events.push('closed')}}},fail);
  function fail(step) { if(step===failAt) throw error; }
  return {events,kit,async attempt(step,thrown,elapsed=0) {
    failAt=step;
    error=thrown??error;
    now+=elapsed;
    const instance=Object.assign(new Socket(),{active:true,config:{},check:()=>fail('prepare'),lastForegroundAt:()=>900,
      destroy(){events.push('destroyed')},callbacks:{onOpen(){fail('notify')},onError(e){events.push(e.message)}}});
    instance.connect('',{});
    await new Promise(setImmediate);
  }};
}

const failures=events=>events.filter(event=>event.format?.includes('open failed')).map(event=>event.fields.slice(1));

test('Agent-Net reports all open phases without changing closure or the caller error',async()=>{
  const {events,attempt}=fixture();
  for(const phase of ['prepare','engine','portable','notify']) await attempt(phase);
  await attempt('watch',Object.assign(new Error('private-device'),{code:2100002}));
  assert.deepEqual(failures(events),[
    ['OTHER','AgentNetSocket.open','TypeError','false',0,'-'],
    ['NATIVE_ENGINE','AgentNetEngine.create','TypeError','false',0,'-'],
    ['PORTABLE_HANDSHAKE','portable.connect','TypeError','false',0,'-'],
    ['OTHER','AgentNetSocket.onOpen','TypeError','false',0,'-'],
    ['NETWORK_OBSERVER','AgentNetSocket.watchNetwork','Error','true',2100002,'-'],
  ]);
  assert.equal(events.filter(event=>event==='AGENT_NET_CONNECTION_FAILED').length,3);
  assert.equal(events.filter(event=>event==='closed').length,2);
  assert.deepEqual(events.find(event=>event.format?.includes('open attempt')).fields,[1,100,'present','wifi']);
  assert.doesNotMatch(JSON.stringify(events),/private|relay\.example/);
});

test('retries keep network snapshots and throttle identical failure details across socket instances',async()=>{
  const {events,kit,attempt}=fixture();
  const thrown={name:'private-user',code:'private-code',message:'private-token',stack:'private-stack'};
  await attempt('portable',thrown);
  kit.getDefaultNet=async()=>({netId:0});
  await attempt('portable',thrown,59999);
  kit.getDefaultNet=async()=>{throw Error('private-network')};
  await attempt('portable',thrown,1);
  assert.deepEqual(failures(events),Array.from({length:2},()=>['PORTABLE_HANDSHAKE','portable.connect','Unknown','false',0,'-']));
  assert.deepEqual(events.filter(event=>event.format?.includes('open attempt')).map(event=>event.fields),[
    [1,100,'present','wifi'],[2,60099,'absent','none'],[3,60100,'unknown','unknown'],
  ]);
  assert.doesNotMatch(JSON.stringify(events),/private/);
});

test('Agent-Net logs distinct approved error codes alongside the phase and omits unknown uppercase text', async () => {
  const { events, attempt } = fixture();
  await attempt('engine', new Error('AGENT_NET_NATIVE_EXPORTS_UNAVAILABLE'));
  await attempt('engine', Object.assign(new Error('private details'), { code: 'AGENT_NET_ENGINE_CLOSED' }));
  await attempt('engine', new Error('AGENT_NET_NATIVE_EXPORTS_UNAVAILABLE'));
  await attempt('portable', new Error('AGENT_NET_CLOSED_4410'));
  await attempt('portable', new Error('AGENT_NET_PRIVATE_TOKEN'));
  assert.deepEqual(failures(events), [
    ['NATIVE_ENGINE', 'AgentNetEngine.create', 'Error', 'false', 0, 'AGENT_NET_NATIVE_EXPORTS_UNAVAILABLE'],
    ['NATIVE_ENGINE', 'AgentNetEngine.create', 'Error', 'false', 0, 'AGENT_NET_ENGINE_CLOSED'],
    ['PORTABLE_HANDSHAKE', 'portable.connect', 'Error', 'false', 0, 'AGENT_NET_CLOSED_4410'],
    ['PORTABLE_HANDSHAKE', 'portable.connect', 'Error', 'false', 0, '-'],
  ]);
  assert.doesNotMatch(JSON.stringify(events), /private details|AGENT_NET_PRIVATE_TOKEN/);
});

test('Agent-Net still destroys the engine and reports the caller error when logging throws', async () => {
  let warnings = 0;
  const { events, attempt } = fixture(() => {
    warnings += 1;
    throw new Error('logger unavailable');
  });
  await attempt('engine', new Error('AGENT_NET_NATIVE_EXPORTS_UNAVAILABLE'));
  assert.equal(warnings, 1);
  assert.deepEqual(events.filter(event => typeof event === 'string'), ['destroyed', 'AGENT_NET_CONNECTION_FAILED']);
});
