import '../portable/polyfill';
import { assertMobileViewPackage, mobileViewPackages } from '../../../mobile/src/session/mobileViewPackage';
import { McpAppController, McpAppHeightGuard, MCP_APP_MAX_HEIGHT } from '../../../../packages/maker-shared/src/mcpAppController';
import { mcpAppSandboxDocument, HOST_APP_SDK_PATH, CINDY_VIEW_STATE_SDK_PATH, CINDY_VIEW_STATE_REACT_SDK_PATH,
  pluginAssetType, parseMcpAppHistory } from '../../../../packages/maker-shared/src/mcpApps';
import { withHostAppSdk } from '../../../../packages/maker-shared/src/mcpAppSdk';
export { parseGhostCardSessionLink } from '../../../../packages/maker-shared/src/ghostCardForm';
export { extractPayloadToolCardIds } from '../../../../packages/maker-shared/src/payloadSummary';
export { assertMobileViewPackage };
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

let packageOwner = { scope: '' };

export class PluginView {
  private owner: object;
  private controller: McpAppController;
  private abort = new AbortController();
  private files = new Map<string,{mime:string,body?:string,bytes?:ArrayBuffer,policy:string}>();
  private resource = '';
  private height = new McpAppHeightGuard(() => {});
  constructor(scope: string, private device: string, session: string, client: string, private key: string,
    private invoke: (input: object, timeout?: number, signal?: AbortSignal) => Promise<unknown>, inject: (script: string) => void,
    private fail: (update:boolean) => void, resize: (height: number) => void, openLink: (url: string) => void) {
    if (packageOwner.scope !== scope) packageOwner = { scope };
    this.owner = packageOwner;
    this.controller = new McpAppController((_id, request) =>
      invoke(request.op === 'open' ? {...request,viewPackage:1} : request),
      session, client, message => {
        if (this.abort.signal.aborted) return;
        if (localFile(message)) return fail(false);
        const text = JSON.stringify(JSON.stringify(message)).replace(/</g,'\\u003c');
        inject("window.dispatchEvent(new MessageEvent('message',{data:JSON.parse(" + text + "),source:window}));true;");
      }, message => {
        const value = message.params?.height;
        if (message.method === 'ui/notifications/size-changed' && typeof value === 'number' && value > 0 && Number.isFinite(value))
          resize(this.height.accept(value));
      }, error => fail(/MCP_APP_WEBVIEW_UPDATE_REQUIRED/.test(String(error))), async (url,current) => {
        if (!current?.() || this.abort.signal.aborted || !url.startsWith('cindy://session/')) throw Error('MCP_APP_LINK_NOT_AUTHORIZED');
        openLink(url);
      });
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
