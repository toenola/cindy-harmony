// Tier 1. Exercise Harmony task recovery against a deterministic system-agent and filesystem fixture.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'
const source = readFileSync(new URL('../entry/src/main/ets/core/files/WorkdirSystemDownload.ets', import.meta.url),'utf8')
const load = new Function('request','fileIo','util','WORKDIR_DOWNLOAD_MAX_BYTES',
  stripTypeScriptTypes(source.replace(/^import .*;$/gm,'').replaceAll('export class','class'),{mode:'transform'}) +
  '\nreturn {WorkdirSystemDownload,DownloadReceipt}')
function fixture(code) {
  let event, polls=0, opened=0
  const fs={accessSync:()=>true,listFileSync:()=>[],statSync:()=>({size:4}),OpenMode:{},openSync:()=>({fd:1}),writeSync(){},closeSync(){},renameSync(){}}
  const task={tid:'7',config:{extras:{object:'immutable',receipt:'receipt'}},
    on(_,fn){event=fn},off(){},resume(){event({statusCode:code})}}
  const agent={State:{COMPLETED:64,PAUSED:48},getTask:async()=>{opened++;return task},show:async()=>({
    progress:{sizes:[4],processed:polls?4:2,state:polls++?64:48}})}
  const {WorkdirSystemDownload,DownloadReceipt}=load({agent},fs,{},100*1024*1024)
  const row=Object.assign(new DownloadReceipt(),{id:'receipt',size:4,task:'7',object:'immutable'})
  const service=new WorkdirSystemDownload({cacheDir:'/private-fixture'})
  return {row,run:check=>service.follow(row,()=>true,()=>{},check),opened:()=>opened}
}
test('find original task and finish a resumed 206',async()=>{const f=fixture(206);assert(await f.run());assert.equal(f.opened(),1);assert(f.row.ready)})
for(const code of [200,403,404,416])test('discard partial on HTTP '+code,async()=>{const f=fixture(code);await assert.rejects(f.run(),/DOWNLOAD_RESTART/);assert(!f.row.ready)})
test('different object cannot resume the old task',async()=>{const f=fixture(206);f.row.object='different';await assert.rejects(f.run(),/DOWNLOAD_RESTART/)})
test('a completed file is available again after cancelled or failed export without downloading',async()=>{
  const f=fixture(206);f.row.ready=true;assert(await f.run());assert.equal(f.opened(),0)
})
test('system resume refuses a changed host file before continuing the old object',async()=>{
 const f=fixture(206)
 await assert.rejects(f.run(async()=>false),/DOWNLOAD_CHANGED/)
 assert.equal(f.row.ready,false)
})
