export interface GiftAmountLayout { x:number; baseline:number; size:number; maxWidth:number; color:string }
export interface GiftFace { code:string; imageUrl:string; amount:GiftAmountLayout }
export interface GiftCard {
  amount:string; status:string; destination:string; faceCode:string; face:GiftFace|null; senderName:string; message:string|null;
  validityDays:number|null; claimDeadline:string|null;
}
export interface GiftResult { card: GiftCard; credit?: GiftCredit|null }
export interface GiftCredit { state:string; amount:string; expiresAt:string|null }
export interface GiftAmountPath { fill:string; commands:string }
export function bundledGiftCardAmountLayout(faceCode:string):GiftAmountLayout|null;
export function giftCardAmountPath(layout:GiftAmountLayout|null,label:string):GiftAmountPath|null;
export function giftCardAmountLabel(amount:string,currency:string):string|null;
export function giftCardCodeFromInput(value:string):string|null;
export function projectGiftCardPreview(raw:Object):GiftResult;
export function projectGiftCardRedemption(raw:Object):GiftResult;
export function giftCardFailureForError(code:string,status:number):string|null;
export interface RemoteOptions { preSend?:()=>void }
export type RemoteInvoke = (id:string, channel:string,args:Object[],opts?:RemoteOptions)=>Promise<Object|undefined>;
export function owner(key:string):void;
export function computer(row:Object):boolean;
export function updatable(row:Object):boolean;
export const DEVICE_PRESET_ICON_IDS:string[];
export function deviceIconId(row:Object,custom:string):string;
export function devicePlatform(deviceId:string,platform:string|null):string;
export function signalBars(rttMs:number|null):number;
export interface InstallWindow { startHour:number; durationHours:number }
export interface UpdatePolicy { autoRelaunchOnIdle:boolean; autoUpdateWindow:InstallWindow|null; timeZone?:string }
export interface UpdatePatch { autoRelaunchOnIdle?:boolean; autoUpdateWindow?:InstallWindow|null }
export function updatePolicy(id:string):UpdatePolicy|undefined;
export function suspendMobilePeerUpdateVerification(id:string):void;
export function saveMobilePeerUpdatePolicy(invoke:RemoteInvoke,id:string,patch:UpdatePatch):Promise<boolean>;
export interface Update {kind:string;reason?:string;legacyChannel?:boolean;verifiedAt?:number;currentVersion?:string;targetVersion?:string;phase?:string;busy?:boolean;ready?:boolean}
export function watchUpdates(cb:()=>void):()=>void;
export function updateEntry(id:string):Update;
export function verifyUpdate(invoke:RemoteInvoke,id:string,observedVersion:string):Promise<void>;
export function checkUpdates(invoke:RemoteInvoke,rows:Object[],force:boolean,current:()=>boolean):Promise<void>;
export function installUpdate(invoke:RemoteInvoke,id:string,target:string,current:string):Promise<string>;
export interface Machine {kind:string;status?:Record<string,Object>}
export function machine(invoke:RemoteInvoke,id:string,force:boolean):Promise<Machine>;
export interface PluginRow {id:string;approval:string;approved:boolean;settingsPage:boolean;name:string;version:string;
  description:string;author:string;iconDataUrl:string;enabled:boolean;builtin:boolean;ui:boolean}
export interface MarketIcon {url:string;thumbnailUrl?:string;expiresAt:string}
export interface MarketItem {pluginId:string;name:string;version:string;installState:string;sourceType:string;sourceIdentity?:Object;
  releaseId:string;ghostId:string;namespace?:string|null;description:string|null;author:string|null;scope:string;
  publisherKind?:string|null;marketCategory?:string;publishedAt:string;icon:MarketIcon|null;enabled:boolean|null;
  sourceMarketName:string|null;category:string}
export interface MarketPage {items:MarketItem[];cursor:string;error:string}
export interface MarketCounts {all:number;public:number;organization:number;personal:number;custom:number;official?:number;community?:number}
export interface PluginTool {name:string;description:string}
export interface PluginDetail {settingsId?:string;item:MarketItem;unverified:boolean;repository:string;tools:PluginTool[]}
export const pluginMarketCategories:string[];
export function pluginMarketFilterCount(counts:MarketCounts|null,filter:string):number|undefined;
export function pluginMarketOrigin(item:MarketItem):string|null;
export function pluginMarketPublisher(item:MarketItem):string|null;
export function pluginMarketAuthor(item:MarketItem):string|null;
export function pluginMarketIconUri(item:MarketItem,field?:string):string|undefined;
export interface PluginState {message:string;busy:boolean;open:boolean;outcome:string;error:string;capability:string;snapshotRevision:number;hasSnapshot:boolean;finalReadback:string;cancel:boolean;consent:string;rows:PluginRow[]}
export interface PluginSession {
  state():PluginState;
  refresh():Promise<void>;
  counts(query?:string):Promise<MarketCounts|null>;
  catalog(filter:string,query:string,cursor:string,category:string,force?:boolean):Promise<MarketPage>;
  select(item:MarketItem):Promise<PluginDetail>;
  install():Promise<void>;
  showConsent(key:string):boolean;
  act(kind:string,key:string):Promise<void>;
  leave():void;
  dispose():void;
}
export function pluginBusy(device:string):boolean;
export function pluginSession(id:string,invoke:RemoteInvoke,current:()=>boolean,uuid:()=>string,changed:()=>void,t:(key:string,count?:string)=>string):PluginSession;
