import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
import * as view from '../entry/src/main/ets/core/messages/portable/taskPresentation.js'
const read=name=>readFileSync(new URL('../entry/src/main/ets/'+name+'.ets',import.meta.url),'utf8')
function build(source,names,scope={}){
  return Function(...Object.keys(scope),stripTypeScriptTypes(source.replace(/^import [\s\S]*?from ['"][^'"]+['"];?$/gm,'').replace(/^export /gm,''),{mode:'transform'})+'\nreturn {'+names+'}')(...Object.values(scope))
}
const methods=(file,names)=>names.map(name=>read(file).match(new RegExp('  (?:private )?(?:async )?'+name+'\\([\\s\\S]*?\\n  }'))?.[0]).join('\n')
const page=(file,names,scope={})=>new (build('class Page {'+methods(file,names)+'}','Page',scope).Page)()

test('failed target lookup retries the same line without displaying page zero',async()=>{
 let failed=true
 const doc=page('components/common/PagedTextDocument',['open'],{locateTextPageLine:async(_,line)=>{
  assert.equal(line,75)
  if(failed)throw Error()
  return {page:4,row:9}
 }})
 const calls=[]
 Object.assign(doc,{live:true,initialLine:75,show:(...args)=>calls.push(args)})
 await doc.open()
 assert.deepEqual(calls,[])
 assert.equal(doc.lookupFailed,true)
 failed=false
 await doc.open()
 assert.equal(doc.lookupFailed,false)
 assert.deepEqual(calls,[[4,9]])
})
test('Markdown exports only speaker, portable content and attachment names',()=>{
 const result=view.shareMarkdown([{kind:'user',body:'[public](https://example.org) [private](cindy://device/hidden) /'+'Users/alice/private.txt',names:['/data/storage/el2/base/report.pdf'],author:{name:'accountId'},deviceId:'laptop'}, {kind:'assistant',body:'**done**',names:[]}],'You','Assistant','Files')
 assert.match(result,/## You[\s\S]*https:\/\/example.org[\s\S]*report.pdf[\s\S]*## Assistant[\s\S]*\*\*done\*\*/)
 assert.doesNotMatch(result,/accountId|laptop|cindy:|hidden|alice|storage/)
})

test('verification reports 256 KiB chunks and aborts before reading the next chunk',async()=>{
 const source=read('core/attachments/AttachmentUpload').match(/export async function sha256Hex[\s\S]*?\n}/)[0]
 const chunks=[],reports=[]
 const {sha256Hex}=build(source,'sha256Hex',{cryptoFramework:{createMd:()=>({update:({data})=>chunks.push(data.length),digest:()=>({data:[15,192]})})}})
 const bytes=new ArrayBuffer(524288)
 assert.equal(await sha256Hex(bytes,n=>reports.push(n),()=>true),'0fc0')
 assert.deepEqual(chunks,[262144,262144])
 assert.deepEqual(reports,[50,100])
 chunks.length=0
 await assert.rejects(sha256Hex(bytes,()=>{},()=>!chunks.length))
 assert.deepEqual(chunks,[262144])
})
test('30 seconds without attachment progress shows cancel guidance until progress resumes',()=>{
 const timers=new Map()
 const {UploadActivity}=build(read('core/attachments/ComposerAttachmentItems'),'UploadActivity',{setTimeout:(f,n)=>{assert.equal(n,30000);timers.set(1,f);return 1},clearTimeout:id=>timers.delete(id)})
 const states=[]
 const activity=new UploadActivity(stalled=>states.push(stalled))
 activity.progress()
 timers.get(1)()
 activity.progress()
 activity.finish()
 assert.deepEqual(states,[true,false])
 assert.equal(timers.size,0)
})
test('delivery, preview and group save keep original open and share actions',async()=>{
 const calls=[]
 const task=page('pages/TaskPage',['sharePreviewFile'],{getContext:()=>({}),saveResolvedFile:async(_,url,name)=>calls.push([url,name])})
 Object.assign(task,{absoluteRemoteFilePath:()=>'',resolveDownloadableUrl:async()=>'https://cdn/example',filePreviewDownloadRaw:'ref',filePreviewTitle:'a.pdf',isCurrentPageLifecycle:()=>true,filePreviewIsPdf:()=>true,remoteFileService:{openPdfUrl:()=>calls.push('open')}})
 await task.sharePreviewFile(true)
 await task.sharePreviewFile()
 assert.deepEqual(calls,[['https://cdn/example','a.pdf'],'open'])
 assert.match(read('components/task/DeliveredFilesCard'),/v171_saveToPhone/)
 const panel=page('components/HomeModulePanel',['preview'],{attachmentPreviewKind:()=> 'video',AppServices:{instance:{cloudChat:{api:{media:async()=>({name:'v.mp4',url:'url'})}}}}})
 Object.assign(panel,{alive:true,mediaScope:()=> 'u',openResolvedMedia:()=>calls.push('play'),exportAttachment:(url,name)=>calls.push([url,name])})
 await panel.preview('room','m',true)
 await panel.preview('room','m')
 assert.deepEqual(calls.slice(-2),[['url','v.mp4'],'play'])
})
test('delivery video thumbnails use the local computer only',()=>{
 const task=page('pages/TaskPage',['ensureDeliveredFileThumbnails'],{attachmentCategoryForName:()=> 'file',attachmentPreviewKind:()=> 'video'})
 const calls=[]
 Object.assign(task,{deliveredFileImageRef:f=>f,ensureImageSource:url=>calls.push(url)})
 task.ensureDeliveredFileThumbnails([{url:'xdt-file://open?path=a.mp4',name:'a.mp4'},{url:'xdt-file://open?path=b.mp4&remoteHostId=ssh',name:'b.mp4'}])
 assert.deepEqual(calls,['xdt-file://open?path=a.mp4'])
})

test('markdown keeps portable links and fences without quoted paths or private URLs',()=>{
 const body=['[public](https://example.org/page)','[doc](sandbox:/mnt/data/internal.txt)','[local](http://localhost:9000/desktop)',
  'https://example.org/?token=secret','`/'+'Users/dir one/quoted.txt`','\\\\server\\share\\report.pdf','```js','x()','```'].join('\n')
 const md=view.shareMarkdown([{kind:'assistant',body,names:[]}],'You','Assistant','Files')
 assert.match(md,/https:\/\/example.org\/page/)
 assert.match(md,/```js\nx\(\)\n```/)
 assert.doesNotMatch(md,/sandbox|internal.txt|localhost|token=|secret|dir one|server/)
})

test('delivered files can pause offline, cancel one waiting file and resume the others in order',async()=>{
 const card=page('components/task/DeliveredFilesCard',['share','cancelDelivery','runNext','pendingFile','detail'])
 const calls=[]
 Object.assign(card,{waiting:[],completed:[],failed:[],pending:[],offline:true,activeFile:'',shareGeneration:0,
  onShare:async rows=>calls.push(rows[0].url),onSave:async f=>{calls.push(f.url);return true}})
 const file=url=>({name:url,url})
 await card.share([file('a')])
 await card.share([file('b')],true)
 await card.share([file('c')],true)
 assert.deepEqual(calls,[])
 card.cancelDelivery('b')
 card.offline=false
 card.runNext()
 await new Promise(resolve=>setImmediate(resolve))
 assert.deepEqual(calls,['a','c'])
 assert.deepEqual(card.completed,['a','c'])
})

test('Markdown goes through the system panel as a UTF-8 file and releases it on dismissal or write failure',async()=>{
 let record,dismiss,completed=0,bytes,fail=false
 const files=new Set()
 const {ConversationShareService}=build(read('core/sharing/ShareResourceLifecycle')+'\n'+read('core/sharing/ConversationShareService'),'ConversationShareService',{
  util:{TextEncoder:class{encodeInto(s){return new TextEncoder().encode(s)}}},
  fileIo:{mkdtempSync:()=> 'cache/temp',rmdirSync(){},OpenMode:{},openSync:path=>{files.add(path);return {fd:path}},closeSync(){},unlinkSync:path=>files.delete(path),
    write:async(_,data)=>{if(fail)throw Error('full');bytes=new TextDecoder().decode(data);return data.byteLength}},
  fileUri:{getUriFromPath:path=>path},uniformTypeDescriptor:{getUniformDataTypeByFilenameExtension:ext=>ext},
  systemShare:{SharedData:class{constructor(r){record=r}},ShareController:class{on(k,f){if(k==='dismiss')dismiss=f}off(){}async show(){}},SharePreviewMode:{},SelectionMode:{}}
 })
 const svc=new ConversationShareService(), send=()=>svc.shareText({cacheDir:'cache'},'## 你\n\n文字','标题.md',()=>completed++)
 await send()
 assert.equal(record.utd,'.md');assert.match(record.uri,/标题.md$/)
 assert.ok(files.has(record.uri))
 assert.equal(bytes,'## 你\n\n文字')
 dismiss()
 assert.equal(completed,1)
 assert.equal(files.size,0)
 fail=true
 await assert.rejects(send(),/SHARE_MARKDOWN_FAILED/)
 assert.equal(files.size,0)
})
test('share removes known roots adjacent to text and preserves code, commands, public routes and punctuation',()=>{
 const code=['</div>','/* comment */','const r = /foo\\/bar/g','"/api/users"','/help /clear /api/v1/users'].join('\n')
 const body=['路径：/'+'Users/alice/My Project/b.ts','（/home/test/c.ts）','**/private/data/d.ts**','已写入/'+'Users/alice/e.ts','、~/secret/k','/work dir/a b/z.ts','C:\\Users\\alice\\Desktop\\wow.txt','\\\\server\\share\\keep.pdf','https://example.org/help，继续。','https://localhost/x。正文','```js',code,'```'].join('\n')
 const md=view.shareMarkdown([{kind:'user',body,names:[]}],'u','a','f','任务标题','/work dir')
 assert.doesNotMatch(md,/alice|Project|private|secret|work dir|Desktop|server|localhost/)
 for(const part of ['# 任务标题','b.ts','c.ts','d.ts','e.ts','k','z.ts','wow.txt','keep.pdf','https://example.org/help，继续。','。正文',code])assert.ok(md.includes(part),part)
 assert.equal(view.shareMarkdownFilename('任务标题',''),'任务标题.md')
})
test('batch delivery has a separate key and a later job keeps the failed row',async()=>{
 const card=page('components/task/DeliveredFilesCard',['share','cancelDelivery','runNext','pendingFile','detail'],{$r:x=>x})
 const a={url:'a',name:'a'},b={url:'b',name:'b'},calls=[]
 Object.assign(card,{waiting:[],completed:[],failed:[],offline:true,activeFile:'',shareGeneration:0,text:x=>x,
  onShare:async rows=>{calls.push(rows.length);if(rows.length===1)throw Error('failed')}})
 await card.share([a]);await card.share([a,b])
 assert.equal(card.waiting.length,2)
 card.offline=false;card.runNext()
 await new Promise(resolve=>setImmediate(resolve))
 assert.deepEqual(calls,[1,2])
 assert.match(card.detail(a),/failed/)
 card.cancelDelivery('a')
 assert.doesNotMatch(card.detail(a),/failed/)
})
test('stalled attachment leaves room for cancel and two lines at large type',()=>{
 const c=page('components/ConversationComposer',['attachmentTextWidth'],{getSystemFontSizeScale:()=>2,UI_TOUCH_TARGET_MIN:44,uiFontSize:x=>x*2})
 c.composerContentWidth=280
 assert.ok(c.attachmentTextWidth({stalled:true,status:'uploading'})<=170)
 assert.match(read('components/ConversationComposer'),/maxLines\(file.stalled \? 2 : 1\)/)
})
test('group image preview and all file save actions use the same download symbol',()=>{
 for(const file of ['components/HomeModulePanel','pages/TaskPage','components/chat/ChatHostAttachmentRow','components/task/DeliveredFilesCard']){
 assert.match(read(file).match(/UiIconButton\(\{[^}]*v171_saveToPhone[^}]*/)?.[0]??'',/arrow_down_to_line/)
 }
})
