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
const worker='components/task/WorkerCreateSheet'
test('a remembered worker speed follows the loaded plugin model, including removal of all tiers',()=>{
 const choice={agent:'acp',fast:'ultrafast',model:'m'}
 const option={pluginSpeeds:['standard','fast']}
 const p=page(worker,['resolveModel'],{orcaWorkerOptionForChoice:()=>option,orcaWorkerOptionAvailable:()=>true,orcaWorkerCatalogDefault:()=>null,
  resolveOrcaWorkerFormModel:()=>({state:'ready',choice}),orcaWorkerOptionKey:()=>'',orcaWorkerWithEffort:(c,e)=>({...c,effort:e}),...view})
 p.workerOptions=()=>[option]
 p.resolveModel()
 assert.equal(p.choice.fast,false)
 choice.fast=true
 option.pluginSpeeds=[]
 p.resolveModel()
 assert.equal(p.choice.fast,false)
})
test('built in worker defaults appear while plugin directory is pending',async()=>{
 let finish
 const pending=new Promise(resolve=>finish=resolve)
 const p=page(worker,['loadDefaults','catalogChanged'],{parseOrcaWorkerPermissionDefault:()=>({})})
 let ready=0
 Object.assign(p,{alive:true,loadRemembered:async()=>({agent:'codex'}),loadPermission:async()=>null,pluginOptions:()=>pending,resolveModel:()=>ready++})
 p.execution='pc'
 const loading=p.loadDefaults()
 await new Promise(resolve=>setImmediate(resolve))
 assert.equal(ready,1)
 finish([{id:'m'}])
 await loading
 assert.equal(p.localPlugins[0].id,'m')
})
test('automation submission preserves unresolved speed then converges using loaded model',async()=>{
 const seen=[]
 const p=page('components/AutomationFormPanel',['pluginSpeeds','pluginModel','syncSpeed','save'],{...view,readStr:(r,k)=>r[k]??'',buildValidatedAutomationWriteInput:({draft})=>{seen.push(draft.fastMode);return {ok:false}}})
 const draft={agentKind:'acp',providerId:'p',model:'m',fastMode:'ultrafast'}
 Object.assign(p,{form:{draft},speed:'ultrafast',models:[],copy:()=>''})
 await p.save()
 p.models=[{id:'m',pickerHarness:'acp',providerId:'p',agentDeviceId:'',pluginSpeeds:['standard','fast']}]
 await p.save()
 draft.fastMode=true
 p.speed=true
 p.models[0].pluginSpeeds=[]
 await p.save()
 assert.deepEqual(seen,['ultrafast',false,false])
})
const images=['xdt-image://a','xdt-image://b']
test('image extraction preserves the anchor on both media paths',()=>{
 const input=JSON.stringify({xdt_images_in_card:true,xdt_anchor_card_id:'card',xdt_image_urls:images})
 const payload=build(read('core/messages/MessagePayload'),'extractToolResultMedia')
 const render=build(read('core/messages/MessageRender'),'extractToolResultImages',{RemoteImageRef:class {},readStr:(v,k)=>v[k]})
 for(const result of [payload.extractToolResultMedia(input),render.extractToolResultImages(input)]){
  assert.deepEqual(result.map(v=>v.cardId),['card','card'])
 }
})
for(const mode of ['offline','failure','hidden','partial','full'])test('plugin gallery '+mode+' keeps each image once during reload',async()=>{
 const ref={collectionId:'plugin-results',kind:'card',id:JSON.stringify(['s','card'])}
 const blocks=images.slice(0,mode==='partial'?1:2).map(url=>({data:{url}}))
 if(mode==='hidden')blocks.push({data:{url:'xdt-image://hidden'}})
 const link={start:async()=>{if(mode==='offline')throw Error()},current:()=>true,invoke:async()=>{if(mode==='failure')throw Error();return {ref,blocks}},close(){}}
 const p=page('components/PluginResultCard',['observeCard','load','stop','showImages','missingImages','lost'],{...view,recordOrEmpty:v=>v??{},readObj:(v,k)=>v[k]??{},AppServices:{instance:{appInForeground:true,catalogOwnerScope:'account'}},PluginActions:class {
  constructor(s,c,invoke){this.invoke=invoke}
  async load(){await this.invoke('maker:remote-resources:get',{});return mode==='hidden'?undefined:{items:[],text:''}}
  close(){}
 }})
 Object.assign(p,{link,session:'s',callId:'card',excluded:[],anchored:images,cardImages:[],galleries:[],device:'d',galleryOwner:'account'})
 await p.load(link)
 const visible=()=>p.galleries.flatMap(x=>x.urls)
 assert.deepEqual(visible(),images)
 assert.equal(p.galleries.length,mode==='partial'?2:1)
 p.stop()
 assert.deepEqual(visible(),images)
 p.galleryOwner='previous'
 p.stop()
 assert.deepEqual(visible(),[])
})
test('narrow leading actions share the header gap',()=>{
 const source=read('pages/TaskCenteredHeader')
 const row=source.match(/(Row\([^\n]+?\)) \{ this.leading\(\) }/)[1]
 const layout=Function('Row',row)
 let spacing
 layout.call({gap:8},props=>spacing=props?.space)
 assert.equal(spacing,8)
})
function appendMedia(){
 const src=read('core/messages/MessageRender')
 const body=src.slice(src.indexOf('  const flushTools = (): void => {',src.indexOf('const turnCards =')),src.indexOf('\n  };',src.indexOf('  const flushTools = (): void => {',src.indexOf('const turnCards =')))+5)
 const {run}=build('function run(turnCards,items,pendingTools){let pendingFirstKey="",pendingToolEndAt="";const inlineMediaByTool=new Map();'+body+';flushTools()}','run',{
  RenderToolGroupItem:class {},RenderToolMediaItem:class {cardIds=[];cardImages=new Map();images=[];media=[]},extractPayloadToolCardIds:()=>['c']
 })
 const items=[],cards=new Map()
 const send=url=>run(cards,items,[{toolUseId:url,media:[{url,cardId:'c'}],richMedia:[{url,cardId:'c'}]}])
 send(images[0])
 return {send,items,first:items[1]}
}
test('later tool images update the card node identity',()=>{
 const {send,first}=appendMedia()
 const {messageListItemPresentationState:key}=build(read('pages/TaskScrollState'),'messageListItemPresentationState')
 const before=key(first)
 send(images[1])
 assert.deepEqual(first.cardImages.get('c'),images)
 assert.notEqual(key(first),before)
})
test('a later tool attached to the previous card leaves no blank item',()=>{
 const {send,items}=appendMedia()
 send(images[1])
 assert.equal(items.filter(i=>i.type==='tool_media').length,1)
})
test('a plugin lead with no saved worker waits for its model',async()=>{
 let finish
 const pending=new Promise(resolve=>finish=resolve)
 const p=page(worker,['loadDefaults','catalogChanged'],{parseOrcaWorkerPermissionDefault:()=>({})})
 const results=[]
 Object.assign(p,{alive:true,execution:'',leadChoice:{agent:'acp'},loadRemembered:async()=>null,loadPermission:async()=>null,pluginOptions:()=>pending,localPlugins:[],resolveModel:()=>results.push(p.localPlugins.length)})
 const loading=p.loadDefaults()
 await new Promise(resolve=>setImmediate(resolve))
 finish([{id:'plugin'}])
 await loading
 assert.deepEqual(results,[1])
})
for(const mode of ['offline','failure'])test('already displayed plugin images survive '+mode,async()=>{
 const p=page('components/PluginResultCard',['load','stop','showImages','lost'],{AppServices:{instance:{appInForeground:true,catalogOwnerScope:'account'}}})
 const link={start:async()=>{throw Error()},close(){}}
 Object.assign(p,{link,excluded:[],anchored:[images[1]],galleryOwner:'account',cardImages:[{urls:[images[0]],columns:1}]})
 p.showImages()
 if(mode==='offline')p.lost()
 else await p.load(link)
 assert.deepEqual(p.galleries.flatMap(g=>g.urls),images)
})
test('single card image reserves the same 220 by 165 box while loading, failed or ready',()=>{
 const layout=read('pages/TaskPage').split('  mediaGallery(urls:')[1].split('.onVisibleAreaChange')[0].split('        }.')[1]
 const sizes=[]
 const box={width(v){this.w=v;return this},height(v){this.h=v;return this},aspectRatio(){return this},constraintSize(){return this},padding(){return this}}
 for(const state of ['loading','error','ready']){
  Function('box','columns','state','box.'+layout)(box,1,state)
  sizes.push([box.w,box.h])
 }
 assert.deepEqual(sizes,Array(3).fill([220,165]))
})
