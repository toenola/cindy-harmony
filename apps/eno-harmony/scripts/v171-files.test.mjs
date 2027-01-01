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
 Object.assign(card,{waiting:[],completed:[],failed:new Map(),pending:[],offline:true,activeFile:'',shareGeneration:0,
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
 const body=['路径：\x60/'+'Users/alice/My Project/b.ts\x60','（/home/test/c.ts）','**/private/data/d.ts**','已写入/'+'Users/alice/e.ts','、~/secret/k','\x60/work dir/a b/z.ts\x60','C:\\Users\\alice\\Desktop\\wow.txt','\\\\server\\share\\keep.pdf','https://example.org/help，继续。','https://localhost/x。正文','```js',code,'```'].join('\n')
 const md=view.shareMarkdown([{kind:'user',body,names:[]}],'u','a','f','任务标题','/work dir')
 assert.doesNotMatch(md,/alice|Project|private|secret|work dir|Desktop|server|localhost/)
 for(const part of ['# 任务标题','b.ts','c.ts','d.ts','e.ts','k','z.ts','wow.txt','keep.pdf','https://example.org/help，继续。','。正文',code])assert.ok(md.includes(part),part)
 assert.equal(view.shareMarkdownFilename('任务标题',''),'任务标题.md')
})
test('batch delivery has a separate key and a later job keeps the failed row',async()=>{
 const card=page('components/task/DeliveredFilesCard',['share','cancelDelivery','runNext','pendingFile','detail'],{$r:x=>x})
 const a={url:'a',name:'a'},b={url:'b',name:'b'},calls=[]
 Object.assign(card,{waiting:[],completed:[],failed:new Map(),offline:true,activeFile:'',shareGeneration:0,text:x=>x,
  onShare:async rows=>{calls.push(rows.length);if(rows.length===1)throw Error('failed')}})
 await card.share([a]);await card.share([a,b])
 assert.equal(card.waiting.length,2)
 card.offline=false;card.runNext()
 await new Promise(resolve=>setImmediate(resolve))
 assert.deepEqual(calls,[1,2])
 assert.doesNotMatch(card.detail(a),/failed/)
 card.onSave=async()=>{throw Error('save')}
 await card.share([a],true)
 assert.equal(card.detail(a),'app.string.vh_failed')
 card.offline=true
 await card.share([a,b])
 assert.doesNotMatch(card.detail(a),/failed/)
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
test('share preserves prose, table, code, formulas and URLs around distinct local paths',()=>{
 const root='/'+'Users/person/w'
 const body=[
 '改了 '+root+'/a.ts and then see src/b.ts for details',
 'cp '+root+'/a.ts /tmp/x/b.ts',
 'ws://host/home/index ssh://host/private/data ftp://host/tmp/a',
 '| A | B |','|---|---|','| ./src/private/foo | src/home/index |',
 '\x60\x60\x60js','printf("value:\\n")','"\\\\d+/\\\\w+"','\x60\x60\x60',
 '$$a \\\\ b + c \\\\ d$$','/HOME/user/file /Private/a /users/a/f',
 '根：/work dir 文字，/work dir/file.ts C:\\dir\\path.txt',
 '“位置” \x60/home/my name/a file.ts\x60'
 ].join('\n')
 const expected=body.replaceAll(root+'/','').replace('/tmp/x/','').replace('/work dir ','… ').replace('/work dir/','').replace('C:\\dir\\','').replace('/home/my name/','')
 const md=s=>view.shareMarkdown([{kind:'user',body:s,names:[]}],'u','a','f','','/work dir')
 assert.equal(md(body),'## u\n\n'+expected+'\n')
})
test('workdir with spaces is hidden as a whole, unknown unquoted paths end at spaces',()=>{
 const base='/'+'Users/alice/My Project'
 const md=(body,dir)=>view.shareMarkdown([{kind:'user',body,names:[]}],'u','a','f','',dir)
 assert.equal(md(base+' '+base+'/b.ts and '+base+'/e.ts',base),'## u\n\n… b.ts and e.ts\n')
 assert.equal(md(base+'/b.ts and /work dir/a b/z.ts','/work dir'),'## u\n\nMy Project/b.ts and a b/z.ts\n')
 assert.equal(md('"'+base+'/b.ts" \'/work dir/a b/z.ts\'','/work dir'),'## u\n\n"b.ts" \'z.ts\'\n')
})
test('batch retry clears just the affected rows and unrelated jobs leave the error visible',async()=>{
 const card=page('components/task/DeliveredFilesCard',['share','cancelDelivery','runNext','pendingFile','detail'],{$r:x=>x})
 const a={url:'a',name:'a'},b={url:'b',name:'b'},c={url:'c',name:'c'}
 Object.assign(card,{waiting:[],completed:[],failed:new Map(),activeFile:'',shareGeneration:0,text:x=>x,
  onShare:async(rows,current,progress)=>{progress(1);throw Error('failed')}})
 await card.share([a,b])
 assert.match(card.detail(b),/share_failed/)
 card.onShare=async()=>{}
 await card.share([c])
 assert.match(card.detail(b),/share_failed/)
 await card.share([a,b])
 assert.equal(card.detail(b),'app.string.v171_downloadReady')
 assert.match(read('components/task/DeliveredFilesCard'),/detailError: this.failed.has\(file.url\)/)
})
for(const [body,expected,dir=''] of [
 ['C:\\Users\\bob and then see src/b.ts','… and then see src/b.ts'],
 ['C:\\Users\\bob','…'],['C:/Users/bob','…'],['C:\\Users\\bob and more','… and more'],
 [JSON.stringify({p:'C:\\Users\\bob\\x.txt'}),'{"p":"x.txt"}'],
 ['C:\\Users\\John Smith\\a.txt after','a.txt after'],
 ['/'+'Users/John Smith/docs/a.ts','a.ts','/'+'Users/John Smith/work'],
 ['/home/John Smith/docs/b.ts','b.ts','/home/John Smith/work'],
 ['D:\\Users\\John Smith and more','… and more','D:\\Users\\John Smith\\work'],
 ['cc -I/home/bob/inc -L/'+'Users/bob/lib','cc -Iinc -Llib'],
 ['/mnt/c/Users/bob/w/x.txt','x.txt'],['/mnt/d/Users/bob','…']
])test('share removes local user directory from '+body,()=>{
 assert.equal(view.shareMarkdown([{kind:'user',body,names:[]}],'u','a','f','',dir),'## u\n\n'+expected+'\n')
})

test('save from attachment preview uses original names before staged paths and preserves delivery filenames',async()=>{
 const calls=[]
 const task=page('pages/TaskPage',['attachmentTitle','openMessageFile','beginFilePreview','openGeneratedFile','sharePreviewFile','openDeliveredFile'],{
   getContext:()=>({}),saveResolvedFile:async(_,url,name)=>calls.push(name),fileTitleOf:path=>path.split('/').pop(),
   generatedFileTarget:value=>value,attachmentPreviewKind:()=> 'file',isTextFileReference:()=>false,
   composerFileMimeType:()=>'',isImageMimeType:()=>false})
 Object.assign(task,{filePreviewGeneration:0,releaseFilePreviewPages(){},absoluteRemoteFilePath:v=>v,
   normalizeMarkdownImageUrl:v=>v,resolveDownloadableUrl:async()=>'file://cache',isCurrentPageLifecycle:()=>true})
 for(const originalName of ['我的 原件.docx','']){
   await task.openMessageFile({name:'文档.docx',originalName,path:'/staged/id.bin',url:'',mimeType:''})
   await task.sharePreviewFile(true)
 }
 task.openDeliveredFile({title:'交付说明',name:'report.pdf',path:'/project/report.pdf',url:'file'})
 await task.sharePreviewFile(true)
 await task.openGeneratedFile('/project/other.bin','链接')
 await task.sharePreviewFile(true)
 assert.deepEqual(calls,['我的 原件.docx','文档.docx','report.pdf','other.bin'])
})

test('gallery header saves the visible group image through the existing cloud and host attachment actions',()=>{
 const calls=[]
 const cloud=page('pages/chat/ChatWorkspace',['saveGalleryImage'])
 Object.assign(cloud,{alive:true,foreground:true,store:{page:{snapshot:{room:{id:'room'}}}},gallery:['a','b'],onMedia:(...args)=>calls.push(args)})
 cloud.saveGalleryImage(1)
 cloud.foreground=false
 cloud.saveGalleryImage(0)
 const host=page('pages/chat/ChatResourceWorkspace',['openGallery','saveGalleryImage'])
 const images=['a','b'].map(id=>({reference:id,name:id+'.png',mimeType:'image/png',id}))
 Object.assign(host,{alive:true,foreground:true,store:{isActive:()=>true,adapter:{deviceId:'pc'}},imagesFor:()=>images,onHostMedia:(...args)=>calls.push(args)})
 host.openGallery({},'a')
 host.saveGalleryImage(1)
 host.store.isActive=()=>false
 host.saveGalleryImage(0)
 assert.deepEqual(calls,[['room','b',true],['pc','b','b.png','image/png',true]])
 assert.match(read('components/ImageViewer'),/this\.onSave\?\.\(this\.imageIndex\)/)
 assert.match(read('components/chat/ChatImageGallery'),/onSave: this\.onSave/)
})

test('empty folder hint appears only after a successful unfiltered read',()=>{
 const folder=page('pages/files/WorkdirBrowser',['showFolderEmpty'])
 Object.assign(folder,{entries:[],loading:false,searching:false,error:'',ignoredReady:false,path:'a',cache:new Map([['b',[]]])})
 assert.equal(folder.showFolderEmpty(),false)
 folder.ignoredReady=true
 assert.equal(folder.showFolderEmpty(),false)
 folder.cache.set('a',[])
 assert.equal(folder.showFolderEmpty(),true)
 for(const x of [{loading:true},{searching:true},{entries:[{}]},{error:'offline'}])assert.equal(folder.showFolderEmpty.call({...folder,...x}),false)
})

test('group saves report unavailable images, failed saves and size limits but not picker cancellation',async()=>{
 const notices=[]
 let media
 const panel=page('components/HomeModulePanel',['preview','previewHost','saveFailure'],{
  AppServices:{instance:{cloudChat:{api:{media:async()=>media}}}},attachmentPreviewKind:()=> 'image',
  uiToast:(_,text)=>notices.push(text),$r:key=>key,harmonyV12String:(_,key)=>key,exceedsAgentNetFileLimit:text=>text==='large'
 })
 Object.assign(panel,{alive:true,mediaScope:()=> 'u',copy:key=>key,getUIContext:()=>({getHostContext:()=>({})}),
  hostMedia:{resolve:async()=>{throw Error('large')}},exportAttachment:async()=>false})
 await panel.preview('room','image',true)
 media={url:'url',name:'a.png'}
 await panel.preview('room','image',true)
 await panel.previewHost('pc','image','a.png','image/png',true)
 panel.exportAttachment=async()=>{throw Error('io')}
 await panel.preview('room','file',true)
 assert.deepEqual(notices,['app.string.vh_failed','v170_agent_net_file_limit','app.string.vh_failed'])
})

test('subagent prose keeps diagrams inactive until the run finishes',()=>{
 const panel=read('components/SubagentConversationPanel'),task=read('pages/TaskPage')
 const call=(source,pattern)=>Function('text','key','streaming','fromParent',source.match(pattern)[0].trim())
 const values=[]
 const renderer={alias:'child',state:{running:true},renderMessage:call(task,/^ +this\.richAnswerMarkdown\(text, key.*$/m),
  richAnswerMarkdown:call(task,/^ +this\.mdBlocks\(this\.richAnswerMarkdownBlocks.*$/m),richAnswerMarkdownBlocks:()=>[],
  mdBlocks:(_a,_b,_c,streaming)=>values.push(streaming)}
 const prose=call(panel,/^ +this\.renderMessage\(text,.*$/m)
 prose.call(renderer,'diagram')
 renderer.state.running=false
 prose.call(renderer,'diagram')
 assert.deepEqual(values,[true,false])
})
test('shared names strip direction overrides and keep complete UTF8 characters and extensions within 255 bytes',()=>{
 const {safeShareName,distinctShareNames}=build(read('core/messages/DeliveredFiles'),'safeShareName,distinctShareNames')
 assert.equal(safeShareName('a\u202eb\u202c\u2066.png\u2069'),'ab.png')
 const name='图😀'.repeat(80)+'.pdf'
 const names=distinctShareNames([{name},{name}])
 assert.equal(names[0],'图😀'.repeat(35)+'图.pdf')
 assert.ok(names[1].endsWith(' (2).pdf'))
 for(const value of names)assert.ok(Buffer.byteLength(value)<=255&&!value.includes('�')&&value.isWellFormed())
})

test('unchanged subagent output gets a new render key once when running ends',()=>{
 const lines=read('components/SubagentConversationPanel').split('\n')
 const row={id:'1',content:'diagram'}
 for(const [marker,arg] of [['}, (row: SubagentConversationRow)',row],['ForEach(!this.child && this.state.result',row.content],['ForEach(this.state.system',row],['ForEach(this.chosen()?.output',row.content]]){
  const line=lines.find(line=>line.includes(marker))
  assert.ok(line,marker)
  const key=Function('row','entry','text','return '+line.slice(line.lastIndexOf('=> ')+3,-1))
  const state={running:true}
  const render=()=>key.call({state},arg,arg,arg)
  const first=render()
  assert.equal(render(),first)
  state.running=false
  const last=render()
  assert.notEqual(last,first,marker)
  assert.equal(render(),last)
 }
})

test('directory change during an interrupted read lists the new path when the old read settles',async()=>{
 const calls=[]
 let release
 const browser=page('pages/files/WorkdirBrowser',['go','reload'],{AppServices:{instance:{}},workdirListRequest:(_,path)=>({path}),workdirEntries:()=>[]})
 Object.assign(browser,{path:'a',current:()=>true,foreground:true,ignoredReady:true,cache:new Map(),thumbVisible:new Set(),
  readFence:{capture:(path,get)=>()=>path===get()},call:({path})=>{
   calls.push(path)
   return path==='a'?new Promise(resolve=>release=resolve):Promise.resolve([])
  }})
 const pending=browser.reload()
 browser.current=()=>browser.path==='a'
 browser.go('b')
 browser.current=()=>true
 release([])
 await pending
 assert.deepEqual(calls,['a','b'])
})

test('ignored preference completion while access is unavailable does not block a later reload',async()=>{
 const browser=page('pages/files/WorkdirBrowser',['restoreIgnoredPreference','reload'],{getContext:()=>({}),workdirPreferences:{restoreShowIgnored:async()=>false}})
 Object.assign(browser,{active:true,current:()=>false,ignoredReady:false})
 await browser.restoreIgnoredPreference()
 assert.equal(browser.ignoredReady,true)
})

test('long dotted titles without an extension leave space for duplicate numbering',()=>{
 const {distinctShareNames}=build(read('core/messages/DeliveredFiles'),'distinctShareNames')
 const name='1. '+'文'.repeat(120)
 assert.deepEqual(distinctShareNames([{name},{name}]),['1. '+'文'.repeat(84),'1. '+'文'.repeat(82)+' (2)'])
})

test('opening ordinary cloud and hosted group files reports failed saves without a separate save action',async()=>{
 const notices=[]
 const panel=page('components/HomeModulePanel',['preview','previewHost','saveFailure'],{
  AppServices:{instance:{cloudChat:{api:{media:async()=>({url:'url',name:'a.zip'})}}}},attachmentPreviewKind:()=> 'file',
  uiToast:(_,text)=>notices.push(text),$r:key=>key,exceedsAgentNetFileLimit:()=>false
 })
 Object.assign(panel,{alive:true,mediaScope:()=> 'u',copy:key=>key,getUIContext:()=>({}),
  hostMedia:{resolve:async()=> 'url'},exportAttachment:async()=>{throw Error('io')}})
 await panel.preview('room','file')
 await panel.previewHost('pc','file','a.zip','')
 assert.deepEqual(notices,['app.string.vh_failed','app.string.vh_failed'])
})
