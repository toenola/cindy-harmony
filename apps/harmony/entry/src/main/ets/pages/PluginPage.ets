import { SettingsHeader } from '../components/common/SettingsHeader';
import { UiListGroup, UiListRow, UiCard } from '../components/common/UiList';
import { UiSegmented } from '../components/common/UiSegmented';
import { UiActionButton, UiActionKind } from '../components/common/UiActions';
import { UI_SPACE_PAGE, UI_SPACE_INLINE, UI_TOUCH_TARGET_MIN, UI_ICON_SIZE_COMPACT, UI_FONT_LIST_TITLE } from '../components/UiKit';
import { harmonyV12String } from '../core/HarmonyStrings';
import { PluginSettingsSheet } from '../components/PluginSettingsSheet';
import { uiSheetOptions, uiMenuOptions } from '../components/common/UiOverlay';
import { util } from '@kit.ArkTS';
import { router, SymbolGlyphModifier } from '@kit.ArkUI';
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
  @State private menuPlugin: string = '';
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
  private pluginMenu(row: PluginRow) {
    Menu() {
      MenuItemGroup() {
        if (row.enabled && !this.snapshot?.open) {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.gearshape')), content: $r('app.string.v160_task_plugin') })
            .enabled(!this.busy && !this.snapshot?.busy)
            .onClick(() => { this.settingsRow = row; this.settingsOpen = true; })
        }
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier(row.enabled ? $r('sys.symbol.xmark') : $r('sys.symbol.play')),
          content: row.enabled ? $r('app.string.v160_plugin_disable') : $r('app.string.v160_plugin_enable') })
          .onClick(() => { void this.run(row.enabled ? 'disable' : 'enable', row.id); })
      }
      if (row.ui) {
        MenuItemGroup() {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.checkmark')), content: $r('app.string.acct_permit') })
            .onClick(() => { void this.run('approve', row.id); })
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.clock')), content: $r('app.string.acct_later') })
            .onClick(() => { void this.run('defer', row.id); })
        }
      }
      if (!row.builtin) {
        MenuItemGroup() {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash')), content: $r('app.string.acct_plugins_management_uninstall') })
            .contentFontColor($r('app.color.danger')).onClick(() => { void this.run('remove', row.id); })
        }
      }
    }
  }

  @Builder
  private installedList() {
    if (!this.snapshot!.rows.length) {
      Text($r('app.string.acct_session_common_pluginsEmpty')).fontColor($r('app.color.text_secondary'))
    } else {
      UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
        ForEach(this.snapshot!.rows, (row: PluginRow, index: number) => {
          if (index > 0) { Divider().color($r('app.color.border')).margin({ left: UI_SPACE_PAGE }) }
          Row() {
            UiListRow({ label: row.name, value: row.version }).layoutWeight(1)
            SymbolGlyph($r('sys.symbol.ellipsis_circle')).fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_secondary')])
          }.width('100%').padding({ right: UI_SPACE_PAGE }).accessibilityGroup(true)
            .accessibilityText(row.name + ' · ' + row.version)
            .onClick(() => { this.menuPlugin = row.id; })
            .bindMenu(this.menuPlugin === row.id, this.pluginMenu(row), uiMenuOptions(() => { this.menuPlugin = ''; }, Placement.BottomRight))
        }, (row: PluginRow, index: number): string => JSON.stringify([row, index]))
      }
    }
  }

  @Builder
  private catalog() {
    if (this.detail) {
      Text(this.detail).fontColor($r('app.color.text_primary'))
      if (this.installLabel) { UiActionButton({ label: this.installLabel, kind: UiActionKind.Primary, onAction: () => { void this.run('install'); } }) }
      UiActionButton({ label: $r('app.string.acct_common_skillhub_detail_back_market'), onAction: () => { this.detail = ''; } })
    } else {
      Row({ space: UI_SPACE_INLINE }) {
        Select(TITLES.map((v: string): SelectOption => ({ value: harmonyV12String(getContext(this), v) }))).selected(this.filter).value(harmonyV12String(getContext(this), TITLES[this.filter]))
          .onSelect((i: number) => { if (i !== this.filter) { this.filter = i; void this.run('search'); } })
        TextInput({ text: this.query, placeholder: $r('app.string.acct_plugins_search') }).layoutWeight(1).maxLength(100)
          .onChange((v: string) => { this.query = v; this.cursor = ''; })
          .onSubmit(() => { void this.run('search'); })
        UiActionButton({ label: $r('app.string.acct_devices_list_menu_search'), onAction: () => { void this.run('search'); } })
      }
      if (this.items.length) {
        UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
          ForEach(this.items, (item: MarketItem, index: number) => {
            if (index > 0) { Divider().color($r('app.color.border')).margin({ left: UI_SPACE_PAGE }) }
            UiListRow({ label: item.name, detail: item.version, value: item.installState === 'conflict' ? harmonyV12String(getContext(this), 'v160_plugin_conflict') : item.sourceType !== 'server' && !item.sourceIdentity ?
            harmonyV12String(getContext(this), 'v160_plugin_unverified') : item.installState === 'update-available' ? harmonyV12String(getContext(this), 'v160_plugin_available') : item.installState === 'installed' ? harmonyV12String(getContext(this), 'v160_plugin_installed') : harmonyV12String(getContext(this), 'v160_plugin_details'),
              showChevron: true, onRowClick: () => { void this.run('select', '', item); } })
          }, (item: MarketItem, index: number): string => JSON.stringify([item, index]))
        }
      }
      if (this.cursor) { UiActionButton({ label: $r('app.string.acct_plugins_market_loadMore'), onAction: () => { void this.run('more'); } }) }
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
    Column() {
      SettingsHeader({ heading: $r('app.string.acct_plugins'), goBack: () => router.back() })
      Scroll() {
        Column({ space: UI_SPACE_PAGE }) {
          UiCard({ outlined: true, inset: UI_SPACE_INLINE }) {
            Row({ space: UI_SPACE_INLINE }) {
              Text($r('app.string.sys_computer')).fontSize(UI_FONT_LIST_TITLE).layoutWeight(1).fontColor($r('app.color.text_primary'))
              Select(this.devices.map((row: ManagedDevice): SelectOption => ({ value: row.name + (row.online ? '' : harmonyV12String(getContext(this), 'v160_plugin_suffix')) })))
            .selected(this.devices.findIndex((row: ManagedDevice): boolean => row.deviceId === this.host))
            .value(this.devices.find((row: ManagedDevice): boolean => row.deviceId === this.host)?.name || harmonyV12String(getContext(this), 'v160_plugin_select'))
            .enabled(!this.busy && !this.snapshot?.open).onSelect((i: number) => {
              const row = this.devices[i];
              if (row && row.deviceId !== this.host) void this.chooseHost(row);
            })
                .constraintSize({ maxWidth: '65%' })
            }.width('100%').padding({ left: UI_SPACE_INLINE })
          }
          if (this.busy || this.snapshot?.busy) { LoadingProgress().width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN) }
          if (this.error) { Text(this.error).fontColor($r('app.color.danger')) }
          if (!this.devices.length && !this.busy) {
            Text($r('app.string.acct_no_host'))
            UiActionButton({ label: $r('app.string.acct_mcpApps_retry'), onAction: () => { void this.loadDirectory(); } })
          }
          if (this.snapshot) {
            if (this.snapshot.error) { Text(harmonyV12String(getContext(this), 'v160_plugin_host_error') + this.snapshot.error) }
            if (this.snapshot.outcome !== 'idle') { Text(harmonyV12String(getContext(this), PHASE[this.snapshot.outcome])) }
            if (this.snapshot.open) {
              if (this.snapshot.consent) {
                Text(this.snapshot.message).fontColor($r('app.color.text_primary'))
                Row({ space: UI_SPACE_INLINE }) {
                  UiActionButton({ label: $r('app.string.acct_interaction_permission_deny'), onAction: () => { void this.run('no', this.snapshot!.consent); } })
                  UiActionButton({ label: $r('app.string.acct_common_providerShare_manage_reshare_approve'), kind: UiActionKind.Primary, onAction: () => { void this.run('yes', this.snapshot!.consent); } })
                }
              }
              UiActionButton({ label: $r('app.string.acct_status'), onAction: () => { void this.run('query'); } })
              if (this.snapshot.cancel) { UiActionButton({ label: $r('app.string.acct_common_settings_providers_llamacpp_cancel'), onAction: () => { void this.run('cancel'); } }) }
            } else if (this.snapshot.capability === 'supported') {
              UiSegmented({ labels: [$r('app.string.acct_plugins_installed'), $r('app.string.acct_common_skillhub_unifiedDetail_market')],
                selectedIndex: this.market ? 1 : 0, onSelectionChange: (index: number) => {
                  if (index === 0) { this.market = false; void this.run('refresh'); }
                  else void this.run('search');
                } }).width('100%')
              if (this.market) { this.catalog() } else { this.installedList() }
            } else {
              Text(this.snapshot.capability === 'unsupported' ? harmonyV12String(getContext(this), 'v160_plugin_upgrade') : harmonyV12String(getContext(this), 'v160_plugin_load'))
              UiActionButton({ label: $r('app.string.acct_devices_management_liveStatus_refreshShort'), onAction: () => { void this.run('refresh'); } })
            }
          }
        }.enabled(!this.busy && !this.snapshot?.busy).padding(UI_SPACE_PAGE).width('100%').alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).width('100%').align(Alignment.Top)
    }.width('100%').height('100%').bindSheet($$this.settingsOpen, this.settingsBody(), uiSheetOptions($r('app.string.v160_task_plugin'),
      () => { this.settingsOpen = false; this.settingsRow = undefined; }, SheetSize.LARGE))
  }
}
