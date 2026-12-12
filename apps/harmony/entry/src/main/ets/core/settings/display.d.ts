export const HTML_SNAPSHOT_CSP:string;
export function withSnapshotHtmlCsp(text:string):string;
export interface BubbleColors { background:string;foreground:string;border:string }
export const USER_BUBBLE_PRESETS:string[];
export function userBubbleSeed(value:string):string|null;
export function bubbleHueColor(hue:number):string;
export function parseUserBubblePreference(value:string):string;
export function resolveUserBubbleColors(value:string,mode:string,roles:string[]):BubbleColors|null;
export function resolveSystemLocale(tag:string):string;
export function isClassicalReplyStyle(style:string):boolean;
export function defaultClassicalReplyStyleFor(locale:string):string;
export const HTML_SNAPSHOT_MAX_ENTRIES:number;
export function snapshotFiles(entry:string,base:string,list:(path:string)=>Promise<Object|undefined>,active:()=>boolean):Promise<string[]>;
