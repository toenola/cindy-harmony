export interface SocketDiscovery { start():void; close():void; updatePort(port:number):void }
export interface LanEvent { id:string; port:number; txt:Record<string,string>; addresses:string[] }
export interface Subscription { remove():void }
export interface NativeLan {
  addListener(name:string, receive:(event:LanEvent)=>void):Subscription;
  startLan(port:number,txt:string):Promise<string>;
  updateLan(id:string,txt:string):Promise<void>;
  stopLan(id:string):Promise<void>;
}
export function discovery(options:Object,command:(request:Object)=>Object,guard:()=>void,createNative:()=>NativeLan):SocketDiscovery;
