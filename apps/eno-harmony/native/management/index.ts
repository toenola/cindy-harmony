import { setMobileAuthOwner } from '@/auth/authOwnerGeneration';
import { probeMachineStatus } from '../../../mobile/src/device-link/machineStatusStore';
export { suspendMobilePeerUpdateVerification, saveMobilePeerUpdatePolicy } from '../../../mobile/src/device-link/peerAppUpdateStore';
import { canProbeMobilePeerUpdate, probeMobilePeerUpdate, probeMobilePeerUpdates, startMobilePeerUpdate, peerAppUpdateStore } from '../../../mobile/src/device-link/peerAppUpdateStore';
import { createPluginManagementClient } from '../../../mobile/src/plugins/pluginManagementClient';
import { pluginMarketRequest, pluginMarketMatchesFilter, pluginMarketSourceUnverified, pluginMarketTools } from '../../../mobile/src/plugins/pluginMarketCatalog';
export { pluginMarketFilterCount, pluginMarketOrigin, pluginMarketPublisher, pluginMarketAuthor, pluginMarketIconUri } from '../../../mobile/src/plugins/pluginMarketCatalog';
import { pluginMarketCategory } from '../../../../packages/maker-shared/src/pluginMarketCategories';
export { pluginMarketCategories } from '../../../../packages/maker-shared/src/pluginMarketCategories';
export { devicePlatform, signalBars } from '../../../mobile/src/device-link/deviceManagementConnection';
import { pluginApprovalToken, pluginNeedsUiApproval, marketItemMatchesPlugin, samePluginMarketSourceIdentity } from '../../../mobile/src/plugins/pluginManagementTypes';
import { isSharedTaskPeer, isProviderSharePeer } from './link';
import { isCindyApp, isMobilePlatform } from '../../../../packages/maker-shared/src/deviceList';
import { isCloudDeviceId } from '../../../../packages/device-link/src/cloudDeviceId';
import { isDevicePresetIcon, resolveAutoDevicePreset } from '../../../../packages/maker-shared/src/deviceIcons';
export { DEVICE_PRESET_ICON_IDS } from '../../../../packages/maker-shared/src/deviceIcons';
import { giftCardAmountArtForLayout, type GiftCardAmountLayout } from '../../../../packages/maker-shared/src/giftCardAmount';
export { bundledGiftCardAmountLayout, giftCardAmountLabel } from '../../../../packages/maker-shared/src/giftCardAmount';
export { giftCardCodeFromInput, projectGiftCardPreview, projectGiftCardRedemption, giftCardFailureForError } from '../../../../packages/maker-shared/src/giftCard';
export function giftCardAmountPath(layout:GiftCardAmountLayout|null,label:string) {
  const art=layout&&giftCardAmountArtForLayout(layout,label);
  if(!art)return null;
  const [left,baseline,scale]=art.transform.match(/-?\d+(?:\.\d+)?/g)!.map(Number);
  const commands=art.glyphs.map(({d,x})=>d.replace(/([MLHVQZ])([^MLHVQZ]*)/g,(_,name:string,body:string)=>
    name+(body.match(/-?\d+(?:\.\d+)?/g)??[]).map((raw,index)=>{
      const vertical=name==='V'||(name!=='H'&&index%2===1);
      return (vertical?baseline+Number(raw)*scale:left+(Number(raw)+x)*scale).toFixed(2);
    }).join(' '))).join(' ');
  return {fill:art.fill,commands};
}
let scope='';
const pending = new Map<string, ReturnType<typeof createSession>>();
export function owner(id:string) {
  if (scope === id) return;
  scope=id;
  for(const s of pending.values())s.dispose();
  pending.clear();
  setMobileAuthOwner(id);
}
export function pluginBusy(device:string){return pending.get(device)?.state().open??false}
type Localize = (key:string, count?:string)=>string;
export function pluginSession(id:string,invoke:any,current:()=>boolean,uuid:()=>string,changed:()=>void,t:Localize) {
  const previous=pending.get(id);
  if(previous?.state().open){previous.attach(invoke,current,changed,t);return previous}
  previous?.dispose();
  const session=createSession(id,invoke,current,uuid,changed,t);
  pending.set(id,session);
  return session;
}
function consentText(c:any,t:Localize){
  if(!c)return '';
  const f=c.facts;
  const lines=[f.name+' · '+f.version,t('source')+'  '+(c.originLabel||c.origin), t('trust')+'  '+(c.trust||t('unverified_label'))];
  if(c.runningEngineTurnCount!==undefined)lines.push(t('interrupt_count',String(c.runningEngineTurnCount)));
  if(c.purpose==='ui-capability')lines.push(t('interactive'));
  if(f.builtinOauthClientChanged)lines.push(t('oauth_change'));
  for(const [label,list] of [[t('requested'),f.permissions],[t('added_label'),f.added],[t('removed_label'),f.removed]] as const){
    for(const p of list??[])lines.push(label+'  '+[p.kind,p.detail||p.key,...Object.values(p.labelArgs??{}),
      ...Object.values(p.detailArgs??{}),...(p.pageBrowserFeatures??[]).map((b:any)=>b.uri+' '+b.features.join('、'))].join(' · '));
  }
  return lines.join('\n');
}
export function computer(row:any) {
  return !row.isSelf && !isSharedTaskPeer(row.deviceId) && !isProviderSharePeer(row.deviceId)
    && isCindyApp(row.app) && !isMobilePlatform(row.platform)
    && row.platform !== 'harmonyos' && row.platform !== 'harmony';
}
const PLATFORM_ICONS:Record<string,string>={darwin:'apple',ios:'apple',win32:'windows',linux:'linux',android:'android',harmonyos:'smartphone',harmony:'smartphone'};
export function deviceIconId(row:any,custom:string) {
  if(isDevicePresetIcon(custom))return custom;
  const platform=(row.platform??'').toLowerCase();
  return resolveAutoDevicePreset({platform,isMobile:isMobilePlatform(platform)||platform==='harmony',
    isCloudHost:isCloudDeviceId(row.deviceId),modelLabel:row.modelLabel,osVersion:row.osVersion,cpuLabel:row.cpuLabel,
    name:row.name,app:row.app})??PLATFORM_ICONS[platform]??'desktop';
}
export function updatable(row:any) { return canProbeMobilePeerUpdate(row,computer(row)); }
export function watchUpdates(cb:()=>void) { return peerAppUpdateStore.subscribe(cb); }
export function updatePolicy(id:string) { return peerAppUpdateStore.getSnapshot().policies.get(id); }
export function updateEntry(id:string) { return peerAppUpdateStore.getSnapshot().entries.get(id) ?? {kind:''}; }
export async function verifyUpdate(invoke: any, id: string, observedVersion: string) {
  await probeMobilePeerUpdate(invoke, id, { force: true, silent: true, observedVersion });
}
export function checkUpdates(invoke:any, rows:any[], force:boolean, current:()=>boolean) {
  return probeMobilePeerUpdates(invoke,rows.filter(updatable).map(d=>({deviceId:d.deviceId,observedVersion:d.appVersion})),{force,shouldContinue:current});
}
export async function installUpdate(invoke:any,id:string,target:string,current:string) {
  const r = await startMobilePeerUpdate(invoke,id,target,current);
  return r.ok ? '' : r.code;
}
export async function machine(invoke:any,id:string,force:boolean) {
  return probeMachineStatus(invoke,id,{force});
}
import { createPluginManagementController } from '../../../mobile/src/plugins/pluginManagementController';

const MAX_EMPTY_CHAIN=3;
function createSession(id:string,invoke:any,current:()=>boolean,uuid:()=>string,changed:()=>void,t:Localize) {

  const client=createPluginManagementClient({deviceId:id,invoke:(...args)=>invoke(...args),isCurrent:()=>current()});
  const ctl=createPluginManagementController(client,{
    onChange:()=>changed(),createOperationId:uuid,snapshotRead:'installed'
  });
  let detail:any, installed:any, paging:Promise<boolean>|undefined;
  let snapshot:ReturnType<typeof ctl.getState>['snapshot'], snapshotRevision=0, detailRead=0;
  let legacyMarket:ReturnType<typeof client.snapshot>|undefined;
  const readPaging=()=>paging??=(client.catalogPaging().catch(error=>{paging=undefined;throw error}));
  const ghosts=()=>ctl.getState().snapshot?.ghosts??[];
  const active=()=> {if(!client.isCurrent()) throw Error('PLUGIN_MANAGEMENT_STALE')};
  function verify(a:any,b:any){
    if(!a || !b || a.pluginId!==b.pluginId || a.releaseId!==b.releaseId || a.version!==b.version ||
      a.ghostId!==b.ghostId || a.namespace!==b.namespace || a.sourceType!==b.sourceType ||
      (a.sourceType!=='server' && !samePluginMarketSourceIdentity(a.sourceIdentity,b.sourceIdentity)) ||
      b.installState==='conflict' || a.installState!==b.installState) throw Error('PLUGIN_INSTALL_CHANGED');
  }
  return {
    attach(next:any,valid:()=>boolean,notify:()=>void,translate:Localize){t=translate;invoke=next;current=valid;changed=notify;ctl.setOnline(true);},
    leave(){
      changed=()=>{};t=()=>'';
      if(ctl.hasOpenOperation()){ctl.setOnline(false);current=()=>false;invoke=undefined;}
      else {ctl.dispose();pending.delete(id)}
    },
    state(){
      const s=ctl.getState(), c=s.receipt?.consent;
      if (s.snapshot!==snapshot) {
        snapshot=s.snapshot;
        if(snapshot) snapshotRevision++;
        legacyMarket=undefined;
      }
      return {busy:s.busy,open:ctl.hasOpenOperation(),outcome:s.outcome,error:s.errorCode,capability:s.capability,
        snapshotRevision,hasSnapshot:!!snapshot,finalReadback:s.finalReadback??'',cancel:ctl.canCancelNow(),message:consentText(c,t),consent:s.outcome==='confirmation'&&c ? JSON.stringify(c):'',
        rows:ghosts().map(g=>({id:g.instanceKey,approval:pluginApprovalToken(g),approved:g.approval.state==='approved',
          settingsPage:s.snapshot?.settingsPage===true,name:g.manifest.name,version:g.manifest.version,
          description:g.manifest.description??'',author:g.manifest.author??'',iconDataUrl:g.iconDataUrl??'',
          enabled:g.enabled,builtin:!!g.builtin,ui:!!s.snapshot?.uiCapabilityApproval&&pluginNeedsUiApproval(g)}))};
    },
    async refresh(){await ctl.refresh()},
    async counts(query:string=''){
      return ctl.getState().snapshot&&await readPaging()?(await client.catalog({scope:'all',query,limit:1,counts:true})).counts:null;
    },
    async catalog(filter:string,query:string,cursor:string,category:string,force=false){
      const spec=pluginMarketRequest(filter,query);
      const paged=ctl.getState().snapshot&&await readPaging();
      if(!paged&&(force||!legacyMarket)){
        const request=client.snapshot();
        legacyMarket=request;
        void request.catch(()=>{if(legacyMarket===request)legacyMarket=undefined});
      }
      const legacy=paged?undefined:(await legacyMarket)?.market;
      const items:any[]=[];
      for(let chain=0;;chain++){
        const page=paged?await client.catalog({...spec,query,cursor:cursor||null}):legacy;
        if(!page) throw Error('NO_MARKET');
        const fresh=page.items.filter(i=>pluginMarketMatchesFilter(i,filter) && (paged ||
          ((spec.scope==='all'||(spec.scope==='custom'?i.sourceType!=='server':i.scope===spec.scope)) &&
          [i.name,i.description,i.author,i.ghostId].join(' ').toLowerCase().includes(query.trim().toLowerCase()))))
          .map(i=>({...i,category:pluginMarketCategory(i)}));
        items.push(...fresh);
        cursor=paged?page.nextCursor||'':'';
        const contributed=fresh.some(i=>category==='all'||i.category===category);
        if(!cursor||contributed||chain>=MAX_EMPTY_CHAIN||(category==='all'&&filter!=='official'&&filter!=='community'))
          return {items,cursor,error:page.unavailableReason||page.organizationAccessError||''};
      }
    },
    async select(item:any){
      const read=++detailRead;
      detail=undefined;installed=undefined;
      const row=await client.detail(item.pluginId,()=>read===detailRead);
      if(read!==detailRead)throw Error('PLUGIN_MANAGEMENT_STALE');
      verify(item,row);
      const match=ghosts().find(g=>marketItemMatchesPlugin(row,g));
      if((row.installState==='not-installed')!==!match)throw Error('PLUGIN_INSTALL_CHANGED');
      detail=row; installed=match;
      return {settingsId:match?.enabled&&match.approval.state==='approved'?match.instanceKey:'',item:{...row,category:pluginMarketCategory(row)},unverified:pluginMarketSourceUnverified(row),
        repository:row.sourceIdentity?.kind==='git'?row.sourceIdentity.repository:'',tools:pluginMarketTools(row.manifest)};
    },
    async install(){
      active();
      if(!detail || pluginMarketSourceUnverified(detail))throw Error('PLUGIN_SOURCE_UNVERIFIED');
      await ctl.install(detail,installed);
    },
    showConsent(key:string){
      const state=ctl.getState(), consent=state.receipt?.consent;
      if(state.outcome==='confirmation'&&consent&&key===JSON.stringify(consent))ctl.markConsentShown(consent.requestId);
      return ctl.canCancelNow();
    },
    async act(kind:string,key:string){
      active();
      if(kind==='query')return ctl.reconcile();
      if(kind==='cancel')return ctl.cancel();
      if(kind==='yes'||kind==='no'){
        if(!key||key!==JSON.stringify(ctl.getState().receipt?.consent))throw Error('STALE');
        ctl.markConsentShown(ctl.getState().receipt!.consent!.requestId);return ctl.answer(kind==='yes');
      }
      const item=ghosts().find(g=>g.instanceKey===key);
      if(!item)throw Error('STALE');
      if(kind==='remove')return ctl.uninstall(item);
      if(kind==='enable'||kind==='disable')return ctl.setEnabled(item,kind==='enable');
      if(kind==='approve')return ctl.approveUi(item);
      if(kind==='defer')return ctl.deferUi(item);
    },
    dispose:()=>ctl.dispose()
  }
}
