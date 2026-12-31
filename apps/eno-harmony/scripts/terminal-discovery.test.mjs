import assert from 'node:assert/strict';
import {test} from 'node:test';
import {stripTypeScriptTypes} from 'node:module';
import {readFile} from 'node:fs/promises';
import {generateKeyPairSync,sign,verify} from 'node:crypto';

async function portable(name){
  const file=new URL('../entry/src/main/ets/core/device-link/portable/'+name+'.js',import.meta.url);
  return import('data:text/javascript;base64,'+(await readFile(file)).toString('base64'));
}
const {terminal,shortcut}=await portable('terminal');
const {discovery}=await portable('discovery');
const sessionId='test_one',generation='g1';
const open={sessionId,generation,shellId:'bash',shellDisplayName:'Bash',cwd:'/',pid:1,cols:80,rows:24,cursor:0,status:'running'};
const data=(seq,chunk)=>({sessionId,generation,event:{type:'data',seq,chunk}});
function fixture(handle){
  const calls=[];
  let frame;
  const session=terminal(async req=>{
    calls.push(req);
    if(req.op==='status')return {enabled:true};
    if(req.op==='open')return open;
    return handle?.(req);
  },f=>{frame=f});
  return {session,calls,frame:()=>frame,text:()=>frame.lines.flatMap(l=>l.spans.map(s=>s.text)).join('')};
}
test('replay merges gap, delayed pushes and exit exactly once',async t=>{
  const gate=Promise.withResolvers();
  const f=fixture(r=>r.op==='read'?gate.promise:undefined);
  t.after(()=>f.session.close());
  await f.session.connect('auto',false);
  f.session.push(data(1,'A'));
  f.session.push(data(3,'C'));
  f.session.push(data(4,'D'));
  f.session.push({sessionId,generation,event:{type:'exit',cursor:4,exit:{code:0,signal:null}}});
  gate.resolve({sessionId,generation,chunks:[{seq:2,data:'B'},{seq:3,data:'C'}],cursor:3});
  await new Promise(resolve=>setImmediate(resolve));
  assert.equal(f.text(),'ABCD');
  assert.equal(f.frame().phase,'exited');
  assert.equal(f.calls.find(r=>r.op==='read').cursor,1);
});
test('ANSI, Chinese, generation, input bytes and revocation',async t=>{
  const f=fixture();
  t.after(()=>f.session.close());
  await f.session.connect('zsh',false);
  f.session.push({...data(1,'stale'),generation:'g2'});
  f.session.push(data(1,'\x1b[31m你好\x1b[0m'));
  assert.equal(f.text(),'你好');
  assert.equal(f.frame().lines[0].spans[0].tone,'red');
  assert.equal(f.session.write('界'.repeat(5462)),false);
  assert.equal(f.session.write(shortcut('C')),true);
  f.session.push({sessionId,generation,event:{type:'closed',reason:'revoked'}});
  assert.equal(f.session.write('ignored'),false);
  assert.deepEqual(f.calls.filter(r=>r.op==='write').map(r=>r.data),['\x03']);
});
test('column resize immediately rewraps output while row resize keeps the snapshot', async t => {
  const f = fixture();
  t.after(() => f.session.close());
  await f.session.connect('auto', false);
  f.session.push(data(1, 'abcdef'));
  const before = f.frame();

  f.session.resize(720, 450);
  assert.equal(f.frame(), before);

  f.session.resize(27, 450);
  assert.deepEqual(f.frame().lines.map(line => line.spans.map(span => span.text).join('')), ['abc', 'def']);
  assert.equal(f.calls.some(request => request.op === 'resize'), false);
});
test('ping recovers tail when exit arrives without cursor',async t=>{
  const f=fixture(r=>r.op==='ping'?{ok:true,status:'exited',exit:{code:1,signal:null}}:
    {sessionId,generation,chunks:[{seq:1,data:'last'}],cursor:1,truncated:true});
  t.after(()=>f.session.close());
  await f.session.connect('auto',false);
  await f.session.ping();
  assert.equal(f.text(),'last');
  assert.equal(f.frame().truncated,true);
  assert.equal(f.frame().phase,'exited');
});
test('close during open releases late session',async()=>{
  const gate=Promise.withResolvers();
  const calls=[];
  const s=terminal(async r=>{
    calls.push(r.op);
    if(r.op==='status')return {enabled:true};
    if(r.op==='open')return gate.promise;
  },()=>{});
  const started=s.connect('auto',false);
  await Promise.resolve();
  s.close();
  gate.resolve(open);
  await started;
  assert.deepEqual(calls,['status','open','close']);
});
test('signed discovery requires live certificate, port, private address, clock and fresh nonce',async t=>{
  const keys=generateKeyPairSync('ed25519');
  const key=keys.publicKey.export({format:'der',type:'spki'}).subarray(-32).toString('base64url');
  const signText=text=>sign(null,Buffer.from(text),keys.privateKey).toString('base64url');
  const candidates=[];
  let receive,publication,stops=0;
  const command=req=>{
    if(req.op==='identity')return {deviceId:'self',transportKey:'selfKey',signingKey:key};
    if(req.op==='random')return '0123456789abcdef';
    if(req.op==='sign')return signText(req.text);
    if(req.op==='verify')return req.key===key&&verify(null,Buffer.from(req.text),keys.publicKey,Buffer.from(req.signature,'base64url'));
  };
  const lan=discovery({networkId:'net',port:13000,peers:()=>new Map([['peer','online']]),certificateFor:id=>id==='peer'?{networkId:'net',transportKey:'peerKey',signingKey:key}:undefined,
    onCandidate:(...args)=>candidates.push(args)},command,()=>{},()=>({
      foreground:()=>true,
      onForeground:()=>({remove(){}}),
      addListener(name,cb){receive=cb;return {remove(){}}},
      async startLan(port,txt){publication=JSON.parse(txt);return 'one'},
      async stopLan(){stops++}
    }));
  t.after(()=>lan.close());
  lan.start();
  await new Promise(resolve=>setImmediate(resolve));
  assert.ok(Object.values(publication).every(v=>v.length<=200));
  function send(patch={},host='192.168.1.3',bad=false){
    const b={v:2,network:'net',device:'peer',key:'peerKey',port:13001,at:Date.now(),nonce:'1234567890abcdef',...patch};
    b.signature=signText(JSON.stringify(['cindy-agent-net-lan/2',b.network,b.device,b.key,b.port,b.at,b.nonce]));
    if(bad)b.at++;
    const txt=Object.fromEntries(Buffer.from(JSON.stringify(b)).toString('base64url').match(/.{1,200}/g).map((v,i)=>['b'+i,v]));
    receive({id:'one',port:13001,addresses:[host],txt});
  }
  send({port:13002});send({network:'other'});send({device:'unknown'});send({key:'changed'});
  send({at:Date.now()-16000});send({},'8.8.8.8');send({},undefined,true);
  assert.equal(candidates.length,0);
  send();send();
  assert.deepEqual(candidates,[['peer',{address:'192.168.1.3',port:13001}]]);
  lan.close();send({nonce:'abcdef1234567890'});
  assert.equal(candidates.length,1);
  assert.equal(stops,1);
});

const lanSource=await readFile(new URL('../entry/src/main/ets/core/device-link/AgentNetLan.ets',import.meta.url),'utf8');
const createLanClass=Function('mdns','util','setInterval','clearInterval',
  stripTypeScriptTypes(lanSource.replace(/^import .*$/gm,'').replace('export class','class'))+'\nreturn AgentNetLan');

for(const restart of ['port change','background and foreground']){
  test('discovery releases the previous search when registration overlaps a '+restart,async t=>{
    const registering=Promise.withResolvers(),release=Promise.withResolvers();
    let searches=0,seq=0,active=true,foreground;
    const intervals=new Set();
    const mdns={
      createDiscoveryService:()=>({on(){},off(){},startSearchingMDNS(){searches++},stopSearchingMDNS(){searches--}}),
      async addLocalService(_context,service){
        if(service.serviceName==='cindy-1'){registering.resolve();await release.promise}
        return service;
      },
      async removeLocalService(){}
    };
    const NativeLan=createLanClass(mdns,{generateRandomUUID:()=>String(++seq)},(_fn,ms)=>{
      assert.equal(ms,5000);
      const timer=Symbol();
      intervals.add(timer);
      return timer;
    },timer=>intervals.delete(timer));
    const lan=discovery({networkId:'net',port:13000,peers:()=>new Map([['peer','online']])},
      req=>req.op==='identity'?{deviceId:'self',transportKey:'key'}:'0123456789abcdef',()=>{},
      ()=>new NativeLan({},()=>active,listener=>{foreground=listener;return {remove(){}}}));
    t.after(()=>lan.close());
    lan.start();
    await registering.promise;
    if(restart==='port change')lan.updatePort(13001);
    else {active=false;foreground(false);active=true;foreground(true)}
    release.resolve();
    await new Promise(resolve=>setImmediate(resolve));
    assert.equal(seq,2);
    assert.deepEqual([searches,intervals.size],[1,1]);
    lan.close();
    assert.deepEqual([searches,intervals.size],[0,0]);
  });
}

test('multiline terminal paste strips escapes, masks secure previews and respects cancellation',async t=>{
  const f=fixture()
  t.after(()=>f.session.close())
  await f.session.connect('auto',false)
  let preview
  await f.session.sendDraft('a\r\n\x1b[200~b\x1b[201~\x03','',true,async text=>{preview=text;return false})
  assert.equal(preview,'•\n•')
  assert.equal(f.calls.some(r=>r.op==='write'),false)
  await f.session.sendDraft('a\nb','',false,async()=>true)
  assert.equal(f.calls.at(-1).data,'a\rb')
})
test('terminal clear sends Ctrl+L, keeps bracketed paste and replacement keeps prior output',async t=>{
  const f=fixture()
  t.after(()=>f.session.close())
  await f.session.connect('auto',false)
  f.session.push(data(1,'\x1b[?2004h'))
  f.session.clear()
  assert.equal(f.calls.at(-1).data,'\x0c')
  await f.session.sendDraft('a\nb','',false,async()=>assert.fail())
  assert.equal(f.calls.at(-1).data,'\x1b[200~a\rb\x1b[201~')
  f.session.push(data(2,'previous'))
  f.session.disconnect('offline')
  await f.session.connect('auto',false)
  assert.match(f.text(),/previous/)
  await f.session.sendDraft('a\nb','',false,async()=>false)
  assert.equal(f.calls.at(-1).op,'open')
})

test('terminal clipboard cancellation preserves the draft and never writes to a reconnected shell',async t=>{
  const page = await readFile(new URL('../entry/src/main/ets/pages/TerminalPage.ets',import.meta.url),'utf8')
  const methods = page.match(/  private async (?:sendDraft|pasteInput)\([\s\S]*?\n  }/g)
  const gate=Promise.withResolvers()
  const clipboard={getSystemPasteboard:()=>({getData:async()=>({getPrimaryText:()=>'\r\nsecond'})})}
  const Page=Function('pasteboard','uiConfirm','uiConfirmCopy','$r',
    stripTypeScriptTypes('class Page {\n'+methods.join('\n')+'\n}',{mode:'transform'})+';return Page')(
      clipboard,()=>gate.promise,(...args)=>args,key=>key)
  const f=fixture()
  t.after(()=>f.session.close())
  await f.session.connect('auto',false)
  const view=Object.assign(new Page(),{session:f.session,active:true,draft:'first',getUIContext(){}})
  const pending=view.pasteInput()
  await new Promise(resolve=>setImmediate(resolve))
  assert.equal(f.calls.some(r=>r.op==='write'),false)
  f.session.disconnect('offline')
  await f.session.connect('auto',false)
  gate.resolve(true)
  await pending
  assert.equal(view.draft,'first')
  assert.equal(f.calls.some(r=>r.op==='write'),false)
})

test('secure multiline input exits privacy mode only on successful submission with a key', async () => {
  const page = await readFile(new URL('../entry/src/main/ets/pages/TerminalPage.ets',import.meta.url),'utf8')
  const method = page.match(/  private async sendDraft\([\s\S]*?\n  }/)[0]
  const Page = Function(stripTypeScriptTypes('class Page {\n'+method+'\n}',{mode:'transform'})+';return Page')()
  for (const [key, sent] of [['',true],['\r',false],['\r',true]]) {
    const view = Object.assign(new Page(), {secure:true,draft:'a\nb',session:{sendDraft:async()=>sent}})
    await view.sendDraft(view.draft,key)
    assert.equal(view.secure, !(sent && key))
  }
})
