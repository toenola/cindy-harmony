import { ChatPluginSheet } from '../chat/ChatPluginSheet';
import { SharePlugin } from '../../core/chat/groupCards';
import { PaneSheetScrollConnection } from '../common/PaneSheetScroll';
import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from '../common/UiWindowPaneSheet';
import { intl } from '@kit.LocalizationKit';
import { AppConfig } from '../../AppConfig';
import { pluginCapabilities } from '../../core/plugin-view/settings';
import { readTaskDetail } from '../../core/tasks/TaskDetails';
import { AppServices } from '../../core/AppServices';
import { harmonyV12String, localDateLabel } from '../../core/HarmonyStrings';
import { Directory } from '../../core/management/Directory';
import { PluginMarketQuery } from '../../core/management/PluginMarketCache';
import { countedLabel, marketCategory, marketFilter, marketFilterLabel, MarketItemState, marketItemsInCategory, marketItemState,
  marketShowsCategories, pluginGrid, PLUGIN_SCOPES, publishedDaysAgo } from '../../core/management/PluginMarketView';
import { PluginHostView, PluginWorkspace } from '../../core/management/PluginWorkspace';
import { MarketCounts, MarketItem, MarketPage, pluginMarketCategories, PluginDetail, pluginMarketFilterCount,
  pluginMarketIconUri, pluginMarketOrigin, PluginRow } from '../../core/management/portable';
import { UI_FONT_ACTION_SMALL, UI_FONT_BODY, UI_FONT_SECONDARY, UI_RADIUS_PILL, UI_SPACE_GROUP, UI_SPACE_INLINE,
  UI_SPACE_PAGE, UI_SPACE_SECTION, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { PluginSettingsSheet } from '../PluginSettingsSheet';
import { SettingsHeader } from '../common/SettingsHeader';
import { UiActionButton, UiIconButton } from '../common/UiActions';
import { uiConfirm, uiConfirmCopy } from '../common/UiOverlay';
import { surfaceSelectionFill } from '../common/UiSurfaceModifiers';
import { PluginCard, PluginCardFace } from './PluginCard';
import { PluginDetailView } from './PluginDetailView';
import { PluginInstalledCards } from './PluginInstalledCards';
import { PluginOperationCards } from './PluginOperationCards';
import { PluginComputerToolbar } from './PluginComputerToolbar';

const SEARCH_DEBOUNCE_MS = 300;
const CLASSICAL_SUFFIX = '-x-lzh';

@Component
export struct PluginMarketPanel {
  @Prop @Watch('onPaneVisible') paneVisible: boolean = false;
  @Prop backHidden: boolean = false;
  initialDeviceId: string = '';
  onClose: () => void = () => {};
  registerBack: (handler: () => boolean) => void = () => {};
  @StorageProp('cindySystemFontSizeScale') fontScale: number = 1;
  @State private hosts: PluginHostView[] = [];
  @State private host: string = '';
  @State private marketDevice: string = '';
  @State private busy: boolean = false;
  @State private searching: boolean = false;
  @State private refreshing: boolean = false;
  @State private error: string = '';
  @State private directoryFailed: boolean = false;
  @State private directoryShown: boolean = false;
  @State private counts: MarketCounts | null = null;
  @State private market: boolean = false;
  @State private loaded: boolean = false;
  @State private items: MarketItem[] = [];
  @State private cursor: string = '';
  @State private query: string = '';
  @State private filterIndex: number = 0;
  @State private category: string = 'all';
  @State private target: MarketItem | null = null;
  @State private shareOpen: boolean = false;

  @Builder
  private shareSheet() {
    if (this.detail) {
      ChatPluginSheet({ target: this.shareTarget(this.detail.item), close: (): void => { this.shareOpen = false; } })
    }
  }

  private shareTarget(item: MarketItem): SharePlugin {
    return { pluginId: item.pluginId, name: item.name, description: item.description ?? '', scope: item.scope };
  }

  @State private detail: PluginDetail | null = null;
  @State private detailKey: string = '';
  @State private detailLoading: boolean = false;
  @State private detailFailed: boolean = false;
  @State private reconnect: string = '';
  @State private settingsOpen: boolean = false;
  @State private settingsRow: PluginRow | undefined = undefined;
  @State private settingsDevice: string = '';
  @State private paneExtent: number = 0;
  private workspace?: PluginWorkspace;
  private marketChoice: string = '';
  private marketPinned: string = '';
  private searchTicket: number = 0;
  private detailTicket: number = 0;
  private refreshTicket: number = 0;
  private ownerTicket: number = 0;
  private searchTimer: number = -1;
  private ownerOff?: () => void;
  private workspaceOff?: () => void;

  aboutToAppear(): void {
    this.host = this.initialDeviceId;
    this.registerBack(() => this.goBack());
    this.ownerOff = Directory.observe(() => { void this.syncOwner(); });
    this.onPaneVisible();
  }

  aboutToDisappear(): void { this.ownerOff?.(); this.detach(); }

  private onPaneVisible(): void {
    if (this.paneVisible) void this.syncOwner();
    else this.detach();
  }

  private detach(): void {
    this.workspaceOff?.();
    this.workspaceOff = undefined;
    this.ownerTicket += 1;
    this.refreshTicket += 1;
    this.searchTicket += 1;
    this.detailTicket += 1;
    clearTimeout(this.searchTimer);
    this.busy = false;
    this.refreshing = false;
    this.searching = false;
    this.detailLoading = false;
  }

  private changeWorkspace(workspace: PluginWorkspace | undefined): void {
    this.detach();
    this.workspace = workspace;
    this.host = this.initialDeviceId;
    this.marketChoice = '';
    this.marketPinned = '';
    this.marketDevice = '';
    this.closeDetail();
    this.settingsOpen = false;
    this.settingsRow = undefined;
    this.applyMarket(undefined);
    this.syncWorkspace('');
  }

  private async syncOwner(): Promise<void> {
    if (!this.paneVisible || (this.workspaceOff && this.workspace?.current())) return;
    if (this.workspace && !this.workspace.current()) this.changeWorkspace(undefined);
    const ticket = ++this.ownerTicket;
    const workspace = await AppServices.instance.pluginWorkspace();
    if (ticket !== this.ownerTicket || !this.paneVisible) return;
    if (this.workspace !== workspace) this.changeWorkspace(workspace);
    if (!this.workspaceOff && workspace) {
      this.workspaceOff = workspace.watch((changedOn: string, expiredOn: string): void => this.syncWorkspace(changedOn, expiredOn),
        (key: string, count?: string): string => count === undefined ? this.copy('v160_plugin_' + key) : this.copy('v160_plugin_' + key, count));
      this.syncWorkspace('');
      void this.reload(false);
      if (this.target) void this.openItem(this.target);
    } else if (!workspace) {
      this.syncWorkspace('');
      this.directoryFailed = true;
    }
  }

  private syncWorkspace(changedOn: string, expiredOn: string = ''): void {
    const previous = this.marketDevice;
    const wasLive = this.marketHost()?.live === true;
    this.hosts = this.workspace?.views() ?? [];
    this.directoryShown = this.workspace?.hasDirectory() === true;
    this.directoryFailed = this.workspace?.directoryFailed === true;
    this.refreshing = this.workspace?.reading() === true;
    this.marketDevice = this.workspace?.marketTarget(this.host, this.marketChoice, this.marketPinned) ?? '';
    if (this.marketChoice && this.marketChoice !== this.marketDevice) this.marketChoice = '';
    if (this.market && !this.host && !this.marketChoice && this.marketDevice) this.marketPinned = this.marketDevice;
    this.counts = this.workspace?.market.count(this.marketQuery()) ?? null;
    if (this.target && (previous !== this.marketDevice || changedOn === this.marketDevice)) {
      this.closeDetail();
    }
    if (changedOn && changedOn === this.marketDevice) {
      this.market = false;
      this.marketChoice = '';
      this.marketPinned = '';
      this.showCachedMarket();
    } else if (this.market && expiredOn && expiredOn === this.marketDevice) {
      if (this.target) void this.openItem(this.target);
      else void this.search(false);
    } else if (this.market && previous !== this.marketDevice && !this.busy) {
      void this.search(false);
    } else if (this.market && !wasLive && this.marketHost()?.live && !this.searching && !this.busy) {
      void this.search(false);
    }
  }

  private copy(name: string, ...args: string[]): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private goBack(): boolean {
    if (!this.target) return false;
    this.closeDetail();
    return true;
  }

  private closeDetail(): void {
    this.detailTicket += 1;
    this.target = null;
    this.detail = null;
    this.detailKey = '';
    this.detailLoading = false;
    this.detailFailed = false;
    this.error = '';
  }

  private installedHosts(): PluginHostView[] {
    return this.host ? this.hosts.filter((entry: PluginHostView): boolean => entry.device.deviceId === this.host) : this.hosts;
  }

  private marketHost(): PluginHostView | undefined {
    return this.hosts.find((entry: PluginHostView): boolean => entry.device.deviceId === this.marketDevice);
  }

  private installedCount(): number | undefined {
    let count = 0;
    let hasRows = false;
    for (const entry of this.installedHosts()) {
      if (entry.rows !== undefined) {
        hasRows = true;
        count += entry.rows.length;
      }
    }
    return hasRows ? count : undefined;
  }

  private installedNotice(): string {
    const entries = this.installedHosts();
    if (entries.length === 1 && entries[0].issue && !this.directoryFailed) return this.copy(entries[0].issue);
    if (!this.directoryFailed && !entries.some((entry: PluginHostView): boolean => !!entry.issue)) return '';
    if (!this.directoryShown) return this.copy('v160_plugin_directory');
    return this.copy(this.installedCount() === undefined ? 'v167_plug_list_failed' : 'v167_plug_list_unavailable');
  }

  private async reload(force: boolean): Promise<void> {
    const workspace = this.workspace;
    if (!workspace) return;
    const ticket = ++this.refreshTicket;
    this.busy = true;
    this.error = '';
    try {
      await workspace.loadDirectory();
      if (workspace !== this.workspace || ticket !== this.refreshTicket || !workspace.current()) return;
      if (this.host && !this.directoryFailed && this.installedHosts().length === 0) this.host = '';
      this.syncWorkspace('');
      if (this.market && this.marketDevice) await this.search(false, force);
      else await this.readInstalled(force);
    } finally { if (ticket === this.refreshTicket) this.busy = false; }
  }

  private async readInstalled(force: boolean): Promise<void> {
    const devices = this.host ? [this.host] : this.installedHosts().map((entry: PluginHostView): string => entry.device.deviceId);
    await this.workspace?.refresh(devices, force, true, !this.host);
  }

  private chooseComputer(index: number): void {
    const offset = this.hosts.length > 1 ? 1 : 0;
    const device = this.hosts[index - offset]?.device.deviceId ?? '';
    if (device === this.host) return;
    this.host = device;
    this.marketChoice = '';
    this.marketPinned = '';
    this.settingsOpen = false;
    this.closeDetail();
    const previous = this.marketDevice;
    this.syncWorkspace('');
    if (!this.market) void this.readInstalled(false);
    else if (previous === this.marketDevice && this.marketDevice) void this.search(false);
  }

  private chooseMarketComputer(index: number): void {
    const device = this.hosts[index]?.device.deviceId;
    if (!device) return;
    this.marketChoice = device;
    this.workspace?.prefer(device);
    this.syncWorkspace('');
  }

  private activeFilter(): string { return marketFilter(this.filterIndex, this.query); }

  private shownCategory(): string { return marketCategory(this.activeFilter(), this.category); }

  private shownItems(): MarketItem[] { return marketItemsInCategory(this.items, this.shownCategory()); }

  private marketQuery(): PluginMarketQuery {
    return new PluginMarketQuery(this.marketDevice, this.activeFilter(), this.query.trim(), this.shownCategory());
  }

  private applyMarket(page: MarketPage | undefined): void {
    this.items = page?.items ?? [];
    this.cursor = page?.cursor ?? '';
    this.loaded = page !== undefined;
  }

  private showCachedMarket(): void {
    const query = this.marketQuery();
    this.applyMarket(this.workspace?.market.list(query));
    this.counts = this.workspace?.market.count(query) ?? null;
  }

  private async search(more: boolean, force: boolean = false): Promise<void> {
    const workspace = this.workspace;
    if (!workspace || !this.marketDevice) return;
    clearTimeout(this.searchTimer);
    const ticket = ++this.searchTicket;
    const query = this.marketQuery();
    const current = (): boolean => this.workspace === workspace && workspace.current() && ticket === this.searchTicket;
    this.error = '';
    this.showCachedMarket();
    this.searching = true;
    try {
      await workspace.refresh([query.deviceId], force, true);
      if (!current()) return;
      const counts = workspace.counts(query, force).then((): void => {
        if (current()) this.counts = workspace.market.count(query);
      }).catch((): void => {});
      const page = await workspace.catalog(query, more, force);
      if (current()) {
        this.applyMarket(page);
        if (page?.error) this.error = this.copy('v160_plugin_partial');
      }
      await counts;
    } catch (_) { if (current()) this.error = this.copy('v160_plugin_error'); }
    finally { if (current()) this.searching = false; }
  }

  private queueSearch(value: string): void {
    if (value === this.query) return;
    this.query = value;
    this.searchTicket += 1;
    this.searching = true;
    this.error = '';
    this.showCachedMarket();
    clearTimeout(this.searchTimer);
    this.searchTimer = setTimeout(() => { void this.search(false); }, SEARCH_DEBOUNCE_MS);
  }

  private chooseCategory(category: string): void {
    if (category === this.category) return;
    this.category = category;
    if (!this.searching && this.cursor && !this.shownItems().length) void this.search(true);
  }

  private chooseTab(index: number): void {
    this.error = '';
    this.market = index === 1;
    if (this.market) {
      const previous = this.marketDevice;
      this.syncWorkspace('');
      if (previous === this.marketDevice && this.marketDevice) void this.search(false);
    } else {
      this.marketChoice = '';
      this.marketPinned = '';
      this.searchTicket += 1;
      this.searching = false;
      clearTimeout(this.searchTimer);
      void this.readInstalled(false);
    }
  }

  private async openItem(item: MarketItem): Promise<void> {
    const workspace = this.workspace;
    if (!workspace) return;
    const query = this.marketQuery();
    const key = query.detailKey(item);
    this.reconnect = '';
    this.target = item;
    this.detailKey = key;
    this.detail = workspace.market.detail(key) ?? null;
    this.error = '';
    this.detailFailed = false;
    this.detailLoading = true;
    const ticket = ++this.detailTicket;
    try {
      await workspace.refresh([query.deviceId], false);
      if (ticket !== this.detailTicket) return;
      const detail = await workspace.select(query, item);
      if (ticket === this.detailTicket && workspace.current()) {
        if (detail) {
          this.detail = detail;
          if (detail.settingsId) {
            const current = (): boolean => ticket === this.detailTicket && workspace.current();
            const features = await pluginCapabilities((channel: string, args: Object[]) =>
              readTaskDetail(query.deviceId, channel, args, current), detail.settingsId).catch(() => undefined);
            if (current()) this.reconnect = features?.accountReconnect ?? '';
          }
        }
        else this.detailFailed = true;
      }
    } catch (failure) {
      if (ticket === this.detailTicket && workspace.current()) {
        this.detailFailed = true;
        this.error = this.failureText(failure as Error);
      }
    } finally { if (ticket === this.detailTicket) this.detailLoading = false; }
  }

  private failureText(failure: Error): string {
    return this.copy(failure.message.includes('CHANGED') ? 'v160_plugin_changed' : 'v160_plugin_error');
  }

  private async confirmed(kind: string, id: string, plugin: string, computer: string): Promise<boolean> {
    if (kind === 'remove') {
      return uiConfirm(this.getUIContext(), uiConfirmCopy(this.copy('v160_plugin_remove'), this.copy('v167_plug_uninstall_confirm', plugin, computer),
        this.copy('v160_plugin_uninstall'), this.copy('v160_plugin_cancel')));
    }
    if (kind === 'yes' && id.includes('"runningEngineTurnCount"')) {
      return uiConfirm(this.getUIContext(), uiConfirmCopy(this.copy('v160_plugin_interrupt'), this.copy('v160_plugin_warning'),
        this.copy('v160_plugin_continue'), this.copy('v160_plugin_cancel')));
    }
    return true;
  }

  private async run(device: string, kind: string, id: string): Promise<void> {
    const workspace = this.workspace;
    if (!workspace) return;
    const row = workspace.liveRow(device, id);
    if (kind === 'settings') {
      if (!row?.enabled) return;
      this.settingsRow = row;
      this.settingsDevice = device;
      this.settingsOpen = true;
      return;
    }
    this.error = '';
    try {
      const computer = this.computerName(device);
      if (kind === 'remove' && !row) throw new Error('PLUGIN_CHANGED');
      if (await this.confirmed(kind, id, row?.name ?? '', computer)) {
        if (workspace !== this.workspace || !this.paneVisible) throw new Error('PLUGIN_CHANGED');
        if (kind === 'install') this.closeDetail();
        await workspace.act(device, kind, id, row?.approval ?? '');
      }
    } catch (failure) {
      if (workspace === this.workspace && workspace.current()) this.error = this.failureText(failure as Error);
    }
  }

  private computerName(device: string): string {
    return this.hosts.find((entry: PluginHostView): boolean => entry.device.deviceId === device)?.device.name ?? '';
  }

  private settingsValid(device: string, row: PluginRow): boolean {
    return this.settingsOpen && this.settingsDevice === device && this.settingsRow?.id === row.id &&
      this.workspace?.settingsValid(device, row.id, row.approval) === true;
  }

  private refresh(): void {
    if (!this.workspace) void this.syncOwner();
    else void this.reload(true);
  }

  private working(): boolean { return this.busy || this.searching || this.refreshing; }

  private installReady(): boolean {
    return this.marketHost()?.live === true && !this.detailLoading &&
      this.workspace?.validatedDetail(this.marketDevice, this.detailKey) === true;
  }

  @Builder
  private quiet(content: () => ResourceStr) {
    Text(content()).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
      .textAlign(TextAlign.Center).padding({ top: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
  }

  @Builder
  private progress() {
    LoadingProgress().width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).alignSelf(ItemAlign.Center)
  }

  private timeLabel(publishedAt: string): string {
    const days = publishedDaysAgo(publishedAt, Date.now());
    if (days < 0) return localDateLabel(Date.parse(publishedAt));
    const locale = AppConfig.locale.replace(CLASSICAL_SUFFIX, '');
    return new intl.RelativeTimeFormat(locale, { numeric: 'auto' }).format(-days, 'day');
  }

  private marketFace(item: MarketItem): PluginCardFace {
    const face = new PluginCardFace();
    face.name = item.name;
    face.official = pluginMarketOrigin(item) === 'official' ? this.copy('v160_plugin_official') : '';
    face.time = this.timeLabel(item.publishedAt);
    face.intro = item.description ?? '';
    face.icons = [pluginMarketIconUri(item, 'thumbnailUrl'), pluginMarketIconUri(item, 'url')]
      .filter((uri: string | undefined): boolean => !!uri) as string[];
    switch (marketItemState(item)) {
      case MarketItemState.Install: face.action = this.copy('v160_plugin_install'); break;
      case MarketItemState.Update: face.action = this.copy('v160_plugin_update'); break;
      case MarketItemState.Installed: face.status = this.copy('v160_plugin_installed'); break;
      case MarketItemState.Conflict: face.status = this.copy('v160_plugin_conflict'); face.attention = true; break;
      default: face.status = this.copy('v160_plugin_unverified'); face.attention = true;
    }
    return face;
  }

  @Builder
  private categoryPill(category: string) {
    Button() {
      Text(this.copy('v167_plug_cat_' + category)).fontSize(UI_FONT_ACTION_SMALL).maxLines(1)
        .fontColor(this.shownCategory() === category ? $r('app.color.accent') : $r('app.color.text_secondary'))
        .backgroundColor(this.shownCategory() === category ? surfaceSelectionFill(true) : $r('app.color.bg_card'))
        .borderWidth(1).borderColor(this.shownCategory() === category ? $r('app.color.accent') : $r('app.color.border'))
        .borderRadius(UI_RADIUS_PILL)
        .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
    }
    .type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL).backgroundColor(Color.Transparent).padding(0)
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN, minWidth: UI_TOUCH_TARGET_MIN })
    .accessibilityText(this.copy('v167_plug_cat_' + category)).accessibilitySelected(this.shownCategory() === category)
    .onClick(() => this.chooseCategory(category))
  }

  @Builder
  private marketControls() {
    Row({ space: UI_SPACE_INLINE }) {
      Search({ value: this.query, placeholder: $r('app.string.acct_plugins_search') })
        .layoutWeight(1).height(UI_TOUCH_TARGET_MIN).maxLength(100)
        .textFont({ size: UI_FONT_BODY }).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_placeholder'))
        .backgroundColor($r('app.color.bg_card')).border({ width: 1, color: $r('app.color.border'), radius: UI_RADIUS_PILL })
        .onChange((value: string) => this.queueSearch(value))
        .onSubmit(() => { void this.search(false); })
      Select(PLUGIN_SCOPES.map((scope: string): SelectOption =>
        ({ value: marketFilterLabel(this.copy('v160_plugin_' + scope), this.counts, scope) })))
        .selected(PLUGIN_SCOPES.indexOf(this.activeFilter()))
        .value(this.copy('v160_plugin_' + this.activeFilter()))
        .enabled(!this.query.trim())
        .accessibilityText(this.copy('v167_plug_filter') + ' · ' + this.copy('v160_plugin_' + this.activeFilter()))
        .onSelect((index: number) => {
          if (index === this.filterIndex) return;
          this.filterIndex = index;
          void this.search(false);
        })
    }.width('100%')
    if (marketShowsCategories(this.activeFilter())) {
      Scroll() {
        Row({ space: UI_SPACE_INLINE }) {
          ForEach(pluginMarketCategories, (category: string) => {
            this.categoryPill(category)
          }, (category: string): string => category)
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start)
      .accessibilityText(this.copy('v167_plug_cat_label'))
    }
  }

  @Builder
  private marketList() {
    this.marketControls()
    GridRow({ columns: pluginGrid(this.paneExtent, this.fontScale, UI_SPACE_GROUP, UI_SPACE_PAGE).columns, gutter: UI_SPACE_GROUP }) {
      ForEach(this.shownItems(), (item: MarketItem) => {
        GridCol({ span: 1 }) {
          PluginCard({ face: this.marketFace(item),
            roomy: pluginGrid(this.paneExtent, this.fontScale, UI_SPACE_GROUP, UI_SPACE_PAGE).roomy,
            onOpen: () => { void this.openItem(item); } })
        }
      }, (item: MarketItem, index: number): string => JSON.stringify([this.marketDevice, item.pluginId, item.releaseId, item.installState, index]))
    }.width('100%')
    if (this.searching && !this.loaded) { this.progress() }
    else if (!this.searching && this.cursor) {
      UiActionButton({ label: $r('app.string.acct_plugins_market_loadMore'), onAction: () => { void this.search(true); } })
        .alignSelf(ItemAlign.Center)
    } else if (!this.searching && !this.loaded) {
      UiActionButton({ label: $r('app.string.acct_mcpApps_retry'), onAction: () => { void this.search(false); } })
        .alignSelf(ItemAlign.Center)
    } else if (!this.searching && this.shownItems().length) {
      this.quiet(() => this.copy('v167_plug_all_loaded', String(this.shownItems().length)))
    } else if (!this.searching) { this.quiet(() => $r('app.string.acct_no_plugins')) }
  }


  private operations(): PluginHostView[] {
    return this.installedHosts().filter((entry: PluginHostView): boolean => entry.operation?.open === true ||
      (entry.operation !== undefined && entry.operation.outcome !== 'idle'));
  }

  @Builder
  private content() {
    if (this.operations().length) {
      PluginOperationCards({ hosts: this.operations(),
        onConsentShown: (device: string, consent: string): void => this.workspace?.showConsent(device, consent),
        onAction: (device: string, kind: string, id: string): void => { void this.run(device, kind, id); } })
    }
    if (this.market && this.hosts.length) {
      if (this.marketHost()?.issue) { this.quiet(() => this.copy(this.marketHost()!.issue)) }
      if (this.loaded || this.marketHost()?.live || this.searching) { this.marketList() }
    } else {
      if (this.installedNotice()) { this.quiet(() => this.installedNotice()) }
      if (this.installedCount() === undefined && this.working() && (!this.directoryShown || this.hosts.length > 0) && !this.operations().length) { this.progress() }
      if (this.hosts.length) {
        PluginInstalledCards({ hosts: this.installedHosts(), showComputer: !this.host && this.hosts.length > 1,
          paneExtent: this.paneExtent, fontScale: this.fontScale, showEmpty: this.installedCount() === 0,
          onAction: (device: string, kind: string, id: string): void => { void this.run(device, kind, id); } })
      } else if ((!this.working() || this.directoryShown) && !this.directoryFailed) {
        this.quiet(() => $r('app.string.acct_no_host'))
      }
    }
  }

  @Builder
  private settingsBody(scroll: PaneSheetScrollConnection) {
    if (this.settingsRow) {
      Column() {
        Text(this.settingsRow.name + ' · ' + this.computerName(this.settingsDevice))
          .width('100%').fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE })
        Column() {
          this.pluginSettings(scroll, this.settingsDevice, this.settingsRow)
        }.width('100%').layoutWeight(1)
      }.width('100%').height('100%').alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  private pluginSettings(scroll: PaneSheetScrollConnection, device: string, row: PluginRow) {
    PluginSettingsSheet({ sheetScroll: scroll, device: device, plugin: row.id, approval: row.approval,
      approved: row.approved, settingsPage: row.settingsPage, valid: () => this.settingsValid(device, row) })
  }

  @Builder
  private settingsBodyOverlay() {
    UiWindowPaneSheet({ heading: $r('app.string.v160_task_plugin'), scrollBody: false,
      onRequestClose: (): void => { this.settingsOpen = false; },
      onExitFinished: (): void => { if (!this.settingsOpen) this.settingsRow = undefined; },
      nestedContent: (scroll: PaneSheetScrollConnection): void => { this.settingsBody(scroll); } })
  }

  @Builder
  private errorText() {
    if (this.error) {
      Text(this.error).fontSize(UI_FONT_SECONDARY)
        .fontColor(this.market && (this.loaded || this.detail) ? $r('app.color.text_secondary') : $r('app.color.danger'))
        .width('100%')
    }
  }

  build() {
    Column() {
      SettingsHeader({ heading: this.target ? $r('app.string.v167_plug_market') : $r('app.string.acct_plugins'),
        backHidden: this.backHidden && !this.target, goBack: () => { if (!this.goBack()) this.onClose(); } }) {
        if (!this.target) {
          UiIconButton({ glyph: $r('sys.symbol.arrow_clockwise'), label: this.copy('acct_devices_management_liveStatus_refreshShort'),
            loading: this.working(), onAction: () => this.refresh() })
        }
      }
      Stack({ alignContent: Alignment.Top }) {
        Scroll() {
          Column({ space: UI_SPACE_GROUP }) {
            if (this.hosts.length) {
              PluginComputerToolbar({ hosts: this.hosts, host: this.host, marketDevice: this.marketDevice, market: this.market,
                paneExtent: this.paneExtent, fontScale: this.fontScale,
                labels: [countedLabel(this.copy('acct_plugins_installed'), this.installedCount()),
                  countedLabel(this.copy('v167_plug_market'), pluginMarketFilterCount(this.counts, 'all'))],
                onComputer: (index: number): void => this.chooseComputer(index),
                onMarketComputer: (index: number): void => this.chooseMarketComputer(index),
                onTab: (index: number): void => this.chooseTab(index) })
            }
            this.errorText()
            this.content()
          }.width('100%').alignItems(HorizontalAlign.Start)
          .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_SECTION })
        }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Auto)
        .visibility(this.target ? Visibility.Hidden : Visibility.Visible)
        if (this.target) {
          Scroll() {
            Column({ space: UI_SPACE_GROUP }) {
              this.errorText()
              if (this.detail && (this.detail.item.scope === 'organization' || this.detail.item.scope === 'public')) {
                UiActionButton({ label: $r('app.string.v12_share'), onAction: (): void => { this.shareOpen = true; } })
                  .bindContentCover($$this.shareOpen, this.shareSheet(), uiWindowPaneSheetOptions((): void => { this.shareOpen = false; }))
              }
              PluginDetailView({ reconnect: this.reconnect,
                onConnect: (): void => { if (this.detail?.settingsId) void this.run(this.marketDevice, 'settings', this.detail.settingsId); },
                item: this.detail?.item ?? this.target!, detail: this.detail, hostName: this.marketHost()?.device.name ?? '',
                loading: this.detailLoading, loadFailed: this.detailFailed, installReady: this.installReady(),
                onInstall: () => { void this.run(this.marketDevice, 'install', this.detailKey); },
                onRetry: () => { if (this.target) void this.openItem(this.target); } })
            }.width('100%')
            .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_SECTION })
          }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Auto)
        }
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%')
    .onAreaChange((_old: Area, area: Area) => { this.paneExtent = Number(area.width); })
    .bindContentCover($$this.settingsOpen, this.settingsBodyOverlay(), uiWindowPaneSheetOptions((): void => { this.settingsOpen = false; }))
  }
}
