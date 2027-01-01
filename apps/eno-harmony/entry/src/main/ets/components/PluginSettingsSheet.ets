import { PaneSheetScrollConnection, paneSheetScroll } from './common/PaneSheetScroll';
import { RemoteAgentDevice, remoteAgentModelOptions, selectRemoteAgentDevices } from '../core/tasks/RemoteAgentCatalogs';
import { PluginPickerPeer } from '../core/plugin-engines/PluginEngineStore';
import { PluginEngine, pluginPickerModels } from '../core/plugin-engines/PluginEngines';
import { CompanionModelGroup, parseCompanionModelGroups } from '../core/tasks/CompanionProfile';
import { util } from '@kit.ArkTS';
import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { AppConfig } from '../AppConfig';
import { AppServices } from '../core/AppServices';
import { AccountSecrets } from '../core/auth/AccountVault';
import { PluginCallbackListener } from '../core/plugin-view/PluginOAuth';
import { SettingsHost, pluginCapabilities, preferences } from '../core/plugin-view/settings';
import { readStr, readObj, recordOrEmpty } from '../core/tasks/TaskModels';
import { readTaskDetail } from '../core/tasks/TaskDetails';
import { ComposerModelOption } from '../core/ComposerCatalog';
import { orcaWorkerHostModelOptions, orcaWorkerOptionAvailable } from '../core/tasks/OrcaWorkerFormPresentation';
import { uiConfirm, uiConfirmCopy } from './common/UiOverlay';
import { UiActionButton } from './common/UiActions';
import { UiListGroup, UiListRow } from './common/UiList';
import { GlassListDivider } from './common/GlassListDivider';
import { UI_SPACE_GROUP, UI_SPACE_PAGE } from './UiKit';

class SettingsBridge {
  send: (raw: string) => void = () => {};
  postMessage(raw: string): void { this.send(raw); }
}

class SettingsPorts {
  device: string = '';
  id: string = '';
  approval: string = '';
  account: string = AppServices.instance.auth.activeMembership;
  realm: string = AppConfig.region;
  peer: string = AppServices.instance.client.getDeviceId();
  dark: boolean = false;
  releaseAuthorization: () => void = () => {};
  listener: PluginCallbackListener = new PluginCallbackListener();
  secrets: AccountSecrets = new AccountSecrets();
  random = (size: number): Uint8Array => cryptoFramework.createRandom().generateRandomSync(size).data;
  uuid = (): string => util.generateRandomUUID();
  decode = (bytes: Uint8Array): string => util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(bytes);
  read = (key: string): Promise<string> => this.secrets.read(key);
  write = (key: string, value: string): Promise<void> => this.secrets.write(key, value);
  foreground = (): boolean => AppServices.instance.appInForeground;
  current: () => boolean = () => false;
  browser: (url: string, name: string, code: string, expires: number) => Promise<void> = async () => {};
  confirm: (data: Record<string, Object>) => Promise<boolean> = async () => false;
  directory: (data: Record<string, Object>) => Promise<string> = async () => '';
  invoke: (channel: string, args: Object[]) => Promise<Object | undefined> = async () => undefined;
  inject: (text: string) => void = () => {};
  notice: (text: string) => void = () => {};
  failure: (text: string) => void = () => {};
}

@Component
export struct PluginSettingsSheet {
  sheetScroll?: PaneSheetScrollConnection;
  private readonly settingsScroller: Scroller = new Scroller();
  device: string = '';
  plugin: string = '';
  approval: string = '';
  approved: boolean = false;
  settingsPage: boolean = false;
  valid: () => boolean = () => false;
  @StorageProp('cindyColorMode') mode: number = -1;
  @State private busy: boolean = false;
  @State private original: boolean = false;
  @State private tasks: boolean = false;
  @State private errorText: string = '';
  @State private statusText: string = '';
  @State @Watch('syncWebSheet') private url: string = '';
  @State private revision: string = '';
  @State private modes: string[] = [];
  @State private permission: string = '';
  @State private defaultPermission: string = '';
  @State private model: string = '';
  @State private modelGroup: string = '';
  @State private modelSelection: string = '';
  @State private models: ComposerModelOption[] = [];
  @State private query: string = '';
  @State private choosing: boolean = false;
  @State private directoryOpen: boolean = false;
  @State private path: string = '';
  private resolvePath?: (path: string) => void;
  private controller: webview.WebviewController = new webview.WebviewController();
  private bridge: SettingsBridge = new SettingsBridge();
  private origin: string = '';
  private host?: SettingsHost;
  private ports?: SettingsPorts;
  @State private retryAuthorization: boolean = false;
  private authorizing: boolean = false;
  private active: boolean = false;
  private identity: string = '';
  private statusOff?: () => void;
  private accountScope: string = '';
  private unsubscribe?: () => void;
  private remote: boolean = false;
  private devices: RemoteAgentDevice[] = [];
  private localModels: ComposerModelOption[] = [];
  private engines: PluginEngine[] = [];
  private offCatalog?: () => void;
  @State private groups: CompanionModelGroup[] = [];

  private permissionLabel(value: string): string {
    return ['auto', 'default', 'ask', 'acceptEdits', 'bypassPermissions'].includes(value) ? this.copy('perm_' + value) : value;
  }

  private owner: string = '';

  private copy(key: string): string {
    return this.getUIContext().getHostContext()!.resourceManager.getStringByNameSync('v160_task_' + key);
  }

  private syncWebSheet(): void {
    this.sheetScroll?.setIndependentPreview(this.url.length > 0);
  }

  aboutToAppear(): void {
    this.active = true;
    const app = AppServices.instance;
    this.accountScope = app.catalogOwnerScope;
    this.owner = app.moduleScope;
    this.statusOff = app.onStatus((status: string): void => {
      if (status !== 'online' && this.authorizing) this.disconnected();
    });
    this.unsubscribe = app.onModulePush((device: string, channel: string): void => {
      if ((device === this.device && channel === 'link-closed') || !this.current()) this.disconnected();
    });
    void this.load();
  }

  private disconnected(): void {
    if (this.authorizing) {
      this.retryAuthorization = true;
      this.errorText = this.getUIContext().getHostContext()!.resourceManager.getStringSync($r('app.string.v171_authorizationDisconnected').id);
    }
    this.stop();
  }

  aboutToDisappear(): void {
    this.statusOff?.();
    this.active = false;
    this.unsubscribe?.();
    this.stop();
  }

  private current(): boolean {
    const app = AppServices.instance;
    return this.active && this.valid() && this.owner === app.moduleScope &&
      (!this.identity || this.identity === app.client.connectionIdentity(this.device));
  }

  private stop(): void {
    this.offCatalog?.();
    this.choosing = false;
    this.resolvePath?.('');
    this.directoryOpen = false;
    this.bridge.send = () => {};
    this.url = '';
    this.ports?.releaseAuthorization();
    void this.ports?.listener.close().catch(() => {});
    void this.host?.close().catch(() => {});
    this.host = undefined;
    this.ports = undefined;
  }

  private async invoke(channel: string, args: Object[]): Promise<Object | undefined> {
    return readTaskDetail(this.device, channel, args, () => this.current());
  }

  private failure(message: string): void {
    this.errorText = this.copy(/CONFLICT|REVISION/.test(message) ? 'conflict' :
      /CHANNEL_NOT_ALLOWED|UPDATE_REQUIRED|UNSUPPORTED_CAPABILITY/.test(message) ? 'update_plugin' :
      /CANCELLED|OAUTH_CLOSED/.test(message) ? 'cancelled' : 'failed_plugin');
  }

  private async retryStep(): Promise<void> {
    const app = AppServices.instance;
    if (this.busy || !this.active || !this.valid() || this.accountScope !== app.catalogOwnerScope) return;
    this.owner = app.moduleScope;
    this.identity = '';
    await this.load();
    if (this.retryAuthorization && this.current() && this.original && !this.errorText) {
      await this.openPage();
      if (this.url) this.retryAuthorization = false;
    }
  }

  private async load(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.errorText = '';
    this.revision = '';
    this.stop();
    try {
      await AppServices.instance.openLink(this.device);
      this.identity = AppServices.instance.client.connectionIdentity(this.device);
      if (!this.current()) return;
      const features = await pluginCapabilities((channel: string, args: Object[]) => this.invoke(channel, args), this.plugin);
      if (!this.current()) return;
      this.original = features.settings && this.settingsPage;
      this.tasks = features.tasks && this.approved;
      if (this.tasks) await this.readPreferences();
      if (!this.original && !this.tasks) this.errorText = this.copy('unavailable');
    } catch (error) { this.failure((error as Error).message); }
    finally { this.busy = false; }
  }

  private async readPreferences(patch?: Record<string, Object>): Promise<void> {
    const data = await preferences((channel: string, args: Object[]) => this.invoke(channel, args), this.device, this.plugin, patch);
    if (!this.current()) return;
    const config = readObj(data, 'config');
    this.revision = readStr(data, 'revision');
    this.permission = readStr(config, 'permissionMode');
    this.defaultPermission = readStr(data, 'defaultPermissionMode');
    this.remote = data['remoteRoutes'] === true;
    this.modes = data['permissionModes'] as string[];
    this.modelGroup = readStr(config, 'modelGroup');
    this.model = this.modelGroup || readStr(config, 'model');
    this.modelSelection = this.modelGroup ? '' : this.modelSelectionKey(config);
  }

  private async save(field: string, value: Object | null): Promise<void> {
    if (!this.current() || this.busy || !this.revision || this.errorText) return;
    this.busy = true;
    try {
      if (value === 'auto' && !await uiConfirm(this.getUIContext(), uiConfirmCopy(this.copy('permission'),
        this.copy('auto_permission'), this.copy('approve'), this.copy('cancel')))) return;
      const patch: Record<string, Object | null> = { 'expectedRevision': this.revision };
      patch[field] = value;
      await this.readPreferences(patch as Record<string, Object>);
      this.choosing = false;
    } catch (error) { this.failure((error as Error).message); }
    finally { this.busy = false; }
  }

  private async chooseModel(): Promise<void> {
    this.busy = true;
    try {
      const payload = await this.invoke('maker:provider:list', []);
      if (!this.current()) return;
      const options: ComposerModelOption[] = [];
      for (const agent of ['claude-code', 'codex', 'pi']) {
        options.push(...orcaWorkerHostModelOptions(payload, agent, new Map<string, boolean>(), null));
      }
      this.localModels = options.filter((option: ComposerModelOption) => orcaWorkerOptionAvailable(option));
      this.choosing = true;
      this.offCatalog?.();
      const app = AppServices.instance;
      this.devices = this.remote ? selectRemoteAgentDevices(app.tasks.deviceList, this.device,
        app.remoteAgentCatalogs.cachedDeviceIds(), this.copy('unknown')) : [];
      this.engines = [];
      this.refreshOptions();
      this.offCatalog = app.remoteAgentCatalogs.onChanged(() => this.refreshOptions());
      if (this.remote) app.remoteAgentCatalogs.refresh(this.devices);
      const peers: PluginPickerPeer[] = [];
      for (const device of this.devices) {
        const peer = new PluginPickerPeer();
        peer.id = device.deviceId;
        peer.name = device.name;
        peer.online = device.canOpen;
        peers.push(peer);
      }
      void app.pluginEngines.loadPicker(this.device, peers, () => this.current() && this.choosing,
        (rows: PluginEngine[]) => { this.engines = rows; this.refreshOptions(); });
      this.groups = [];
      const args: Record<string, Object> = { 'includeSourceRoutes': true };
      const groups = await this.invoke('model-groups:get', [args]).catch(() => undefined);
      if (this.current() && this.choosing) this.groups = parseCompanionModelGroups(groups);
    } catch (error) { this.failure((error as Error).message); }
    finally { this.busy = false; }
  }

  private refreshOptions(): void {
    if (!this.current() || !this.choosing) return;
    const rows = this.localModels.slice();
    const catalogs = AppServices.instance.remoteAgentCatalogs.catalogs(this.devices);
    for (const agent of ['claude-code', 'codex', 'pi']) {
      rows.push(...remoteAgentModelOptions(catalogs, agent, undefined, null).filter((row: ComposerModelOption) =>
        orcaWorkerOptionAvailable(row)));
    }
    for (const engine of this.engines) {
      if (engine.hidden || engine.availability === 'unavailable') continue;
      for (const model of pluginPickerModels(engine, '')) {
        const row = new ComposerModelOption();
        row.pickerHarness = 'acp';
        row.providerId = engine.providerId;
        row.id = model.id;
        row.label = engine.name + ' · ' + (model.id === 'default' ? this.copy('perm_default') : model.label);
        row.agentDeviceId = engine.deviceId;
        row.agentDeviceName = engine.deviceName;
        rows.push(row);
      }
    }
    this.models = rows;
  }

  private async selectGroup(id: string): Promise<void> {
    if (!this.current() || this.busy) return;
    const selection: Record<string, Object> = { 'type': 'route', 'id': id };
    const args: Record<string, Object> = { 'selection': selection };
    const local: Record<string, Object | null> = { 'agentDeviceId': null };
    if (!this.remote) args['location'] = local;
    this.busy = true;
    try {
      const result = recordOrEmpty(await this.invoke('model-groups:resolve', [args]));
      if (!this.current()) return;
      if (result['outcome'] !== 'routed') { this.errorText = this.copy('unavailable'); return; }
      const route = readObj(result, 'route');
      const acp = route['agentKind'] === 'acp';
      const patch: Record<string, Object | null> = { 'agentKind': route['agentKind'], 'providerId': route['providerId'],
        'model': readStr(route, 'model') || (acp ? 'default' : ''), 'modelGroup': id,
        'fastMode': acp ? false : route['fastMode'] ?? false };
      if (route['effort']) patch['effort'] = route['effort'];
      if (this.remote) patch['agentDeviceId'] = route['agentDeviceId'] ?? null;
      this.busy = false;
      await this.save('model', patch);
    } catch (error) { this.failure((error as Error).message); }
    finally { this.busy = false; }
  }

  private modelPatch(option: ComposerModelOption): Record<string, Object | null> {
    const model: Record<string, Object | null> = { 'agentKind': option.pickerHarness === 'claude-code' ? 'cc' : option.pickerHarness,
      'model': option.id, 'providerId': option.providerId, 'fastMode': option.pickerFast };
    if (this.remote) model['agentDeviceId'] = option.agentDeviceId || null;
    const effort = option.pickerEffort || option.defaultEffort;
    if (effort) model['effort'] = effort;
    return model;
  }

  private modelSelectionKey(value: Object): string {
    const model = recordOrEmpty(value);
    return JSON.stringify([model['agentKind'] ?? '', model['providerId'] ?? '', model['model'] ?? '',
      model['agentDeviceId'] ?? '', model['effort'] ?? '', model['fastMode'] === true]);
  }

  private async openPage(): Promise<void> {
    if (!this.current() || this.busy) return;
    this.busy = true;
    this.stop();
    const ports = new SettingsPorts();
    this.ports = ports;
    ports.device = this.device;
    ports.id = this.plugin;
    ports.approval = this.approval;
    ports.dark = this.mode === 0;
    ports.current = (): boolean => this.ports === ports && this.current();
    ports.listener.response = this.copy('ready');
    ports.invoke = (channel: string, args: Object[]) => this.invoke(channel, args);
    ports.notice = (value: string) => { if (ports.current()) this.statusText = value; };
    ports.failure = (value: string) => { if (ports.current()) this.failure(value); };
    ports.inject = (script: string) => {
      if (ports.current() && this.url) void this.controller.runJavaScript(script).catch(() => {});
    };
    ports.confirm = async (data: Record<string, Object>): Promise<boolean> => {
      return uiConfirm(this.getUIContext(), uiConfirmCopy(readStr(data, 'title'), readStr(data, 'body'),
        readStr(data, 'confirmText') || this.copy('approve'), readStr(data, 'cancelText') || this.copy('cancel'), data['danger'] === true));
    };
    ports.directory = (): Promise<string> => new Promise<string>((resolve) => {
      this.path = '';
      this.resolvePath = resolve;
      this.directoryOpen = true;
    });
    ports.browser = async (uri: string, name: string, code: string, expires: number): Promise<void> => {
      const accepted = await uiConfirm(this.getUIContext(), uiConfirmCopy(this.copy('connect'), name + (code ? '\n' + code : ''),
        this.copy('browser'), this.copy('cancel')));
      if (!accepted || !ports.current() || Date.now() >= expires) throw new Error('PLUGIN_SETTINGS_AUTHORIZATION_CANCELLED');
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.authorizing = true;
      const release = AppServices.instance.authorizationWindow.begin(expires);
      ports.releaseAuthorization = (): void => {
        release();
        if (this.ports === ports) this.authorizing = false;
      };
      await context.startAbility({ action: 'ohos.want.action.viewData', uri: uri });
    };
    this.origin = 'https://' + util.generateRandomUUID() + '.invalid/';
    const host = new SettingsHost(ports);
    this.host = host;
    this.bridge.send = (raw: string) => { if (ports.current()) void host.receive(raw); };
    try {
      const entry = await host.open();
      if (ports.current()) this.url = this.origin + entry;
    } catch (error) {
      if (ports.current()) { this.failure((error as Error).message); this.stop(); }
    } finally { this.busy = false; }
  }

  private bridgePermission(): string {
    const rule: Record<string, string> = { 'scheme': 'https', 'host': this.origin.slice(8, -1), 'port': '', 'path': '/' };
    const permission: Record<string, Record<string, string>[]> = { 'urlPermissionList': [rule] };
    const policy: Record<string, Object> = { 'javascriptProxyPermission': permission };
    return JSON.stringify(policy);
  }

  private intercept(request: WebResourceRequest): WebResourceResponse {
    const url = request.getRequestUrl().split(/[?#]/)[0];
    const file = this.current() && url.startsWith(this.origin) && (!request.isMainFrame() || url === this.url)
      ? this.host?.file(url.substring(this.origin.length)) : undefined;
    const response = new WebResourceResponse();
    response.setResponseCode(file ? 200 : 403);
    response.setReasonMessage(file ? 'OK' : 'Forbidden');
    response.setResponseMimeType(file?.mime ?? 'text/plain');
    response.setResponseEncoding('utf-8');
    response.setResponseHeader([{ headerKey: 'Content-Security-Policy', headerValue: file?.policy ?? "default-src 'none'" },
      { headerKey: 'Permissions-Policy', headerValue: 'camera=(), microphone=(), geolocation=(), clipboard-read=(), clipboard-write=()' },
      { headerKey: 'Cache-Control', headerValue: 'no-store' }, { headerKey: 'X-Content-Type-Options', headerValue: 'nosniff' }]);
    if (file?.bytes) response.setResponseData(file.bytes);
    else response.setResponseData(file?.body ?? '');
    response.setResponseIsReady(true);
    return response;
  }

  build() {
    Column({ space: 8 }) {
      if (this.busy) { LoadingProgress().height(32).width(32) }
      if (this.errorText) {
        Text(this.errorText).fontColor($r('app.color.danger'))
        if (this.retryAuthorization) { Text($r('app.string.v171_authorizationCheckHint')).fontColor($r('app.color.text_secondary')) }
        UiActionButton({ label: this.retryAuthorization ? $r('app.string.v171_voice_retry') : $r('app.string.v160_task_reload'),
          onAction: () => { void this.retryStep(); } })
      }
      if (this.statusText) { Text(this.statusText).fontColor($r('app.color.text_primary')) }
      if (this.directoryOpen) {
        TextInput({ text: this.path, placeholder: this.copy('path') }).onChange((value: string) => { this.path = value; })
        Row() {
          UiActionButton({ label: this.copy('cancel'), onAction: () => { this.resolvePath?.(''); this.directoryOpen = false; } })
          UiActionButton({ label: this.copy('approve'), onAction: () => { this.resolvePath?.(this.path); this.directoryOpen = false; } })
        }
      }
      if (this.url) {
        Web({ src: this.url, controller: this.controller, incognitoMode: true })
          .javaScriptAccess(true).geolocationAccess(false).fileAccess(false).blockNetwork(true).multiWindowAccess(false)
          .javaScriptProxy({ object: this.bridge, name: 'ReactNativeWebView', methodList: ['postMessage'], controller: this.controller, permission: this.bridgePermission() })
          .onLoadIntercept((event: OnLoadInterceptEvent): boolean => !this.current() || event.data.getRequestUrl() !== this.url)
          .onInterceptRequest((event: OnInterceptRequestEvent): WebResourceResponse => this.intercept(event.request))
          .onPermissionRequest((event: OnPermissionRequestEvent) => event.request.deny())
          .onShowFileSelector((event: OnShowFileSelectorEvent): boolean => { event.result.handleFileList([]); return true; })
          .onPageEnd(() => { void this.host?.start(); })
          .layoutWeight(1).width('100%')
      } else {
        Scroll(this.settingsScroller) {
          Column({ space: UI_SPACE_GROUP }) {
            if (this.original) {
              UiListGroup({ heading: '', headingHidden: true }) {
                UiListRow({ label: this.copy('original'), showChevron: true, rowEnabled: !this.busy,
                  onRowClick: () => { void this.openPage(); } })
              }
            }
            if (this.tasks && this.revision) {
              UiListGroup({ heading: this.copy('permission') }) {
                ForEach(this.modes, (mode: string) => {
                  UiListRow({ label: this.permissionLabel(mode), rowEnabled: !this.busy && !this.errorText,
                    checkedRow: this.permission === mode, onRowClick: () => { void this.save('permissionMode', mode); } })
                  GlassListDivider({ start: UI_SPACE_PAGE })
                }, (mode: string) => mode)
                UiListRow({ label: this.copy('defaults'), value: this.permissionLabel(this.defaultPermission),
                  checkedRow: !this.permission, onRowClick: () => { void this.save('permissionMode', null); } })
              }
              UiListGroup({ heading: this.copy('model') }) {
                UiListRow({ label: this.copy('model'), value: this.model || this.copy('defaults'), showChevron: true,
                  rowEnabled: !this.busy, onRowClick: () => { void this.chooseModel(); } })
                GlassListDivider({ start: UI_SPACE_PAGE })
                UiListRow({ label: this.copy('defaults'), checkedRow: !this.model,
                  onRowClick: () => { void this.save('model', null); } })
                if (this.choosing) {
                  Search({ value: this.query, placeholder: this.copy('search') }).onChange((value: string) => { this.query = value; })
                  ForEach(this.groups.filter((group: CompanionModelGroup) =>
                    group.name.toLowerCase().includes(this.query.toLowerCase())), (group: CompanionModelGroup) => {
                    GlassListDivider({ start: UI_SPACE_PAGE })
                    UiListRow({ label: this.copy('group') + ' · ' + group.name, rowEnabled: !this.busy,
                      checkedRow: this.modelGroup === group.id, onRowClick: () => { void this.selectGroup(group.id); } })
                  }, (group: CompanionModelGroup) => JSON.stringify(group))
                  ForEach(this.models.filter((row: ComposerModelOption) =>
                    (row.label + row.providerId + row.id).toLowerCase().includes(this.query.toLowerCase())), (row: ComposerModelOption) => {
                    GlassListDivider({ start: UI_SPACE_PAGE })
                    UiListRow({ label: row.label, detail: row.providerId + ' · ' + row.pickerHarness + (row.agentDeviceName ? ' · ' + row.agentDeviceName : ''),
                      rowEnabled: !this.busy, checkedRow: this.modelSelection === this.modelSelectionKey(this.modelPatch(row)),
                      onRowClick: () => { void this.save('model', this.modelPatch(row)); } })
                  }, (row: ComposerModelOption) => JSON.stringify(row))
                }
              }
            }
          }.width('100%').onSizeChange(() => this.sheetScroll?.measure())
        }.layoutWeight(1).width('100%').align(Alignment.TopStart)
          .attributeModifier(paneSheetScroll(this.sheetScroll, this.settingsScroller))
      }
    }.width('100%').height('100%').padding(16)
  }
}
