export interface TerminalSpan {
  text:string; tone:string; bold:boolean; italic:boolean; dim:boolean; underline:boolean; inverse:boolean
}
export interface TerminalLine {id:number; spans:TerminalSpan[]}
export interface TerminalFrame {phase:string;error:string;title:string;lines:TerminalLine[];truncated:boolean;exit:string}
export interface TerminalSession {
  connect(shell:string,restart:boolean):Promise<void>;
  resize(width:number,height:number):void;
  push(payload:Object):void;
  inputEpoch():number;
  sendDraft(text:string,key:string,secure:boolean,confirm:(preview:string)=>Promise<boolean>):Promise<boolean>;
  write(data:string):boolean;
  clear():void;
  ping():Promise<void>;
  disconnect(reason:string):void;
  resume():void;
  close():void;
}
export function shortcut(key:string):string;
export function terminal(invoke:(input:Record<string,Object>)=>Promise<Object|undefined>,changed:(frame:TerminalFrame)=>void,closedIdle:string):TerminalSession;
