import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = path => readFileSync(new URL('../entry/src/main/ets/core/' + path + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '');
const models = read('resources/ResourceModels');
const runtime = Function(stripTypeScriptTypes(
  'const recordOrEmpty = value => value ?? {}; const readStr = (row,key) => typeof row[key] === "string" ? row[key] : "";' +
  'const readNum = (row,key,fallback) => typeof row[key] === "number" ? row[key] : fallback; class TeammateRosterEntry {}\n' +
  models + read('chat/HomeGroupRows') + read('chat/ChatResourceAdapter') + read('chat/HomeGroupDirectory')) +
  ';return {HomeGroupDirectory, homeGroups, mergeHomeGroups, HomeCompanionOrder, orderHomeCompanions, groupAvatarSlots}')();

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
  await directory.refresh('computer','en');
  directory.reconcile(['computer'],'en');
  assert.deepEqual(calls,[['computer','maker:remote-resources:list',undefined],['computer','maker:remote-resources:list','next']]);
  const cloud=runtime.homeGroups([],[{id:'same',kind:'group',name:'Cloud'}],[{roomId:'same',unread:3,mentioned:true,timestamp:80}],'');
  const result=runtime.mergeHomeGroups(rows,cloud,'');
  const native=runtime.mergeHomeGroups(rows,cloud,'Ａｄａ')[0];
  assert.deepEqual([native.id,native.deviceId,native.unread,native.picture],['native','computer',1,'https://example.com/group.png']);
  assert.deepEqual(result.map(row=>[row.id,row.deviceId,row.unread,row.mentioned]),[['native','computer',1,false],['same','',3,true]]);
  const order=result.map(row=>new runtime.HomeCompanionOrder(row.key(),row.deviceId?1:0,row.timestamp));
  order.push(new runtime.HomeCompanionOrder('companion',0,40));
  assert.deepEqual(runtime.orderHomeCompanions(order),[native.key(),cloud[0].key(),'companion']);
  directory.reconcile([],'en');
  assert.deepEqual(rows,[]);
});

test('group avatars keep iOS front-left back ordering and limit the orbit to five members',()=>{
  const slots=runtime.groupAvatarSlots;
  assert.deepEqual(slots(0,36,26),[]);
  assert.deepEqual(slots(2,36,26).map(s=>[s.index,s.size,s.x,s.y,s.ring]),[[1,26,0,0,0],[0,26,6,6,2]]);
  assert.deepEqual([3,4,8].map(n=>slots(n,44,30).map(s=>[s.index,Math.round(s.size*10)])),
    [[[2,224],[1,224],[0,224]],[[3,202],[2,202],[1,202],[0,202]],[[4,180],[3,180],[2,180],[1,180],[0,180]]]);
});
