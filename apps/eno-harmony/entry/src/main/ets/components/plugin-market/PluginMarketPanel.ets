import { intl } from '@kit.LocalizationKit';
import { SymbolGlyphModifier } from '@kit.ArkUI';
import { util } from '@kit.ArkTS';
import { AppConfig } from '../../AppConfig';
import { AppServices } from '../../core/AppServices';
import { harmonyV12String, localDateLabel } from '../../core/HarmonyStrings';
import { Directory, ManagedDevice } from '../../core/management/Directory';
import { countedLabel, initialPluginHost, manageableHosts, marketCategory, marketFilter, marketFilterLabel, MarketItemState,
  marketItemsInCategory, marketItemState, marketShowsCategories, pluginGrid, PLUGIN_SCOPES,
  publishedDaysAgo } from '../../core/management/PluginMarketView';
import { MarketCounts, MarketItem, pluginMarketCategories, PluginDetail, pluginMarketFilterCount, pluginMarketIconUri,
  pluginMarketOrigin, PluginRow, pluginSession, PluginSession, PluginState } from '../../core/management/portable';
import { UI_FONT_ACTION_SMALL, UI_FONT_BODY, UI_FONT_SECONDARY, UI_RADIUS_PILL, UI_SPACE_GROUP, UI_SPACE_INLINE,
  UI_SPACE_PAGE, UI_SPACE_SECTION, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { PluginSettingsSheet } from '../PluginSettingsSheet';
import { SettingsHeader } from '../common/SettingsHeader';
import { UiActionButton, UiActionKind, UiIconButton } from '../common/UiActions';
import { UiCard } from '../common/UiList';
import { uiConfirm, uiConfirmCopy, uiMenuOptions, uiSheetOptions } from '../common/UiOverlay';
import { UiSegmented } from '../common/UiSegmented';
import { surfaceSelectionFill } from '../common/UiSurfaceModifiers';
import { PluginCard, PluginCardFace } from './PluginCard';
import { PluginDetailView } from './PluginDetailView';

const PHASE: Record<string, string> = { 'unknown': 'v160_plugin_unknown', 'running': 'v160_plugin_running',
  'confirmation': 'v160_plugin_confirmation', 'failed': 'v160_plugin_failed', 'succeeded': 'v160_plugin_success', 'cancelled': 'v160_plugin_cancelled' };
const SEARCH_DEBOUNCE_MS = 300;
const TOOLBAR_ROW_MIN_WIDTH = 480;
const CLASSICAL_SUFFIX = '-x-lzh';

@Component
export struct PluginMarketPanel {
  @Prop @Watch('onPaneVisible') paneVisible: boolean = false;
  @Prop backHidden: boolean = false;
  initialDeviceId: string = '';
  onClose: () => void = () => {};
  registerBack: (handler: () => boolean) => void = () => {};
  @StorageProp('cindySystemFontSizeScale') fontScale: number = 1;
  @State private devices: ManagedDevice[] = [];
  @State private host: string = '';
  @State private busy: boolean = false;
  @State private searching: boolean = false;
  @State private error: string = '';
  @State private snapshot: PluginState | null = null;
  @State private counts: MarketCounts | null = null;
  @State private menuPlugin: string = '';
  @State private market: boolean = false;
  @State private loaded: boolean = false;
  @State private items: MarketItem[] = [];
  @State private cursor: string = '';
  @State private query: string = '';
  @State private filterIndex: number = 0;
  @State private category: string = 'all';
  @State private target: MarketItem | null = null;
  @State private detail: PluginDetail | null = null;
  @State private settingsOpen: boolean = false;
  @State private settingsRow: PluginRow | undefined = undefined;
  @State private paneExtent: number = 0;
  private directory: Directory = new Directory();
  private session?: PluginSession;
  private mounted: boolean = false;
  private chosenHost: string = '';
  private searchTicket: number = 0;
  private detailTicket: number = 0;
  private searchTimer: number = -1;
  private ownerOff?: () => void;

  aboutToAppear(): void {
    this.mounted = true;
    this.registerBack(() => this.goBack());
    this.ownerOff = Directory.observe(() => this.refreshOwner());
    void this.loadDirectory();
  }

  aboutToDisappear(): void {
    this.mounted = false;
    clearTimeout(this.searchTimer);
    this.ownerOff?.();
    this.session?.leave();
  }

  private onPaneVisible(): void { if (this.paneVisible) this.refreshOwner(); }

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
    this.error = '';
  }

  private refreshOwner(): void {
    if (!this.mounted || this.directory.current()) return;
    if (!this.directory.sameAccount()) { this.onClose(); return; }
    this.directory = new Directory();
    this.devices = [];
    this.leaveHost();
    void this.loadDirectory();
  }

  private leaveHost(): void {
    this.session?.leave();
    this.session = undefined;
    this.host = '';
    this.snapshot = null;
    this.settingsOpen = false;
    this.settingsRow = undefined;
    this.target = null;
    this.detail = null;
    this.market = false;
    this.busy = false;
    this.resetMarket();
  }

  private resetMarket(): void {
    clearTimeout(this.searchTimer);
    this.searchTicket += 1;
    this.searching = false;
    this.loaded = false;
    this.items = [];
    this.cursor = '';
    this.counts = null;
  }

  private async loadDirectory(): Promise<void> {
    const directory = this.directory;
    this.busy = true;
    this.error = '';
    try {
      const rows = manageableHosts(await directory.list());
      if (!this.mounted) return;
      this.devices = rows;
      const row = initialPluginHost(rows, this.initialDeviceId, this.chosenHost);
      if (row) await this.openHost(row);
    } catch (_) { if (directory.current()) this.error = this.copy('v160_plugin_directory'); }
    finally { if (directory.current()) this.busy = false; }
  }

  private async openHost(row: ManagedDevice): Promise<void> {
    this.leaveHost();
    this.error = '';
    this.host = row.deviceId;
    if (!row.online || !row.remoteControlEnabled) return;
    const directory = this.directory;
    this.session = pluginSession(row.deviceId, directory.invoke,
      () => this.mounted && directory.current() && this.host === row.deviceId,
      () => util.generateRandomUUID(), () => this.changed(), (key: string, count?: string): string =>
        count === undefined ? this.copy('v160_plugin_' + key) : this.copy('v160_plugin_' + key, count));
    this.changed();
    if (!this.session.state().open) await this.run('refresh');
  }

  private hostRow(): ManagedDevice | undefined {
    return this.devices.find((row: ManagedDevice): boolean => row.deviceId === this.host);
  }

  private hostNotice(): string {
    const row = this.hostRow();
    if (!row || this.snapshot) return '';
    if (!row.online) return this.copy('v160_plugin_offline');
    return row.remoteControlEnabled ? '' : this.copy('v160_plugin_denied');
  }

  private changed(): void {
    if (!this.mounted || !this.session || !this.directory.current()) return;
    const prior = this.snapshot?.outcome;
    this.snapshot = this.session.state();
    if (this.snapshot.outcome === 'succeeded' && prior !== 'succeeded') {
      AppServices.instance.pluginEngines.invalidate(this.host);
      this.target = null;
      this.detail = null;
      this.market = false;
      this.resetMarket();
      void this.loadCounts();
    }
  }

  private async loadCounts(): Promise<void> {
    const session = this.session;
    if (!session) return;
    let counts: MarketCounts | null = null;
    try { counts = await session.counts(); }
    catch (_) {}
    if (session === this.session) this.counts = counts;
  }

  private activeFilter(): string { return marketFilter(this.filterIndex, this.query); }

  private shownCategory(): string { return marketCategory(this.activeFilter(), this.category); }

  private shownItems(): MarketItem[] { return marketItemsInCategory(this.items, this.shownCategory()); }

  private async search(more: boolean): Promise<void> {
    const session = this.session;
    if (!session || !this.mounted) return;
    clearTimeout(this.searchTimer);
    this.searchTicket += 1;
    const ticket = this.searchTicket;
    this.searching = true;
    this.error = '';
    if (!more) {
      this.items = [];
      this.cursor = '';
    }
    try {
      const page = await session.catalog(this.activeFilter(), this.query.trim(), this.cursor, this.shownCategory());
      if (ticket !== this.searchTicket) return;
      this.items = this.items.concat(page.items);
      this.cursor = page.cursor;
      this.loaded = true;
      if (page.error) this.error = this.copy('v160_plugin_partial');
    } catch (_) { if (ticket === this.searchTicket) this.error = this.copy('v160_plugin_error'); }
    finally { if (ticket === this.searchTicket) this.searching = false; }
  }

  private queueSearch(value: string): void {
    if (value === this.query) return;
    this.query = value;
    clearTimeout(this.searchTimer);
    this.searchTimer = setTimeout(() => { void this.search(false); }, SEARCH_DEBOUNCE_MS);
  }

  private chooseCategory(category: string): void {
    this.category = category;
    if (!this.searching && this.cursor && !this.shownItems().length) void this.search(true);
  }

  private chooseTab(index: number): void {
    this.error = '';
    this.market = index === 1;
    if (!this.market) void this.run('refresh');
    else if (!this.loaded && !this.searching) void this.search(false);
  }

  private async openItem(item: MarketItem): Promise<void> {
    const session = this.session;
    if (!session || this.busy) return;
    this.target = item;
    this.detail = null;
    this.error = '';
    this.detailTicket += 1;
    const ticket = this.detailTicket;
    try {
      const detail = await session.select(item);
      if (session === this.session && ticket === this.detailTicket) this.detail = detail;
    } catch (failure) {
      if (session === this.session && ticket === this.detailTicket) this.error = this.failureText(failure as Error);
    }
  }

  private failureText(failure: Error): string {
    return this.copy(failure.message.includes('CHANGED') ? 'v160_plugin_changed' : 'v160_plugin_error');
  }

  private async confirmed(kind: string, id: string): Promise<boolean> {
    if (kind === 'remove') {
      return uiConfirm(this.getUIContext(), uiConfirmCopy(this.copy('v160_plugin_remove'), this.copy('v160_plugin_confirm', id),
        this.copy('v160_plugin_uninstall'), this.copy('v160_plugin_cancel')));
    }
    if (kind === 'yes' && id.includes('"runningEngineTurnCount"')) {
      return uiConfirm(this.getUIContext(), uiConfirmCopy(this.copy('v160_plugin_interrupt'), this.copy('v160_plugin_warning'),
        this.copy('v160_plugin_continue'), this.copy('v160_plugin_cancel')));
    }
    return true;
  }

  private async run(kind: string, id: string = ''): Promise<void> {
    const session = this.session;
    if (!session || !this.mounted) return;
    this.busy = true;
    this.error = '';
    try {
      if (kind === 'refresh') {
        await session.refresh();
        if (session === this.session) void this.loadCounts();
      } else if (kind === 'install') await session.install();
      else if (await this.confirmed(kind, id) && session === this.session) await session.act(kind, id);
    } catch (failure) {
      if (session === this.session) this.error = this.failureText(failure as Error);
    } finally {
      if (session === this.session) {
        this.busy = false;
        this.changed();
      }
    }
  }

  private refresh(): void {
    if (!this.session) void this.loadDirectory();
    else if (this.market) {
      void this.loadCounts();
      void this.search(false);
    } else void this.run('refresh');
  }

  private working(): boolean { return this.busy || this.snapshot?.busy === true; }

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

  private installedFace(row: PluginRow): PluginCardFace {
    const face = new PluginCardFace();
    face.name = row.name;
    face.time = row.version;
    face.intro = row.description || row.author;
    face.icons = row.iconDataUrl ? [row.iconDataUrl] : [];
    face.attention = row.ui;
    face.status = row.ui ? this.copy('v160_plugin_confirmation') : row.enabled ? '' : this.copy('v167_plug_disabled');
    return face;
  }

  @Builder
  private pluginMenu(row: PluginRow) {
    Menu() {
      MenuItemGroup() {
        if (row.enabled) {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.gearshape')), content: $r('app.string.v160_task_plugin') })
            .enabled(!this.working())
            .onClick(() => { this.settingsRow = row; this.settingsOpen = true; })
        }
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier(row.enabled ? $r('sys.symbol.xmark') : $r('sys.symbol.play')),
          content: row.enabled ? $r('app.string.v160_plugin_disable') : $r('app.string.v160_plugin_enable') })
          .enabled(!this.working())
          .onClick(() => { void this.run(row.enabled ? 'disable' : 'enable', row.id); })
      }
      if (row.ui) {
        MenuItemGroup() {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.checkmark')), content: $r('app.string.acct_permit') })
            .enabled(!this.working()).onClick(() => { void this.run('approve', row.id); })
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.clock')), content: $r('app.string.acct_later') })
            .enabled(!this.working()).onClick(() => { void this.run('defer', row.id); })
        }
      }
      if (!row.builtin) {
        MenuItemGroup() {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash')), content: $r('app.string.acct_plugins_management_uninstall') })
            .enabled(!this.working()).contentFontColor($r('app.color.danger')).onClick(() => { void this.run('remove', row.id); })
        }
      }
    }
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

  @Builder
  private hostPicker() {
    Select(this.devices.map((row: ManagedDevice): SelectOption => ({ value: row.name + (row.online ? '' : this.copy('v160_plugin_suffix')) })))
      .selected(this.devices.findIndex((row: ManagedDevice): boolean => row.deviceId === this.host))
      .value(this.hostRow()?.name || this.copy('v160_plugin_select'))
      .enabled(!this.working() && !this.snapshot?.open)
      .accessibilityText(this.copy('v160_plugin_select') + ' · ' + (this.hostRow()?.name ?? ''))
      .onSelect((index: number) => {
        const row = this.devices[index];
        if (!row || row.deviceId === this.host) return;
        this.chosenHost = row.deviceId;
        void this.openHost(row);
      })
  }

  @Builder
  private tabs() {
    UiSegmented({ labels: [countedLabel(this.copy('acct_plugins_installed'), this.snapshot?.rows.length),
      countedLabel(this.copy('v167_plug_market'), pluginMarketFilterCount(this.counts, 'all'))],
      selectedIndex: this.market ? 1 : 0, onSelectionChange: (index: number) => {
        if (index !== (this.market ? 1 : 0)) this.chooseTab(index);
      } })
  }

  private tabsShown(): boolean { return this.snapshot?.capability === 'supported' && !this.snapshot.open; }

  @Builder
  private hostToolbar() {
    if (this.paneExtent >= TOOLBAR_ROW_MIN_WIDTH * this.fontScale) {
      Row({ space: UI_SPACE_GROUP }) {
        Row() {
          if (this.tabsShown()) { this.tabs() }
        }.layoutWeight(1)
        Row() { this.hostPicker() }.constraintSize({ maxWidth: '40%' })
      }.width('100%')
    } else {
      Row({ space: UI_SPACE_GROUP }) {
        Text($r('app.string.sys_computer')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          .layoutWeight(1).padding({ left: UI_SPACE_TIGHT })
        Row() { this.hostPicker() }.constraintSize({ maxWidth: '70%' })
      }.width('100%')
      if (this.tabsShown()) { Row() { this.tabs() }.width('100%') }
    }
  }

  @Builder
  private installedList() {
    if (!this.snapshot!.rows.length) {
      this.quiet(() => $r('app.string.acct_session_common_pluginsEmpty'))
    } else {
      GridRow({ columns: pluginGrid(this.paneExtent, this.fontScale, UI_SPACE_GROUP, UI_SPACE_PAGE).columns, gutter: UI_SPACE_GROUP }) {
        ForEach(this.snapshot!.rows, (row: PluginRow) => {
          GridCol({ span: 1 }) {
            Column() {
              PluginCard({ face: this.installedFace(row), menuShown: true,
                roomy: pluginGrid(this.paneExtent, this.fontScale, UI_SPACE_GROUP, UI_SPACE_PAGE).roomy,
                onOpen: () => { this.menuPlugin = row.id; } })
            }.width('100%')
            .bindMenu(this.menuPlugin === row.id, this.pluginMenu(row), uiMenuOptions(() => { this.menuPlugin = ''; }, Placement.BottomRight))
          }
        }, (row: PluginRow, index: number): string => JSON.stringify([row, index]))
      }.width('100%')
    }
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
      }, (item: MarketItem, index: number): string => JSON.stringify([item.pluginId, item.releaseId, item.installState, index]))
    }.width('100%')
    if (this.searching) { this.progress() }
    else if (this.cursor) {
      UiActionButton({ label: $r('app.string.acct_plugins_market_loadMore'), onAction: () => { void this.search(true); } })
        .alignSelf(ItemAlign.Center)
    } else if (!this.loaded) {
      UiActionButton({ label: $r('app.string.acct_mcpApps_retry'), onAction: () => { void this.search(false); } })
        .alignSelf(ItemAlign.Center)
    } else if (this.shownItems().length) {
      this.quiet(() => this.copy('v167_plug_all_loaded', String(this.shownItems().length)))
    } else { this.quiet(() => $r('app.string.acct_no_plugins')) }
  }

  @Builder
  private operation() {
    UiCard({ outlined: true }) {
      Column({ space: UI_SPACE_GROUP }) {
        Text(this.copy(PHASE[this.snapshot!.outcome])).fontSize(UI_FONT_BODY).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).width('100%')
        if (this.snapshot!.consent) {
          Text(this.snapshot!.message).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).width('100%')
          Row({ space: UI_SPACE_INLINE }) {
            UiActionButton({ label: $r('app.string.acct_interaction_permission_deny'), actionEnabled: !this.working(),
              onAction: () => { void this.run('no', this.snapshot!.consent); } }).layoutWeight(1)
            UiActionButton({ label: $r('app.string.acct_common_providerShare_manage_reshare_approve'), kind: UiActionKind.Primary,
              actionEnabled: !this.working(), onAction: () => { void this.run('yes', this.snapshot!.consent); } }).layoutWeight(1)
          }.width('100%')
        }
        Flex({ wrap: FlexWrap.Wrap }) {
          UiActionButton({ label: $r('app.string.acct_status'), compact: true, actionEnabled: !this.working(),
            onAction: () => { void this.run('query'); } })
          if (this.snapshot!.cancel) {
            UiActionButton({ label: $r('app.string.acct_common_settings_providers_llamacpp_cancel'), compact: true,
              actionEnabled: !this.working(), onAction: () => { void this.run('cancel'); } })
          }
        }.width('100%')
      }.width('100%')
    }
  }

  @Builder
  private notices() {
    if (this.error) { Text(this.error).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.danger')).width('100%') }
    if (this.snapshot?.error) {
      Text(this.copy('v160_plugin_host_error') + this.snapshot!.error).fontSize(UI_FONT_SECONDARY)
        .fontColor($r('app.color.danger')).width('100%')
    }
    if (this.snapshot && !this.snapshot.open && this.snapshot.outcome !== 'idle') {
      Text(this.copy(PHASE[this.snapshot.outcome])).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
    }
  }

  @Builder
  private hostContent() {
    if (this.hostNotice()) {
      UiCard({ outlined: true }) {
        Column({ space: UI_SPACE_INLINE }) {
          Text(this.hostNotice()).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).width('100%')
          UiActionButton({ label: $r('app.string.acct_mcpApps_retry'), actionEnabled: !this.working(), onAction: () => this.refresh() })
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
    } else if (this.snapshot) {
      if (this.snapshot.open) { this.operation() }
      else if (this.snapshot.capability === 'supported') {
        if (this.market) { this.marketList() } else { this.installedList() }
      } else if (!this.working()) {
        this.quiet(() => this.copy(this.snapshot!.capability === 'unsupported' ? 'v160_plugin_upgrade' : 'v160_plugin_load'))
      }
    } else if (!this.devices.length && !this.busy) {
      this.quiet(() => $r('app.string.acct_no_host'))
      UiActionButton({ label: $r('app.string.acct_mcpApps_retry'), onAction: () => { void this.loadDirectory(); } })
        .alignSelf(ItemAlign.Center)
    }
  }

  @Builder
  private settingsBody() {
    if (this.settingsRow) {
      PluginSettingsSheet({ device: this.host, plugin: this.settingsRow.id, approval: this.settingsRow.approval,
        approved: this.settingsRow.approved, settingsPage: this.settingsRow.settingsPage,
        valid: () => this.mounted && this.directory.current() && this.settingsOpen && !this.snapshot?.open
          && !!this.snapshot?.rows.some((row: PluginRow) => row.id === this.settingsRow?.id && row.enabled
            && row.approval === this.settingsRow?.approval) })
    }
  }

  private detailShown(): boolean { return this.target !== null && !this.snapshot?.open; }

  build() {
    Column() {
      SettingsHeader({ heading: this.target ? $r('app.string.v167_plug_market') : $r('app.string.acct_plugins'),
        backHidden: this.backHidden && !this.target, goBack: () => { if (!this.goBack()) this.onClose(); } }) {
        if (!this.target) {
          UiIconButton({ glyph: $r('sys.symbol.arrow_clockwise'), label: this.copy('acct_devices_management_liveStatus_refreshShort'),
            loading: this.working(), actionEnabled: !this.snapshot?.open, onAction: () => this.refresh() })
        }
      }
      Stack({ alignContent: Alignment.Top }) {
        Scroll() {
          Column({ space: UI_SPACE_GROUP }) {
            if (this.devices.length) { this.hostToolbar() }
            this.notices()
            if (this.working() && !this.market) { this.progress() }
            this.hostContent()
          }.width('100%').alignItems(HorizontalAlign.Start)
          .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_SECTION })
        }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Auto)
        .visibility(this.detailShown() ? Visibility.Hidden : Visibility.Visible)
        if (this.detailShown()) {
          Scroll() {
            Column({ space: UI_SPACE_GROUP }) {
              this.notices()
              PluginDetailView({ item: this.detail?.item ?? this.target!, detail: this.detail, hostName: this.hostRow()?.name ?? '',
                loading: this.working() || (!this.detail && !this.error),
                onInstall: () => { void this.run('install'); }, onRetry: () => { void this.openItem(this.target!); } })
            }.width('100%')
            .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_SECTION })
          }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Auto)
        }
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%')
    .onAreaChange((_old: Area, area: Area) => { this.paneExtent = Number(area.width); })
    .bindSheet($$this.settingsOpen, this.settingsBody(), uiSheetOptions($r('app.string.v160_task_plugin'),
      () => { this.settingsOpen = false; this.settingsRow = undefined; }, SheetSize.LARGE))
  }
}
