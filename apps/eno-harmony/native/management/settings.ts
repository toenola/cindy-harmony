import {gcm} from '@noble/ciphers/aes'
import {parsePluginOauthPeerIdentity, parsePluginSettingsRequest, PLUGIN_OAUTH_CHANNEL} from './settingsLink'
import {authenticateMobilePluginOauth} from '../../../mobile/src/plugins/pluginOauthClient'
import {pinMobilePluginIdentity} from '../../../mobile/src/plugins/pluginOauthPins'
import {runMobilePluginAuthorization} from '../../../mobile/src/plugins/pluginAuthorizationController'
import {receivePluginOauthLoopback} from '../../../mobile/src/plugins/pluginOauthLoopback'
import {openPluginSettingsClient} from '../../../mobile/src/plugins/pluginSettingsClient'
import {readPluginSettingsAsset,pluginSettingsMediaType} from '../../../mobile/src/plugins/pluginSettingsAssets'
import {settingsBridgeAsset, prepareSettingsHtml, settingsInjection, PLUGIN_SETTINGS_CSP} from '../../../mobile/src/plugins/pluginSettingsHtml'
import {invokePlugin} from '../../../mobile/src/plugins/pluginClient'

export class LocalAbortController {
  private listeners=new Set<()=>void>()
  signal={aborted:false,addEventListener:(_:string,f:()=>void)=>this.listeners.add(f),removeEventListener:(_:string,f:()=>void)=>this.listeners.delete(f)}
  abort(){this.signal.aborted=true;for(const fn of this.listeners)fn();this.listeners.clear()}
}
export async function preferences(invoke:any,device:string,id:string,patch?:object){
  const value:any=await invokePlugin((_,ch,args)=>invoke(ch,args),device,id,patch?'task-settings:set':'task-settings:get',patch)
  if(!value?.config||typeof value.revision!=='string'||!Array.isArray(value.permissionModes))throw Error('PLUGIN_SETTINGS_INVALID')
  return value
}
export async function pluginCapabilities(invoke:any,id:string){
  const value=await invoke('maker:remote-resources:get',[{client:{protocolVersion:1,primitives:['status','markdown','action','form','list','plugin-capabilities']},ref:{collectionId:'plugins',kind:'plugin',id}}])
  const data=value?.blocks?.find((b:any)=>b.id==='capabilities')?.data
  const usage=data?.usage
  const accountReconnect=!usage?.retired&&!usage?.approvalRequired&&['here','source'].includes(usage?.accountReconnect)?usage.accountReconnect:undefined
  return {accountReconnect,tasks:data?.tasks===true,settings:!!(data?.usage?.hasSettings||data?.tasks||data?.usage?.configuration?.items?.length||data?.usage?.setup?.missing?.length||value?.actions?.some((a:any)=>a.id==='open:settings'))}
}
export class SettingsHost {
  private client:any
  private closed=false
  private files=new Map<string,any>()
  private timer:any
  private polling=false
  private after=0
  private authorizing=false
  constructor(private p:any){}
  private check=()=>{if(this.closed||!this.p.current())throw Error('PLUGIN_SETTINGS_CLOSED')}
  async open(){
    const p=this.p
    const crypto={random:p.random,encrypt:async(key:any,iv:any,body:any,aad:any)=>{
      const sealed=gcm(key,iv,aad).encrypt(body)
      const result=new Uint8Array(iv.length+sealed.length)
      result.set(iv);result.set(sealed,iv.length);return result
    },decrypt:async(key:any,combined:any,aad:any)=>gcm(key,combined.subarray(0,12),aad).decrypt(combined.subarray(12))}
    const openSession=async(action:any)=>{
      this.check()
      const invoke=(req:any)=>p.invoke(PLUGIN_OAUTH_CHANNEL,[req])
      const target=parsePluginOauthPeerIdentity(await invoke({op:'identity',version:3}))
      this.check()
      if(!target||target.deviceId!==p.device||target.realm!==p.realm||target.membershipId!==p.account||!p.peer)throw Error('OAUTH_BRIDGE_UNAVAILABLE')
      return authenticateMobilePluginOauth({target,crypto,peer:p.peer,ghostId:p.id,action,invoke,assertCurrent:this.check,
        trustIdentity:(identity,check)=>pinMobilePluginIdentity({get:async key=>await p.read(key)||null,set:p.write},identity,p.peer,check)})
    }
    const onAuthorize=async(action:any)=>{
      if(this.authorizing)throw Error('PLUGIN_SETTINGS_COVERED')
      this.authorizing=true
      try {
        const session=await openSession(action)
        try {
          await runMobilePluginAuthorization({crypto,action,kind:'oauth',invoke:session.request,clearInput:()=>{},assertCurrent:this.check,
            isForeground:p.foreground,pause:async()=>{do{await new Promise(r=>setTimeout(r,600));this.check()}while(!p.foreground())},
            showAuthorization:async(url,code,expires)=>p.browser(url,new URL(url).hostname,code||'',expires),
            receiveLoopback:async(request,expiresAt,signal)=>receivePluginOauthLoopback({request,expiresAt,signal,platform:'harmony',id:p.uuid(),
              native:p.listener,assertCurrent:this.check,openBrowser:async url=>{await p.browser(url,new URL(url).hostname,'',expiresAt);return {type:'opened'}},
              dismissBrowser:async()=>{},onAppState:()=>()=>{}})})
        }finally{session.dispose()}
      }finally{this.authorizing=false;p.releaseAuthorization()}
    }
    const client=await openPluginSettingsClient({identity:{deviceId:p.device,instanceId:p.id,expectedInstalledApproval:p.approval},
      invokeTarget:p.invoke,openSession,assertCurrent:this.check,onAuthorize})
    this.client=client
    this.check()
    const doc=client.document
    const bridge=settingsBridgeAsset(doc,{dark:p.dark,colors:{}})
    for(const file of doc.files){
      const bytes=await readPluginSettingsAsset(file,(path,offset)=>client.send({kind:'asset',path,offset}),this.check)
      const mime=pluginSettingsMediaType(file.mime)!
      const asset:any={mime,policy:PLUGIN_SETTINGS_CSP}
      if(/^(text\/|application\/(javascript|json))/.test(mime)){
        const text=p.decode(bytes).split('cindy-ghost://'+doc.manifestId+'/').join('/')
        asset.body=mime==='text/html'?prepareSettingsHtml(text,bridge.path):text
      }else asset.bytes=bytes.buffer
      this.files.set(file.path,asset)
    }
    this.files.set(bridge.path,{mime:'application/javascript',body:bridge.text,policy:PLUGIN_SETTINGS_CSP})
    this.check()
    return doc.entry
  }
  file(path:string){return !this.closed&&this.p.current()?this.files.get(path):undefined}
  async receive(raw:string){
    const c=this.client
    if(!c||!this.p.foreground()||this.authorizing||this.closed)return
    let msg:any
    try{msg=JSON.parse(raw)}catch{return}
    if(msg?.settings!==c.document.pageId||!Number.isSafeInteger(msg.id)||msg.id<1||!parsePluginSettingsRequest({op:'settings',id:msg.settings,command:msg.command}))return
    const cmd=msg.command
    if(!['fetch','subscribe','unsubscribe','post'].includes(cmd.kind))return
    const result:any={kind:'reply',id:msg.id,ok:false}
    try{
      this.check()
      result.value=await(cmd.kind==='fetch'?c.fetch(cmd.path,cmd.method,cmd.body):c.send(cmd))
      result.ok=true
    }catch(e){result.error=String((e as Error).message);this.p.failure(result.error)}
    if(!this.closed&&this.p.current())this.p.inject(settingsInjection('__cindySettingsReceive',result))
  }
  async start(){
    if(this.closed||this.polling)return
    this.polling=true
    await this.poll()
  }
  private async poll(){
    try{
      this.check()
      if(!this.authorizing&&this.p.foreground()){
        const value=await this.client.send({kind:'poll',after:this.after})
        this.check()
        if(!this.authorizing&&this.p.foreground()){
          this.p.inject(settingsInjection('__cindySettingsReceive',{kind:'events',events:value.events}))
          for(const e of value.events)this.after=Math.max(this.after,e.sequence)
          for(const n of value.notifications)this.p.notice(n.text)
          for(const c of value.confirms){
            const accepted=await this.p.confirm(c)
            this.check()
            if(Date.now()<c.expiresAt)await this.client.send({kind:'confirm',requestId:c.id,accepted})
          }
          for(const d of value.directories??[]){
            const path=await this.p.directory(d)
            this.check()
            if(Date.now()<d.expiresAt)await this.client.send({kind:'answer-directory',requestId:d.id,path:path||null})
          }
        }
      }
      if(!this.closed)this.timer=setTimeout(()=>this.poll(),800)
    }catch(e){if(!this.closed)this.p.failure(String((e as Error).message))}
  }
  async close(){this.closed=true;clearTimeout(this.timer);this.files.clear();await this.client?.close()}
}
