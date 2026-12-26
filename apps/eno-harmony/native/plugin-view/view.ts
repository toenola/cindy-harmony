import '../portable/polyfill';
import { assertMobileViewPackage, mobileViewPackages } from '../../../mobile/src/session/mobileViewPackage';
import { McpAppController, McpAppHeightGuard, McpAppMeasuredHeights, MCP_APP_MAX_HEIGHT } from '../../../../packages/maker-shared/src/mcpAppController';
import { mcpAppSandboxDocument, HOST_APP_SDK_PATH, CINDY_VIEW_STATE_SDK_PATH, CINDY_VIEW_STATE_REACT_SDK_PATH,
  pluginAssetType, parseMcpAppHistory, McpAppSdkCache } from '../../../../packages/maker-shared/src/mcpApps';
import { withHostAppSdk } from '../../../../packages/maker-shared/src/mcpAppSdk';
export { parseGhostCardSessionLink } from '../../../../packages/maker-shared/src/ghostCardForm';
export { extractPayloadToolCardIds } from '../../../../packages/maker-shared/src/payloadSummary';
export { assertMobileViewPackage, McpAppMeasuredHeights };
export { unpackMobileViewPackage } from '../../../mobile/src/session/mobileViewPackage';

export function pluginHistory(content: unknown) {
  const app = parseMcpAppHistory(content);
  return app && { title: app.title, fallbackText: app.text, plugin: app.plugin, initialHeight: app.initialHeight };
}

function localFile(value: unknown, depth = 0): boolean {
  if (!value || typeof value !== 'object' || depth > 24) return false;
  const obj = value as Record<string,unknown>;
  return (obj.type === 'resource_link' && typeof obj.uri === 'string' && /^(cindy-media:|library:|handoff:)/i.test(obj.uri))
    || Object.values(obj).some(child => localFile(child, depth + 1));
}

const DEFAULT_HEIGHT = 320;
const MEASUREMENT_FALLBACK_MS = 500;
const UNMEASURED_GRACE_MS = 1_500;

let packageOwner = { scope: '' };
let pageCache: McpAppSdkCache | undefined;

export interface PluginViewState { loading: boolean; height: number; unmeasured: boolean }
export interface PluginViewHost {
  ownerCurrent: () => boolean;
  digest: (text: string) => Promise<string>;
  keyboardVisible: () => boolean;
  heights: McpAppMeasuredHeights;
  declaredHeight: number;
}

export class PluginView {
  private owner: object;
  private controller: McpAppController;
  private abort = new AbortController();
  private files = new Map<string,{mime:string,body?:string,bytes?:ArrayBuffer,policy:string}>();
  private resource = '';
  private height = new McpAppHeightGuard(() => {});
  private heightKey: string;
  private placeholder: number;
  private state: PluginViewState;
  private width = 0;
  private hasSize = false;
  private resultDelivered = false;
  private phase: 'static' | 'initializing' | 'ready' = 'static';
  private measuringWithKeyboard = false;
  private pending?: { height: number; width: number; keyboardVisible: boolean };
  private fallbackTimer?: ReturnType<typeof setTimeout>;
  private unmeasuredTimer?: ReturnType<typeof setTimeout>;
  constructor(scope: string, private device: string, session: string, client: string, private key: string,
    private invoke: (input: object, timeout?: number, signal?: AbortSignal) => Promise<unknown>, inject: (script: string) => void,
    private fail: (update:boolean) => void, private changed: (state: PluginViewState) => void, openLink: (url: string) => void,
    private host: PluginViewHost) {
    if (packageOwner.scope !== scope) packageOwner = { scope };
    const owner = this.owner = packageOwner;
    const cache = pageCache ??= new McpAppSdkCache(host.digest);
    this.heightKey = JSON.stringify([device, session, client]);
    this.placeholder = host.declaredHeight || DEFAULT_HEIGHT;
    this.state = { loading: true, height: this.placeholder, unmeasured: true };
    this.controller = new McpAppController((_id, request) => request.op === 'open'
      ? cache.open(owner, device, request, input => invoke(input.op === 'open' ? {...input,viewPackage:1} : input), () => {
        if (!host.ownerCurrent()) throw Error('MCP_APP_OWNER_CHANGED');
      }) : invoke(request),
      session, client, message => {
        if (this.abort.signal.aborted) return;
        if (localFile(message)) return fail(false);
        if (message.method === 'ui/notifications/tool-result' || message.method === 'ui/notifications/tool-cancelled') {
          this.resultDelivered = true;
          this.scheduleFallback();
        }
        const text = JSON.stringify(JSON.stringify(message)).replace(/</g,'\\u003c');
        inject("window.dispatchEvent(new MessageEvent('message',{data:JSON.parse(" + text + "),source:window}));true;");
      }, message => this.observe(message.method, message.params?.height),
      error => fail(/MCP_APP_WEBVIEW_UPDATE_REQUIRED/.test(String(error))), async (url,current) => {
        if (!current?.() || this.abort.signal.aborted || !url.startsWith('cindy://session/')) throw Error('MCP_APP_LINK_NOT_AUTHORIZED');
        openLink(url);
      });
  }
  private update(value: Partial<PluginViewState>) {
    if (this.abort.signal.aborted) return;
    this.state = {...this.state,...value};
    this.changed(this.state);
  }
  private observe(method: string | undefined, value: unknown) {
    if (this.abort.signal.aborted) return;
    if (method === 'ui/initialize') {
      this.phase = 'initializing';
      this.height.reset();
      this.pending = undefined;
      clearTimeout(this.fallbackTimer);
      this.fallbackTimer = undefined;
    }
    if (method === 'ui/notifications/initialized') {
      this.phase = 'ready';
      this.update({loading:false});
      this.scheduleFallback();
      if (this.state.unmeasured && this.unmeasuredTimer === undefined)
        this.unmeasuredTimer = setTimeout(() => this.update({unmeasured:false}), UNMEASURED_GRACE_MS);
    }
    if (method !== 'ui/notifications/size-changed' || typeof value !== 'number' || !Number.isFinite(value) || value <= 0
      || !this.width || (this.phase === 'initializing' && this.resultDelivered)) return;
    const keyboardVisible = this.host.keyboardVisible();
    if (this.measuringWithKeyboard !== keyboardVisible) {
      this.height.reset();
      this.measuringWithKeyboard = keyboardVisible;
    }
    this.pending = {height:this.height.accept(value),width:this.width,keyboardVisible};
    if (this.phase === 'ready' && this.resultDelivered) this.adoptMeasurement();
    else this.scheduleFallback();
  }
  private scheduleFallback() {
    if (!this.pending || this.fallbackTimer !== undefined || this.phase === 'initializing') return;
    if (this.phase === 'static' || this.resultDelivered)
      this.fallbackTimer = setTimeout(() => this.adoptMeasurement(), MEASUREMENT_FALLBACK_MS);
  }
  private adoptMeasurement() {
    clearTimeout(this.fallbackTimer);
    this.fallbackTimer = undefined;
    const sample = this.pending;
    this.pending = undefined;
    if (!sample || sample.width !== this.width || this.abort.signal.aborted) return;
    this.hasSize = true;
    if (!sample.keyboardVisible && !this.host.keyboardVisible())
      this.host.heights.remember(this.heightKey, sample.width, sample.height);
    clearTimeout(this.unmeasuredTimer);
    this.update({height:sample.height,unmeasured:false});
  }
  setWidth(width: number) {
    if (!Number.isFinite(width) || width <= 0 || width === this.width || this.abort.signal.aborted) return;
    this.width = width;
    this.height.resize(width);
    if (this.hasSize) return;
    const remembered = this.host.heights.get(this.heightKey, width);
    this.update({height:remembered ?? this.placeholder,...(remembered !== undefined ? {unmeasured:false} : {})});
  }
  adoptRememberedHeight() {
    if (this.hasSize || !this.width) return;
    const remembered = this.host.heights.get(this.heightKey, this.width);
    if (remembered !== undefined) this.update({height:remembered,unmeasured:false});
  }
  private hostContext(theme: string, locale: string) {
    return { platform: 'mobile', theme, locale, 'cindy/open-link': true,
      deviceCapabilities:{touch:true,hover:false}, containerDimensions:{maxHeight:MCP_APP_MAX_HEIGHT} };
  }
  context(theme: string, locale: string) {
    void this.controller.context(this.hostContext(theme, locale)).catch(() => {});
  }
  async open(proxy: string, origin: string, theme: string, locale: string) {
    const doc = await this.controller.open(this.hostContext(theme, locale));
    if (!doc || doc.transport === 'sandbox' || this.abort.signal.aborted) throw Error('MCP_APP_INVALID_DOCUMENT');
    const descriptor = doc.viewPackage;
    let html = doc.html;
    this.resource = origin + '/resource.html';
    const asset = (path:string, mime:string, body:string) => this.files.set(origin + path,{mime,body,policy:"default-src 'none'"});
    if (descriptor) {
      assertMobileViewPackage(descriptor);
      if (html) throw Error('MCP_APP_INVALID_VIEW_PACKAGE');
      const fields = {viewId: doc.viewId, ticket: descriptor.ticket};
      const content = await mobileViewPackages.get(this.owner, this.device, descriptor, this.abort.signal,
        (offset, timeout, signal) => this.invoke({op:'package-read',...fields,offset},timeout,signal));
      if (this.abort.signal.aborted || (await this.invoke({op:'package-ready',...fields},2600,this.abort.signal) as {ok?:boolean})?.ok !== true
        || this.abort.signal.aborted) throw Error('MCP_APP_VIEW_UNAVAILABLE');
      const path = (name:string) => origin + '/__cindy/assets/' + name.split('/').map(encodeURIComponent).join('/');
      this.resource = path(content.entry);
      html = content.html;
      for (const [name,bytes] of content.files)
        this.files.set(path(name),{mime:pluginAssetType(name)!,bytes:bytes.slice().buffer,policy:"default-src 'none'"});
    }
    const addon = doc.sdk?.addons?.['cindy/view-state'];
    if (doc.sdk) asset(HOST_APP_SDK_PATH,'text/javascript',doc.sdk.source);
    if (addon) {
      asset(CINDY_VIEW_STATE_SDK_PATH,'text/javascript',addon.source);
      asset(CINDY_VIEW_STATE_REACT_SDK_PATH,'text/javascript',addon.reactSource);
    }
    if (!html || !doc.csp || /[\r\n]/.test(doc.csp)) throw Error('MCP_APP_INVALID_DOCUMENT');
    const body = withHostAppSdk(html,origin + HOST_APP_SDK_PATH,addon ? {
      coreUrl:origin + CINDY_VIEW_STATE_SDK_PATH, reactUrl:origin + CINDY_VIEW_STATE_REACT_SDK_PATH } : undefined);
    this.files.set(this.resource,{mime:'text/html',body,policy:doc.csp + ", default-src 'none'; script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; font-src 'self' data:; img-src 'self' data: blob:; connect-src 'self'; base-uri 'none'; object-src 'none'; form-action 'none'; frame-src 'none'; worker-src 'none'"});
    this.files.set(proxy,{mime:'text/html',body:mcpAppSandboxDocument(this.key,this.resource)
      .replace('<body>', '<body><script>if(!HTMLScriptElement.supports?.("importmap")||!("sandbox" in document.createElement("iframe")))window.ReactNativeWebView.postMessage(JSON.stringify({key:'+JSON.stringify(this.key)+',message:{method:"ui/notifications/sandbox-webview-update-required"}}));</script>'),
      policy:"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; frame-src "+origin+"; base-uri 'none'; form-action 'none'"});
  }
  file(url:string) { return this.files.get(url.split(/[?#]/,1)[0]); }
  receive(raw:string) {
    if (this.abort.signal.aborted || typeof raw !== 'string') return;
    try {
      const envelope = JSON.parse(raw);
      if (envelope?.key !== this.key) return;
      if (envelope.message.method === 'ui/notifications/sandbox-webview-update-required') return this.fail(true);
      if (envelope.message.method === 'ui/notifications/sandbox-proxy-ready') this.controller.sandboxReady(this.resource);
      else this.controller.receive(envelope.message);
    } catch { this.fail(false); }
  }
  close() {
    this.abort.abort();
    clearTimeout(this.fallbackTimer);
    clearTimeout(this.unmeasuredTimer);
    this.files.clear();
    void this.controller.close().catch(() => {});
  }
}

export class PluginActions {
  private pageId = '';
  private plugin = '';
  private revision = '';
  private epoch = 0;
  private timer?: ReturnType<typeof setTimeout>;
  private polling?: Promise<void>;
  private closed = false;
  private busy = false;
  private ref: { collectionId: string; kind: string; id: string };
  private items: {id:string; label:string; url?:string; disabled:boolean}[] = [];
  constructor(session:string, call:string, private invoke:(channel:string,input:object)=>Promise<any>,
    private notice:(text:string)=>void) {
    this.ref = {collectionId:'plugin-results',kind:'card',id:JSON.stringify([session,call])};
  }
  async load() {
    const resource = await this.invoke('maker:remote-resources:get', {client:{protocolVersion:1,
      primitives:['status','session-link','session-controls','plugin-card-actions','plugin-card-session-links','plugin-card-remote-session-links']},ref:this.ref});
    if (this.closed || resource?.ref?.id !== this.ref.id || resource.ref.kind !== 'card'
      || resource.ref.collectionId !== this.ref.collectionId || !Array.isArray(resource.blocks)) return;
    const texts:string[] = [];
    for (const block of resource.blocks) {
      if (block?.primitive !== 'plugin-card-actions') {
        if (typeof block?.fallbackMarkdown === 'string') texts.push(block.fallbackMarkdown);
        continue;
      }
      const data = block.data;
      if (!data || typeof data.pluginId !== 'string' || typeof data.revision !== 'string'
        || !Array.isArray(data.items) || data.items.length > 64 || data.supersededBy || data.mail?.supersededBy) return;
      this.plugin = data.pluginId;
      this.revision = data.revision;
      this.items = data.items.filter((item:any) => item && typeof item.id === 'string' && typeof item.label === 'string'
        && item.label.length <= 2048 && typeof item.disabled === 'boolean' && (item.url === undefined || typeof item.url === 'string')
        && !item.submit && !item.toggle && item.prompt === undefined && !data.mail);
    }
    return { text:texts.join('\n'), items:this.items };
  }
  private async page(actionId:string,input:object = {}) {
    const reply = await this.invoke('maker:remote-resources:invoke', {client:{protocolVersion:1,primitives:['plugin-page']},
      collectionId:'plugins',resourceRef:{collectionId:'plugins',kind:'plugin',id:this.plugin},actionId,input});
    return reply?.result;
  }
  private poll(epoch:number) {
    if (this.closed || !this.pageId || epoch !== this.epoch) return;
    const pageId = this.pageId;
    this.polling = this.page('poll',{pageId,after:0}).then(result => {
      if (this.closed || epoch !== this.epoch || pageId !== this.pageId) return;
      const latest = result?.notifications?.map((row:any) => typeof row?.text === 'string' ? row.text.trim() : '').filter(Boolean).pop();
      if (latest) this.notice(latest);
    }).catch(error => {
      if (!this.closed && this.pageId === pageId && error instanceof Error && error.message.startsWith('[NOT_FOUND] '))
        this.pageId = '';
    }).finally(() => {
      if (!this.closed && this.pageId && epoch === this.epoch) this.timer = setTimeout(() => this.poll(epoch),1000);
    });
  }
  async select(id:string) {
    const item = this.items.find(row => row.id === id);
    if (!item || item.disabled || item.url || this.closed || this.busy) return;
    this.busy = true;
    const epoch = ++this.epoch;
    this.notice('');
    clearTimeout(this.timer);
    try {
      await this.polling;
      if (this.closed) return;
      if (!this.pageId) {
        const lease = await this.page('open-interaction');
        if (typeof lease?.pageId !== 'string' || !lease.pageId) throw Error('PLUGIN_PAGE_CLOSED');
        if (this.closed) { await this.page('close', lease); return; }
        this.pageId = lease.pageId;
      }
      await this.invoke('maker:remote-resources:invoke', {client:{protocolVersion:1,primitives:['plugin-card-actions','plugin-card-forms']},
        collectionId:'plugin-results',resourceRef:this.ref,actionId:id,input:{revision:this.revision,pageId:this.pageId}});
    } finally {
      this.busy = false;
      this.poll(epoch);
    }
  }
  close() {
    this.closed = true;
    ++this.epoch;
    clearTimeout(this.timer);
    if (this.pageId) void this.page('close',{pageId:this.pageId}).catch(() => {});
  }
}
