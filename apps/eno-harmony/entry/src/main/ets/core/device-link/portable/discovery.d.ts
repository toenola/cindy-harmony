export interface SocketDiscovery { start():void; syncPeers(refresh?:boolean):void; networkChanged():void; close():void; updatePort(port:number):void }
export interface LanEvent { id:string; port:number; txt:Record<string,string>; addresses:string[] }
export interface Subscription { remove():void }
export interface NativeLan {
  foreground():boolean;
  onForeground(listener:(active:boolean)=>void):Subscription;
  withdrawLan(id:string):Promise<void>;
  addListener(name:string, receive:(event:LanEvent)=>void):Subscription;
  startLan(port:number,txt:string):Promise<string>;
  updateLan(id:string,txt:string):Promise<void>;
  stopLan(id:string):Promise<void>;
}
export function discovery(options:Object,command:(request:Object)=>Object,guard:()=>void,createNative:()=>NativeLan):SocketDiscovery;
