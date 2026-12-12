import { harmonyV12String } from '../core/HarmonyStrings';
import { PluginSettingsSheet } from '../components/PluginSettingsSheet';
import { uiSheetOptions } from '../components/common/UiOverlay';
import { util } from '@kit.ArkTS';
import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { uiConfirm, uiConfirmCopy } from '../components/common/UiOverlay';
import { Directory, ManagedDevice } from '../core/management/Directory';
import { computer, pluginSession, PluginSession, PluginState, MarketItem, PluginRow } from '../core/management/portable';

const SCOPES: string[] = ['all', 'official', 'community', 'organization', 'custom'];
const TITLES: string[] = ['v160_plugin_all', 'v160_plugin_official', 'v160_plugin_community', 'v160_plugin_organization', 'v160_plugin_custom'];
const PHASE: Record<string, string> = { 'unknown': 'v160_plugin_unknown', 'running': 'v160_plugin_running',
  'confirmation': 'v160_plugin_confirmation', 'failed': 'v160_plugin_failed', 'succeeded': 'v160_plugin_success', 'cancelled': 'v160_plugin_cancelled' };

@Entry
@Component
struct PluginPage {
  @State private devices: ManagedDevice[] = [];
  @State private host: string = '';
  @State private busy: boolean = false;
  @State private error: string = '';
  @State private snapshot: PluginState | null = null;
  @State private market: boolean = false;
  @State private items: MarketItem[] = [];
  @State private cursor: string = '';
  @State private query: string = '';
  @State private filter: number = 0;
  @State private detail: string = '';
  @State private installLabel: string = '';
  @State private settingsOpen: boolean = false;
  @State private settingsRow: PluginRow | undefined = undefined;
  private directory: Directory = new Directory();
  private session?: PluginSession;
  private active: boolean = false;
  private ownerOff?: () => void;

  aboutToAppear(): void {
    this.active = true;
    this.ownerOff = Directory.observe(() => this.refreshOwner());
    void this.loadDirectory();
  }

  onPageShow(): void { this.refreshOwner(); }

  private refreshOwner(): void {
    if (!this.active || this.directory.current()) return;
    if (!this.directory.sameAccount()) { router.back(); return; }
    const host = this.host;
    this.session?.leave();
    this.session = undefined;
    this.directory = new Directory();
    this.settingsOpen = false;
    this.settingsRow = undefined;
    this.host = '';
    this.devices = [];
    this.snapshot = null;
    this.items = [];
    this.detail = '';
    this.market = false;
    void this.loadDirectory(host);
  }

  aboutToDisappear(): void {
    this.active = false;
    this.ownerOff?.();
    this.session?.leave();
  }

  private async loadDirectory(host: string = ''): Promise<void> {
    const directory = this.directory;
    this.busy = true;
    this.error = '';
    try {
      this.devices = (await directory.list()).filter((row: ManagedDevice): boolean => computer(row));
      const id = host || (router.getParams() as Record<string, string>)?.['deviceId'];
      const row = this.devices.find((item: ManagedDevice): boolean => item.deviceId === id);
      if (row && this.active) await this.chooseHost(row);
    } catch (_) { if (directory.current()) this.error = harmonyV12String(getContext(this), 'v160_plugin_directory'); }
    finally { if (directory.current()) this.busy = false; }
  }

  private async chooseHost(row: ManagedDevice): Promise<void> {
    if (!row.online || !row.remoteControlEnabled) {
      this.error = row.online ? harmonyV12String(getContext(this), 'v160_plugin_denied') : harmonyV12String(getContext(this), 'v160_plugin_offline');
      return;
    }
    this.session?.leave();
    this.host = row.deviceId;
    this.market = false;
    this.items = [];
    this.detail = '';
    this.snapshot = null;
    const directory = this.directory;
    this.session = pluginSession(row.deviceId, directory.invoke,
      () => this.active && directory.current() && this.host === row.deviceId,
      () => util.generateRandomUUID(), () => this.changed(), (key: string, count?: string): string =>
        count === undefined ? harmonyV12String(getContext(this), 'v160_plugin_' + key) :
          harmonyV12String(getContext(this), 'v160_plugin_' + key, count));
    this.changed();
    if (!this.session.state().open) await this.run('refresh');
  }

  private changed(): void {
    if (!this.active || !this.session || !this.directory.current()) return;
    const prior = this.snapshot?.outcome;
    this.snapshot = this.session.state();
    if (this.snapshot.outcome === 'succeeded' && prior !== 'succeeded') {
      AppServices.instance.pluginEngines.invalidate(this.host);
      this.detail = '';
      this.market = false;
    }
  }

  private async run(kind: string, id: string = '', row?: MarketItem): Promise<void> {
    const session = this.session;
    if (!session || !this.active) return;
    this.busy = true;
    this.error = '';
    try {
      if (kind === 'refresh') await session.refresh();
      else if (kind === 'search' || kind === 'more') {
        this.detail = '';
        this.market = true;
        if (kind === 'search') { this.cursor = ''; this.items = []; }
        const page = await session.catalog(SCOPES[this.filter], this.query, this.cursor);
        if (session !== this.session) return;
        this.cursor = page.cursor;
        this.items = this.items.concat(page.items);
        if (page.error) this.error = harmonyV12String(getContext(this), 'v160_plugin_partial');
      } else if (row) {
        const detail = await session.select(row);
        if (session !== this.session) return;
        this.detail = detail;
        this.installLabel = row.installState === 'update-available' ? harmonyV12String(getContext(this), 'v160_plugin_update') : row.installState === 'not-installed' ? harmonyV12String(getContext(this), 'v160_plugin_install') : '';
      } else if (kind === 'install') await session.install();
      else {
        if (kind === 'remove' && !await uiConfirm(this.getUIContext(), uiConfirmCopy(harmonyV12String(getContext(this), 'v160_plugin_remove'),
          harmonyV12String(getContext(this), 'v160_plugin_confirm', id), harmonyV12String(getContext(this), 'v160_plugin_uninstall'), harmonyV12String(getContext(this), 'v160_plugin_cancel')))) return;
        if (kind === 'yes' && id.includes('"runningEngineTurnCount"') &&
          !await uiConfirm(this.getUIContext(), uiConfirmCopy(harmonyV12String(getContext(this), 'v160_plugin_interrupt'),
            harmonyV12String(getContext(this), 'v160_plugin_warning'), harmonyV12String(getContext(this), 'v160_plugin_continue'), harmonyV12String(getContext(this), 'v160_plugin_cancel')))) return;
        if (session === this.session) await session.act(kind, id);
      }
    } catch (e) {
      if (session === this.session) this.error = (e as Error).message.includes('CHANGED') ? harmonyV12String(getContext(this), 'v160_plugin_changed') : harmonyV12String(getContext(this), 'v160_plugin_error');
    } finally {
      if (session === this.session) {
        this.busy = false;
        this.changed();
      }
    }
  }

  @Builder
  private installedList() {
    if (!this.snapshot!.rows.length) { Text($r('app.string.acct_session_common_pluginsEmpty')) }
    ForEach(this.snapshot!.rows, (row: PluginRow) => {
      Column({ space: 10 }) {
        Text(row.name + ' · ' + row.version).fontWeight(FontWeight.Medium)
        Row({ space: 8 }) {
          Button(row.enabled ? harmonyV12String(getContext(this), 'v160_plugin_disable') : harmonyV12String(getContext(this), 'v160_plugin_enable')).onClick(() => { void this.run(row.enabled ? 'disable' : 'enable', row.id); })
          if (!row.builtin) { Button($r('app.string.acct_plugins_management_uninstall')).onClick(() => { void this.run('remove', row.id); }) }
        }
        if (row.enabled && !this.snapshot?.open) {
          Button($r('app.string.v160_task_plugin')).enabled(!this.busy && !this.snapshot?.busy)
            .onClick(() => { this.settingsRow = row; this.settingsOpen = true; })
        }
        if (row.ui) {
          Row({ space: 8 }) {
            Button($r('app.string.acct_permit')).onClick(() => { void this.run('approve', row.id); })
            Button($r('app.string.acct_later')).onClick(() => { void this.run('defer', row.id); })
          }
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor($r('app.color.bg_card')).borderRadius(16)
    }, (row: PluginRow): string => JSON.stringify(row))
  }

  @Builder
  private catalog() {
    if (this.detail) {
      Text(this.detail).lineHeight(24)
      if (this.installLabel) { Button(this.installLabel).onClick(() => { void this.run('install'); }) }
      Button($r('app.string.acct_common_skillhub_detail_back_market')).onClick(() => { this.detail = ''; })
    } else {
      Row({ space: 8 }) {
        Select(TITLES.map((v: string): SelectOption => ({ value: harmonyV12String(getContext(this), v) }))).selected(this.filter).value(harmonyV12String(getContext(this), TITLES[this.filter]))
          .onSelect((i: number) => { if (i !== this.filter) { this.filter = i; void this.run('search'); } })
        TextInput({ text: this.query, placeholder: $r('app.string.acct_plugins_search') }).layoutWeight(1).maxLength(100)
          .onChange((v: string) => { this.query = v; this.cursor = ''; })
          .onSubmit(() => { void this.run('search'); })
        Button($r('app.string.acct_devices_list_menu_search')).onClick(() => { void this.run('search'); })
      }
      ForEach(this.items, (item: MarketItem) => {
        Column({ space: 6 }) {
          Text(item.name + ' · ' + item.version).fontWeight(FontWeight.Medium)
          Text(item.installState === 'conflict' ? harmonyV12String(getContext(this), 'v160_plugin_conflict') : item.sourceType !== 'server' && !item.sourceIdentity ?
            harmonyV12String(getContext(this), 'v160_plugin_unverified') : item.installState === 'update-available' ? harmonyV12String(getContext(this), 'v160_plugin_available') : item.installState === 'installed' ? harmonyV12String(getContext(this), 'v160_plugin_installed') : harmonyV12String(getContext(this), 'v160_plugin_details'))
        }.padding(16).width('100%').alignItems(HorizontalAlign.Start).backgroundColor($r('app.color.bg_card')).borderRadius(16)
          .onClick(() => { void this.run('select', '', item); })
      }, (item: MarketItem): string => JSON.stringify(item))
      if (this.cursor) { Button($r('app.string.acct_plugins_market_loadMore')).onClick(() => { void this.run('more'); }) }
      else if (!this.items.length && !this.busy) { Text($r('app.string.acct_no_plugins')) }
    }
  }

  @Builder
  settingsBody() {
    if (this.settingsRow) {
      PluginSettingsSheet({ device: this.host, plugin: this.settingsRow.id, approval: this.settingsRow.approval,
        approved: this.settingsRow.approved, settingsPage: this.settingsRow.settingsPage,
        valid: () => this.active && this.directory.current() && this.settingsOpen && !this.snapshot?.open
          && !!this.snapshot?.rows.some((row: PluginRow) => row.id === this.settingsRow?.id && row.enabled
            && row.approval === this.settingsRow?.approval) })
    }
  }

  build() {
    Navigation() {
      Scroll() {
        Column({ space: 14 }) {
          Select(this.devices.map((row: ManagedDevice): SelectOption => ({ value: row.name + (row.online ? '' : harmonyV12String(getContext(this), 'v160_plugin_suffix')) })))
            .selected(this.devices.findIndex((row: ManagedDevice): boolean => row.deviceId === this.host))
            .value(this.devices.find((row: ManagedDevice): boolean => row.deviceId === this.host)?.name || harmonyV12String(getContext(this), 'v160_plugin_select'))
            .enabled(!this.busy && !this.snapshot?.open).onSelect((i: number) => {
              const row = this.devices[i];
              if (row && row.deviceId !== this.host) void this.chooseHost(row);
            })
          if (this.busy || this.snapshot?.busy) { LoadingProgress().width(32).height(32) }
          if (this.error) { Text(this.error).fontColor($r('app.color.danger')) }
          if (!this.devices.length && !this.busy) {
            Text($r('app.string.acct_no_host'))
            Button($r('app.string.acct_mcpApps_retry')).onClick(() => { void this.loadDirectory(); })
          }
          if (this.snapshot) {
            if (this.snapshot.error) { Text(harmonyV12String(getContext(this), 'v160_plugin_host_error') + this.snapshot.error) }
            if (this.snapshot.outcome !== 'idle') { Text(harmonyV12String(getContext(this), PHASE[this.snapshot.outcome])) }
            if (this.snapshot.open) {
              if (this.snapshot.consent) {
                Text(this.snapshot.message).lineHeight(24)
                Row({ space: 10 }) {
                  Button($r('app.string.acct_interaction_permission_deny')).onClick(() => { void this.run('no', this.snapshot!.consent); })
                  Button($r('app.string.acct_common_providerShare_manage_reshare_approve')).onClick(() => { void this.run('yes', this.snapshot!.consent); })
                }
              }
              Button($r('app.string.acct_status')).onClick(() => { void this.run('query'); })
              if (this.snapshot.cancel) { Button($r('app.string.acct_common_settings_providers_llamacpp_cancel')).onClick(() => { void this.run('cancel'); }) }
            } else if (this.snapshot.capability === 'supported') {
              Row({ space: 8 }) {
                Button($r('app.string.acct_plugins_installed')).onClick(() => { this.market = false; void this.run('refresh'); })
                Button($r('app.string.acct_common_skillhub_unifiedDetail_market')).onClick(() => { void this.run('search'); })
              }
              if (this.market) { this.catalog() } else { this.installedList() }
            } else {
              Text(this.snapshot.capability === 'unsupported' ? harmonyV12String(getContext(this), 'v160_plugin_upgrade') : harmonyV12String(getContext(this), 'v160_plugin_load'))
              Button($r('app.string.acct_devices_management_liveStatus_refreshShort')).onClick(() => { void this.run('refresh'); })
            }
          }
        }.enabled(!this.busy && !this.snapshot?.busy).padding(16).width('100%').alignItems(HorizontalAlign.Start)
      }.height('100%').width('100%')
    }.bindSheet($$this.settingsOpen, this.settingsBody(), uiSheetOptions($r('app.string.v160_task_plugin'),
      () => { this.settingsOpen = false; this.settingsRow = undefined; }, SheetSize.LARGE))
    .title($r('app.string.acct_plugins')).titleMode(NavigationTitleMode.Mini).mode(NavigationMode.Stack)
  }
}
