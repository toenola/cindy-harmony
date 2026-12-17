export interface GiftCard {
  amount:string; status:string; destination:string; senderName:string; message?:string; validityDays?:number; claimDeadline?:string;
}
export interface GiftResult { card: GiftCard; credit?: GiftCredit }
export interface GiftCredit { state:string; expiresAt?:string }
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
export interface PluginRow {id:string;approval:string;approved:boolean;settingsPage:boolean;name:string;version:string;enabled:boolean;builtin:boolean;ui:boolean}
export interface MarketItem {pluginId:string;name:string;version:string;installState:string;sourceType:string;sourceIdentity?:Object}
export interface MarketPage {items:MarketItem[];cursor:string;error:string}
export interface PluginState {message:string;busy:boolean;open:boolean;outcome:string;error:string;capability:string;cancel:boolean;consent:string;rows:PluginRow[]}
export interface PluginSession {
  state():PluginState;
  refresh():Promise<void>;
  catalog(filter:string,query:string,cursor:string):Promise<MarketPage>;
  select(item:MarketItem):Promise<string>;
  install():Promise<void>;
  act(kind:string,key:string):Promise<void>;
  leave():void;
  dispose():void;
}
export function pluginBusy(device:string):boolean;
export function pluginSession(id:string,invoke:RemoteInvoke,current:()=>boolean,uuid:()=>string,changed:()=>void,t:(key:string,count?:string)=>string):PluginSession;
