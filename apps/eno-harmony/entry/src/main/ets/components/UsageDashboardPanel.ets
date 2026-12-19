import { hilog } from '@kit.PerformanceAnalysisKit';
import { UsageCardOptions } from './UsageCardOptions';
import { BlurStrategy, HdsNavigation, HdsNavigationTitleMode, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { builtinEngineMark } from './BuiltinEngineMark';
import { CapsuleSegmentButtonV2, SegmentButtonV2ItemOptions, SegmentButtonV2Items, LengthMetrics } from '@kit.ArkUI';
import { UiCard, UiListRow } from './common/UiList';
import { UiInlineError, UiEmptyState } from './common/UiStatus';
import { UiIconButton } from './common/UiActions';
import { uiToast } from './common/UiOverlay';
import { PluginEngineMark } from './PluginEngineMark';
import { PluginEngine, PluginUsage, PluginUsageBalance } from '../core/plugin-engines/PluginEngines';

import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { AppServices } from '../core/AppServices';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { harmonyV12String } from '../core/HarmonyStrings';
import {
  UsageSnapshot, UsageSource, UsageSeries, UsageDay, UsageWindow, UsageTotals, usageCompact, usageEstimateLabel, usageChartSeries, UsageModelTotal, usageQuotaTabs, UsageQuotaTab, usageTotals, usageRangeStart, usageHasModels,
  usageResetLabel, readUsageDashboard, usageCandidates,
} from '../core/usage/UsageDashboard';
import { AllComputersUsageView, USAGE_ALL_SCOPE, UsageBalanceItem, UsageComputer, UsageComputerPlanSection,
  UsageComputerState, buildAllComputersUsageView, effectiveUsageScope, readAllComputersUsage, usageComputers,
  usageScopeSwitcherVisible } from '../core/usage/AllComputersUsage';
import { UI_CLICK_EFFECT, UI_FONT_TITLE_L, UI_FONT_TITLE_S, UI_FONT_LIST_TITLE, UI_FONT_BODY, UI_FONT_SECONDARY, UI_FONT_CAPTION,
  UI_FONT_CAPTION_SMALL, UI_RADIUS_CONTENT, UI_RADIUS_PILL, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from './UiKit';

class PluginQuotaRow {
  engine: PluginEngine = new PluginEngine();
  usage: PluginUsage = new PluginUsage();
}
interface UsageQuotaColumnBinding {
  source: UsageSource;
  compact: boolean;
  group: UsageSource[];
  owner: UsageSnapshot;
  expandKey: string;
  onOpen: (source: UsageSource) => void;
}

class QuotaSelection {
  key: string = '';
  tab: string = '';
  path: string[] = [];
}
class QuotaView {
  tabs: UsageQuotaTab[] = [];
  tab: string = '';
  path: string[] = [];
  parent: UsageSource | null = null;
  rows: UsageSource[] = [];
}

class QuotaDetailWindow {
  label: string;
  remaining: number;
  resetsAt: number;

  constructor(label: string, remaining: number, resetsAt: number) {
    this.label = label;
    this.remaining = remaining;
    this.resetsAt = resetsAt;
  }
}

class QuotaDetailGroup {
  name: string = '';
  windows: QuotaDetailWindow[] = [];
}

interface QuotaRingBinding {
  groupName: string;
  window: QuotaDetailWindow;
  key: string;
}

// Same remaining-percent boundaries as maker-shared/src/quotaLevel.ts.
const QUOTA_WARN_REMAINING_PERCENT = 30;
const QUOTA_CRIT_REMAINING_PERCENT = 10;
const USAGE_SCOPE_CHIP_HEIGHT = 32;

function quotaWindowLabel(label: string): string {
  return label.toLowerCase() === 'weekly' ? '7d' : label;
}

function quotaWindowOrder(label: string): number {
  return label.toLowerCase() === '5h' ? 0 : label.toLowerCase() === '7d' ? 1 : 2;
}

/** Same snapshot / grouping as iOS. Only visible openings and reconnects read the computer. */
@Component
export struct UsageDashboardPanel {
  @Prop @Watch('contextChanged') active: boolean = false;
  @Prop formId: string = '';
  @Prop splitPane: boolean = false;
  @Prop backLabel: string = '';
  onBack: () => void = (): void => {};
  scroller: Scroller = new Scroller();
  @State private rangeIndex: number = 0;
  @State private pickedDay: number = -1;
  @State private modelKey: string = '';
  @State private quotaSelections: QuotaSelection[] = [];
  @State private otherExpanded: boolean = false;
  @State private expandedQuota: string = '';
  @State private quotaWarningId: string = '';
  @State private quotaResetPopupId: string = '';
  @State private chartRows: UsageSeries[] = [];
  @State private summary: UsageTotals = new UsageTotals();
  @State private graphMax: number = 1;
  @State private snapshot: UsageSnapshot | null = null;
  @State private pluginQuotaRows: PluginQuotaRow[] = [];
  @State private computers: UsageComputer[] = [];
  @State private selectedScope: string = USAGE_ALL_SCOPE;
  @State private allView: AllComputersUsageView = new AllComputersUsageView();
  private computerStates: Map<string, UsageComputerState> = new Map<string, UsageComputerState>();
  @State private cardRevision: number = 0;
  private pluginDeviceId: string = '';
  private pluginReadGeneration: number = 0;
  private pluginOpeningPending: boolean = false;
  private wasActive: boolean = false;
  @State private deviceName: string = '';
  @State private loading: boolean = false;
  @State private issue: string = '';
  @State private now: number = Date.now();
  @State private quotaGridWidth: number = 232;
  @State private chartWidth: number = 320;
  private mounted: boolean = false;
  private identity: string = '';
  private generation: number = 0;
  private request: boolean = false;
  private candidateKey: string = '';
  private reloadRequested: boolean = false;
  private timer: number = -1;
  private unsubs: Array<() => void> = [];

  private currentCandidateKey(): string {
    return usageCandidates(AppServices.instance.tasks.usageDevices, '')
      .map((device: PresenceSnapshot): string => device.deviceId).sort().join(':');
  }

  private syncComputers(): void {
    const next = usageComputers(AppServices.instance.tasks.usageDevices, this.computers);
    const key = (rows: UsageComputer[]): string => rows.map((row: UsageComputer): string => row.id + '=' + row.name).join('|');
    if (key(next) === key(this.computers)) return;
    const previous = this.computers;
    this.computers = next;
    const ids = new Set<string>(next.map((row: UsageComputer): string => row.id));
    if (previous.some((row: UsageComputer): boolean => !ids.has(row.id))) {
      this.generation++;
      this.computerStates.forEach((_state: UsageComputerState, id: string): void => {
        if (!ids.has(id)) this.computerStates.delete(id);
      });
      this.selectedScope = this.currentScope();
      this.clearPluginQuota();
      if (this.request) this.reloadRequested = true;
    }
    if (previous.length > 0) this.applyComputerStates(false, (): boolean => false);
  }

  private multiComputer(): boolean {
    return usageScopeSwitcherVisible(this.computers);
  }

  private currentScope(): string {
    return effectiveUsageScope(this.computers, this.selectedScope);
  }

  aboutToAppear(): void {
    this.mounted = true;
    this.syncComputers();
    this.candidateKey = this.currentCandidateKey();
    this.unsubs.push(AppServices.instance.auth.onChanged(() => this.contextChanged()));
    this.unsubs.push(AppServices.instance.tasks.onChanged(() => {
      this.syncIdentity();
      this.syncComputers();
      const key = this.currentCandidateKey();
      if (key === this.candidateKey) return;
      this.candidateKey = key;
      if (this.active) this.contextChanged();
    }));
    this.unsubs.push(AppServices.instance.onStatus((status: string): void => {
      this.syncIdentity();
      if (status === 'online' && this.active) void this.refresh();
    }));
    this.contextChanged();
  }
  aboutToDisappear(): void {
    this.mounted = false; this.generation++; this.pluginReadGeneration++;
    this.unsubs.forEach((unsubscribe: () => void): void => unsubscribe()); this.unsubs = [];
    if (this.timer >= 0) clearInterval(this.timer);
    this.timer = -1;
  }
  private text(key: string, ...args: Array<string | number>): string {
    return harmonyV12String(this.getUIContext().getHostContext(), key, ...args);
  }
  private syncIdentity(): void {
    const identity = `${AppServices.instance.auth.sessionEpoch}:${RelayRoute.instance.generation}`;
    if (identity === this.identity) return;
    this.identity = identity; this.generation++;
    this.snapshot = null; this.deviceName = ''; this.issue = '';
    this.computers = [];
    this.computerStates = new Map<string, UsageComputerState>();
    this.allView = new AllComputersUsageView();
    this.quotaSelections = []; this.otherExpanded = false;
    this.selectedScope = USAGE_ALL_SCOPE;
    this.pickedDay = -1; this.modelKey = ''; this.expandedQuota = ''; this.quotaWarningId = ''; this.rebuildUsage();
    this.quotaResetPopupId = '';
    this.clearPluginQuota();
    this.pluginOpeningPending = this.active;
    if (this.request) this.reloadRequested = true;
  }
  private contextChanged(): void {
    if (!this.mounted) return;
    this.candidateKey = this.currentCandidateKey();
    this.syncIdentity();
    if (this.timer >= 0) clearInterval(this.timer);
    this.timer = -1;
    if (!this.active) {
      this.wasActive = false;
      this.pluginOpeningPending = false;
      this.generation++;
      this.clearPluginQuota();
      return;
    }
    if (!this.wasActive) this.pluginOpeningPending = true;
    this.wasActive = true;
    this.now = Date.now();
    // Countdown only; never a network poll.
    this.timer = setInterval(() => { this.now = Date.now(); }, 60000);
    if (this.request) this.reloadRequested = true;
    else void this.refresh();
  }
  private async refresh(manual: boolean = false): Promise<void> {
    if (!this.mounted || !this.active || this.request) return;
    this.syncIdentity();
    this.syncComputers();
    if (this.multiComputer()) {
      await this.refreshAllComputers(manual);
      return;
    }
    const loadPlugins = manual || this.pluginOpeningPending;
    this.pluginOpeningPending = false;
    if (loadPlugins) this.clearPluginQuota();
    const generation = this.generation;
    const epoch = AppServices.instance.auth.sessionEpoch;
    const route = RelayRoute.instance.generation;
    const started = AppServices.instance.usageCards?.beginRead(this.computers.map((row: UsageComputer): string => row.id)) ?? 0;
    const results = new Map<string, UsageComputerState>();
    const current = (): boolean => this.mounted && this.active && generation === this.generation
      && epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation;
    this.request = true; this.loading = true; this.issue = '';
    try {
      const result = await readUsageDashboard(AppServices.instance.client,
        AppServices.instance.tasks.usageDevices, '', current, '', (id: string): Promise<void> => AppServices.instance.openLink(id));
      if (!current()) return;
      this.issue = result.issue;
      if (result.snapshot !== null) {
        if (this.pickedDay >= 0 && this.snapshot?.days[this.pickedDay]?.date !== result.snapshot.days[this.pickedDay]?.date) {
          this.pickedDay = -1;
        }
        this.snapshot = result.snapshot; this.deviceName = result.deviceName;
        this.rebuildUsage();
        if (this.pluginDeviceId && this.pluginDeviceId !== result.deviceId) this.clearPluginQuota();
        if (loadPlugins && AppServices.instance.appInForeground) {
          this.pluginDeviceId = result.deviceId;
          void this.readPluginQuota(result.deviceId, manual, current);
        }
      } else {
        this.clearPluginQuota();
        if (result.issue === 'unsupported') {
          this.snapshot = null;
          this.deviceName = '';
        }
      }
      if (result.snapshot || result.issue === 'unsupported') {
        const state = new UsageComputerState(); state.kind = result.snapshot ? 'snapshot' : 'update-desktop';
        state.deviceName = result.deviceName; state.snapshot = result.snapshot; state.receivedAtMs = Date.now();
        this.computerStates.set(result.deviceId, state);
        results.set(result.deviceId, state);
        this.publishCards(results, epoch, started, current);
      }
      this.now = Date.now();
    } catch (_error) {
      if (current()) this.issue = 'unavailable';
    } finally {
      this.request = false;
      if (this.mounted) this.loading = false;
      if (this.reloadRequested) { this.reloadRequested = false; if (this.mounted && this.active) void this.refresh(); }
    }
  }
  private publishCards(results: Map<string, UsageComputerState>, epoch: number, started: number, current: () => boolean): void {
    if (!results.size) return;
    void AppServices.instance.syncUsageCards(results, epoch, started).then((): void => {
      if (current()) this.cardRevision++;
    }).catch((): void => { hilog.warn(0, 'CindyUsage', 'usage card sync failed'); });
  }
  private async refreshAllComputers(manual: boolean): Promise<void> {
    const loadPlugins = manual || this.pluginOpeningPending;
    this.pluginOpeningPending = false;
    if (loadPlugins) this.clearPluginQuota();
    const generation = this.generation;
    const epoch = AppServices.instance.auth.sessionEpoch;
    const route = RelayRoute.instance.generation;
    const started = AppServices.instance.usageCards?.beginRead(this.computers.map((row: UsageComputer): string => row.id)) ?? 0;
    const results = new Map<string, UsageComputerState>();
    const current = (): boolean => this.mounted && this.active && generation === this.generation
      && epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation;
    this.request = true; this.loading = true; this.issue = '';
    try {
      await readAllComputersUsage(AppServices.instance.client, AppServices.instance.tasks.usageDevices,
        '', current, (deviceId: string, state: UsageComputerState): void => {
          results.set(deviceId, state);
          this.computerStates.set(deviceId, state);
          this.applyComputerStates(false, current);
        }, (id: string): Promise<void> => AppServices.instance.openLink(id));
      if (!current()) return;
      this.applyComputerStates(loadPlugins, current);
      this.publishCards(results, epoch, started, current);
      this.now = Date.now();
    } catch (_error) {
      if (current()) this.issue = 'unavailable';
    } finally {
      this.request = false;
      if (this.mounted) this.loading = false;
      if (this.reloadRequested) { this.reloadRequested = false; if (this.mounted && this.active) void this.refresh(); }
    }
  }

  private applyComputerStates(loadPlugins: boolean, current: () => boolean): void {
    this.allView = buildAllComputersUsageView(this.computers, this.computerStates);
    const scope = this.currentScope();
    const previousDays = this.snapshot?.days ?? [];
    if (scope === USAGE_ALL_SCOPE) {
      this.snapshot = this.allView.tokenSnapshot;
      this.deviceName = this.allView.tokenDeviceName;
      this.clearPluginQuota();
    } else {
      const state = this.computerStates.get(scope);
      this.snapshot = state?.snapshot ?? null;
      this.deviceName = this.computers.find((computer: UsageComputer): boolean => computer.id === scope)?.name
        || state?.deviceName || '';
      if (this.snapshot !== null && loadPlugins && AppServices.instance.appInForeground) {
        this.pluginDeviceId = scope;
        void this.readPluginQuota(scope, false, current);
      } else if (this.pluginDeviceId && this.pluginDeviceId !== scope) {
        this.clearPluginQuota();
      }
    }
    if (this.pickedDay >= 0 && previousDays[this.pickedDay]?.date !== this.snapshot?.days[this.pickedDay]?.date) {
      this.pickedDay = -1;
    }
    this.rebuildUsage();
  }

  private selectScope(scope: string): void {
    if (scope === this.currentScope()) return;
    this.otherExpanded = false;
    this.selectedScope = scope; this.issue = '';
    this.pickedDay = -1; this.quotaWarningId = ''; this.quotaResetPopupId = '';
    this.modelKey = '';
    this.expandedQuota = '';
    this.clearPluginQuota();
    const generation = this.generation;
    const epoch = AppServices.instance.auth.sessionEpoch;
    const route = RelayRoute.instance.generation;
    this.applyComputerStates(true, (): boolean => this.mounted && this.active && generation === this.generation
      && epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation);
  }

  private scopeState(): UsageComputerState | undefined {
    return this.computerStates.get(this.currentScope());
  }

  private balanceLabel(item: UsageBalanceItem): string {
    const title = item.source.detail?.title || item.source.name;
    return item.disambiguateDevice && item.deviceName ? `${title} · ${item.deviceName}` : title;
  }

  private computerNames(rows: UsageComputer[]): string {
    return rows.map((row: UsageComputer): string => row.name || this.text('v134_unnamed_computer')).join(' · ');
  }

  private clearPluginQuota(): void {
    this.pluginDeviceId = '';
    this.pluginReadGeneration++;
    this.pluginQuotaRows = [];
  }

  private async readPluginQuota(deviceId: string, manual: boolean, panelCurrent: () => boolean): Promise<void> {
    const app = AppServices.instance;
    const generation = ++this.pluginReadGeneration;
    const current = (): boolean => panelCurrent() && this.pluginReadGeneration === generation
      && app.appInForeground && this.pluginDeviceId === deviceId;
    const engines = await app.pluginEngines.load(deviceId, manual);
    const rows: PluginQuotaRow[] = [];
    for (const engine of engines) {
      if (!current()) return;
      if (!engine.reportsUsage) continue;
      const usage = await app.pluginEngines.readUsage(deviceId, engine.providerId);
      if (!current()) return;
      if (usage === null) continue;
      const row = new PluginQuotaRow();
      row.engine = engine;
      row.usage = usage;
      rows.push(row);
      this.pluginQuotaRows = rows.slice();
    }
  }

  private data(): UsageSnapshot { return this.snapshot ?? new UsageSnapshot(); }
  private accounts(owner: UsageSnapshot = this.data()): UsageSource[] { return owner.sources.filter((s: UsageSource): boolean => s.kind === 'subscription'); }
  private rangeStart(): number {
    return usageRangeStart(this.data(), [1, 7, 30][this.rangeIndex]);
  }
  private rebuildUsage(): void {
    const snapshot = this.data();
    const start = this.pickedDay >= 0 ? this.pickedDay : this.rangeStart();
    const end = this.pickedDay >= 0 ? start + 1 : snapshot.days.length;
    const series = usageChartSeries(snapshot, this.text('usage_other'), start, end,
      this.text('v165_usage_plugin'), this.text('v165_usage_missing'));
    const filter = usageHasModels(snapshot) ? series.find((row: UsageSeries): boolean => row.key === this.modelKey) : undefined;
    if (filter === undefined) this.modelKey = '';
    this.chartRows = series;
    this.summary = usageTotals(snapshot, start, end, filter);
    const displayed = filter === undefined ? series : [filter];
    this.graphMax = Math.max(1, ...snapshot.days.map((_day: UsageDay, index: number): number =>
      displayed.reduce((sum: number, row: UsageSeries): number => sum + (row.values[index] ?? 0), 0)));
  }
  private chartSeries(): UsageSeries[] {
    return this.chartRows.filter((row: UsageSeries): boolean => !this.modelKey || row.key === this.modelKey).reverse();
  }
  private dayActive(index: number): boolean {
    return this.pickedDay >= 0 ? this.pickedDay === index : index >= this.rangeStart();
  }
  private rangeLabels(): string[] {
    const locale = this.data().locale.toLowerCase();
    if (locale.startsWith('zh')) return [this.text('usage_today'), '近 7 天', '近 30 天'];
    return [this.text('usage_today'), 'Last 7 days', 'Last 30 days'];
  }
  private usageCopy(key: string): string {
    const locale = this.data().locale.toLowerCase();
    if (key === 'models') {
      if (locale.startsWith('zh')) return '僅顯示近 30 天常用模型，其餘合併為其他';
      return 'Shows top models from the last 30 days. The rest are grouped as Other.';
    }
    if (key === 'unused') {
      if (locale.startsWith('zh')) return '依目前用量，重置時可能仍有剩餘額度';
      return 'Some quota may remain at reset at the current pace.';
    }
    if (locale.startsWith('zh')) return '窗口 ' + key;
    return 'Window ' + key;
  }
  private today(): UsageDay { const days = this.data().days; return days[days.length - 1] ?? new UsageDay(); }
  private rangeCaption(): string {
    if (this.pickedDay >= 0) return this.data().days[this.pickedDay]?.date ?? '';
    const end = this.today().date;
    const start = this.data().days[this.rangeStart()]?.date ?? '';
    return start && start !== end ? start + ' – ' + end : end;
  }
  private todayLabel(): string {
    const date = new Date(this.now);
    const local = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
    return this.today().date && this.today().date !== local ? this.today().date : this.text('usage_today');
  }
  private modelRowDetail(series: UsageSeries): string {
    const estimate = this.showModelEstimates() && series.estimated !== null
      ? this.text('usage_estimated') + ' ' + this.money(series.estimated) : '';
    return [series.harness, estimate].filter((part: string): boolean => part.length > 0).join(' · ');
  }
  private showModelEstimates(): boolean {
    return this.chartRows.some((row: UsageSeries): boolean => (!this.modelKey || row.key === this.modelKey) && row.hasEstimate);
  }
  private money(value: number): string { return this.data().moneySymbol + value.toFixed(2); }
  private stale(): boolean { return this.snapshotStale(this.data()); }
  private snapshotStale(d: UsageSnapshot): boolean { return this.now - (d.updatedAtMs || d.generatedAtMs) >= 3600000; }
  // P2-13: data-series colors are not action colors. Keep legend and chart on the same mapping.
  private tint(series: UsageSeries): Resource {
    if (series.other) return $r('app.color.usage_chart_other');
    const colors: Resource[] = [$r('app.color.usage_chart_teal'), $r('app.color.usage_chart_pink'),
      $r('app.color.usage_chart_purple'), $r('app.color.usage_chart_blue'), $r('app.color.usage_chart_amber')];
    return colors[series.colorIndex % colors.length];
  }
  private quotaLevelTint(level: string): Resource {
    return level === 'error' ? $r('app.color.danger') : level === 'warn'
      ? $r('app.color.warn') : $r('app.color.usage_quota_plenty');
  }
  private quotaTint(source: UsageSource): Resource {
    return this.quotaLevelTint(source.level);
  }
  private quotaRingTint(remaining: number): Resource {
    return this.quotaLevelTint(remaining <= QUOTA_CRIT_REMAINING_PERCENT ? 'error'
      : remaining <= QUOTA_WARN_REMAINING_PERCENT ? 'warn' : 'normal');
  }
  private notice(): string { return this.text(this.issue === 'offline' ? 'usage_offline'
    : this.issue === 'unsupported' ? 'usage_unsupported' : 'usage_unavailable'); }

  @State private pullRefreshing: boolean = false;

  private async pullRefresh(): Promise<void> {
    if (this.pullRefreshing || this.loading) return;
    this.pullRefreshing = true;
    try {
      await this.refresh(true);
      if (this.mounted && this.active && this.issue) uiToast(this.getUIContext(), this.notice());
    } catch (_error) {
      if (this.mounted && this.active) uiToast(this.getUIContext(), this.text('usage_unavailable'));
    } finally {
      this.pullRefreshing = false;
    }
  }

  @Builder
  dashboardTitleBar() {
    Row({ space: 4 }) {
      Text($r('app.string.usage_title')).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary')).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      UiIconButton({ label: this.text(this.loading ? 'usage_loading' : 'usage_refresh'),
        glyph: $r('sys.symbol.arrow_clockwise'), floating: true,
        actionEnabled: !this.loading, onAction: () => void this.refresh(true) })
      UiIconButton({ label: this.backLabel, glyph: $r('sys.symbol.chevron_left'),
        floating: true, onAction: () => this.onBack() })
    }.width('100%').height('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
  }

  build() {
    HdsNavigation() {
      Refresh({ refreshing: this.pullRefreshing }) {
        Scroll(this.scroller) {
          Column({ space: 18 }) {
            if (this.formId) {
              UsageCardOptions({ formId: this.formId, updated: this.cardRevision })
            }
            if (this.multiComputer()) {
              this.scopeSwitcher()
            }
            if (this.multiComputer() && this.currentScope() === USAGE_ALL_SCOPE) {
              this.allComputersBody()
            } else if (this.multiComputer() && this.snapshot === null) {
              this.computerEmptyState(this.scopeState()?.kind === 'update-desktop', this.scopeState() === undefined)
            } else {
              Text(this.deviceName).fontSize(UI_FONT_BODY).fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary')).maxLines(2).width('100%')
              if (this.issue) {
                UiInlineError({ message: this.notice() })
              }
              if (this.snapshot !== null) {
                if (this.accounts().length > 0 || this.data().routing.length > 0 || this.pluginQuotaRows.length > 0) this.quotaCard()
                this.tokenCard()
                if (this.data().updatedAtMs || this.data().generatedAtMs) {
                  Text(this.text('usage_updated') + ' ' + new Date(this.data().updatedAtMs || this.data().generatedAtMs).toLocaleString())
                    .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary')).width('100%')
                }
              } else if (this.loading) {
                LoadingProgress().width(32).height(32).margin({ top: 48 })
              }
            }
          }
          .width('100%').constraintSize({ maxWidth: 860 })
          .padding({ left: 20, right: 20, top: 12, bottom: 112 })
        }
        .width('100%').height('100%').clip(false).scrollBar(BarState.Auto)
        .backgroundColor($r('app.color.bg_page'))
      }
      .onRefreshing((): void => { void this.pullRefresh(); }).width('100%').height('100%').clip(false)
    }
    .titleBar({
      enableComponentSafeArea: true,
      style: {
        scrollEffectOpts: {
          enableScrollEffect: !this.splitPane,
          scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(20),
        },
        originalStyle: { contentStyle: { titleStyle: { mainTitleColor: $r('sys.color.font_primary') } } },
        scrollEffectStyle: { contentStyle: { titleStyle: { mainTitleColor: $r('sys.color.font_primary') } } },
        blurStrategy: BlurStrategy.ADAPTIVE,
        thermoCtrl: true,
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE,
        },
      },
      content: {
        title: { mainTitle: '' },
        stackBuilder: (): void => this.dashboardTitleBar(),
      },
    })
    .hideBackButton(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .bindToScrollable([this.scroller])
    .width('100%').height('100%').clip(false)
    .backgroundColor(this.splitPane ? Color.Transparent : $r('app.color.bg_page'))
  }

  @Builder
  scopeChip(scope: string, label: string, quotaKey: string = '', quotaTab: string = '') {
    Button({ type: ButtonType.Normal }) {
      Text(label)
        .fontSize(UI_FONT_SECONDARY)
        .fontWeight((quotaKey ? scope === quotaTab : scope === this.currentScope()) ? FontWeight.Medium : FontWeight.Regular)
        .fontColor((quotaKey ? scope === quotaTab : scope === this.currentScope()) ? $r('app.color.chat_cta_text') : $r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 160 })
        .height(USAGE_SCOPE_CHIP_HEIGHT)
        .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP })
        .borderRadius(UI_RADIUS_PILL)
        .backgroundColor((quotaKey ? scope === quotaTab : scope === this.currentScope()) ? $r('app.color.chat_cta') : $r('app.color.bg_chip'))
    }
    .height(UI_TOUCH_TARGET_MIN)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .clickEffect(UI_CLICK_EFFECT)
    .accessibilitySelected(quotaKey ? scope === quotaTab : scope === this.currentScope())
    .onClick(() => {
      if (quotaKey) this.selectQuota(quotaKey, scope, []);
      else this.selectScope(scope);
    })
  }

  @Builder
  scopeSwitcher() {
    Scroll() {
      Row({ space: UI_SPACE_INLINE }) {
        this.scopeChip(USAGE_ALL_SCOPE, this.text('v143_ui_usage_all_computers'))
        ForEach(this.computers, (computer: UsageComputer) => {
          this.scopeChip(computer.id, computer.name || this.text('v134_unnamed_computer'))
        }, (computer: UsageComputer) => computer.id + ':' + computer.name)
      }
      .constraintSize({ minWidth: '100%' })
      .justifyContent(FlexAlign.Start)
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .accessibilityText(this.text('v143_ui_usage_scope'))
  }

  @Builder
  computerEmptyState(outdated: boolean, pending: boolean) {
    if (pending && this.loading) {
      LoadingProgress().width(32).height(32).margin({ top: 48 })
    } else if (outdated) {
      UiEmptyState({ heading: this.text('v143_ui_usage_update_title'), message: this.text('v143_ui_usage_update_copy') })
    } else {
      UiEmptyState({ heading: this.text('v143_ui_usage_waiting_title'), message: this.text('v143_ui_usage_waiting_copy') })
    }
  }

  @Builder
  allComputersBody() {
    if (this.allView.snapshotCount > 0) {
      if (this.allView.planSections.length > 0 || this.allView.outdatedDevices.length > 0
        || this.allView.waitingDevices.length > 0) {
        this.allPlansCard()
      }
      this.tokenCard()
      if (this.allView.balances.length > 0) {
        Column({ space: UI_SPACE_TIGHT }) {
          ForEach(this.allView.balances, (item: UsageBalanceItem) => {
            Row({ space: UI_SPACE_INLINE }) {
              Text(this.balanceLabel(item)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              Text(item.source.value || item.source.label).fontSize(UI_FONT_SECONDARY)
                .fontColor($r('app.color.text_secondary')).maxLines(1)
            }.width('100%').constraintSize({ minHeight: 28 })
          }, (item: UsageBalanceItem) => JSON.stringify([item.key, item.source.value, item.source.label, this.balanceLabel(item)]))
        }.width('100%')
      }
      if (this.allView.latestUpdatedAtMs > 0) {
        Text(this.text('usage_updated') + ' ' + new Date(this.allView.latestUpdatedAtMs).toLocaleString())
          .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary')).width('100%')
      }
    } else if (this.loading) {
      LoadingProgress().width(32).height(32).margin({ top: 48 })
    } else {
      this.computerEmptyState(this.allView.outdatedDevices.length > 0 && this.allView.waitingDevices.length === 0, false)
    }
  }

  @Builder
  allPlansCard() {
    UiCard({ inset: UI_SPACE_PAGE }) {
      Column({ space: UI_SPACE_GROUP }) {
        Text($r('app.string.usage_plans')).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).width('100%')
        ForEach(this.allView.planSections, (section: UsageComputerPlanSection, index: number) => {
          Column({ space: UI_SPACE_GROUP }) {
            if (index > 0) {
              Divider().color($r('app.color.border'))
            }
            Row({ space: UI_SPACE_INLINE }) {
              Text(section.deviceName || this.text('v134_unnamed_computer')).fontSize(UI_FONT_SECONDARY)
                .fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              if (this.snapshotStale(section.snapshot)) {
                Text($r('app.string.usage_stale')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.warn'))
              }
            }.width('100%')
            this.quotaGrid(section.sources, section.snapshot, section.deviceId + ':')
          }.width('100%').alignItems(HorizontalAlign.Start)
        }, (section: UsageComputerPlanSection) => JSON.stringify([section.deviceId, section.deviceName,
          section.sources.map((source: UsageSource): string => source.id), section.snapshot.generatedAtMs, section.snapshot.updatedAtMs]))
        if (this.allView.outdatedDevices.length > 0 || this.allView.waitingDevices.length > 0) {
          Column({ space: UI_SPACE_TIGHT }) {
            if (this.allView.planSections.length > 0) {
              Divider().color($r('app.color.border'))
            }
            if (this.allView.outdatedDevices.length > 0) {
              Text(this.text('v143_ui_usage_outdated_notice', this.computerNames(this.allView.outdatedDevices)))
                .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).width('100%')
            }
            if (this.allView.waitingDevices.length > 0) {
              Text(this.text('v143_ui_usage_waiting_notice', this.computerNames(this.allView.waitingDevices)))
                .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).width('100%')
            }
          }.width('100%')
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }

  private selectQuota(key: string, tab: string, path: string[]): void {
    const selection = new QuotaSelection();
    selection.key = key; selection.tab = tab; selection.path = path;
    this.quotaSelections = this.quotaSelections.filter((entry: QuotaSelection): boolean => entry.key !== key).concat([selection]);
    this.expandedQuota = '';
  }

  private quotaView(sources: UsageSource[], owner: UsageSnapshot, key: string): QuotaView {
    const view = new QuotaView();
    const selection = this.quotaSelections.find((entry: QuotaSelection): boolean => entry.key === key);
    view.tabs = usageQuotaTabs(owner, sources);
    const tab = view.tabs.find((row: UsageQuotaTab): boolean => row.id === selection?.tab)
      ?? view.tabs.find((row: UsageQuotaTab): boolean => row.id === owner.defaultScope) ?? view.tabs[0];
    view.rows = tab?.sources ?? sources;
    view.tab = tab?.id ?? '';
    if (selection !== undefined && selection.tab === view.tab) {
      for (const id of selection.path) {
        const next = view.rows.find((row: UsageSource): boolean => row.id === id);
        if (!next || !next.children.length) break;
        view.parent = next; view.path.push(id); view.rows = next.children;
      }
    }
    return view;
  }

  @Builder
  quotaGrid(sources: UsageSource[], owner: UsageSnapshot, keyPrefix: string) {
    ForEach([this.quotaView(sources, owner, keyPrefix)], (view: QuotaView) => {
      if (view.tabs.length > 1) {
        Scroll() {
          Row({ space: UI_SPACE_INLINE }) {
            ForEach(view.tabs, (tab: UsageQuotaTab) => {
              this.scopeChip(tab.id, tab.label, keyPrefix, view.tab)
            }, (tab: UsageQuotaTab) => tab.id)
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start)
      }
      if (view.parent !== null) {
        Row() {
          UiIconButton({ label: this.backLabel, glyph: $r('sys.symbol.chevron_left'),
            onAction: (): void => this.selectQuota(keyPrefix, view.tab, view.path.slice(0, -1)) })
          Text(view.parent?.title || view.parent?.name).layoutWeight(1).fontColor($r('app.color.text_primary'))
          Text((view.parent?.value ?? '') + (view.parent?.unit ?? '')).fontColor($r('app.color.text_secondary'))
        }.width('100%')
      }
      this.quotaRows(view.rows, owner, keyPrefix, view)
    }, (view: QuotaView) => JSON.stringify([keyPrefix, view.tab, view.path, owner.generatedAtMs, owner.updatedAtMs]))
  }

  @Builder
  quotaRows(sources: UsageSource[], owner: UsageSnapshot, keyPrefix: string, view: QuotaView) {
    GridRow({ columns: this.quotaColumnCount(sources.length), gutter: { y: 12 } }) {
      ForEach(sources, (source: UsageSource) => {
        GridCol({ span: 1 }) {
          this.quotaColumn({ source: source, compact: this.quotaGridWidth / this.quotaColumnCount(sources.length) < 100,
            group: sources, owner: owner, expandKey: keyPrefix + source.id,
            onOpen: (row: UsageSource): void => this.selectQuota(keyPrefix, view.tab, view.path.concat([row.id])) })
        }
      }, (source: UsageSource) => JSON.stringify([keyPrefix, source.id, owner.generatedAtMs, owner.updatedAtMs]))
    }.width('100%').alignItems(ItemAlign.Start)
      .onAreaChange((_old: Area, area: Area) => {
        const width = Number(area.width);
        if (width > 0 && width !== this.quotaGridWidth) this.quotaGridWidth = width;
      })
    ForEach(sources, (source: UsageSource) => {
      if (this.expandedQuota === keyPrefix + source.id && source.detail !== null) {
        this.quotaDetails(source)
      }
    }, (source: UsageSource) => JSON.stringify(['detail', keyPrefix, source.id, owner.generatedAtMs, owner.updatedAtMs]))
  }

  private quotaColumnCount(count: number): number {
    if (count <= 3) return Math.max(1, Math.min(count, Math.floor(this.quotaGridWidth / 64)));
    // Mobile balances rows based on the available width, up to six columns.
    const maxColumns = Math.max(1, Math.min(6, Math.floor(this.quotaGridWidth / 82)));
    return Math.ceil(count / Math.ceil(count / maxColumns));
  }

  @Builder
  quotaCard() {
    UiCard({ inset: UI_SPACE_PAGE }) {
      Column({ space: UI_SPACE_GROUP }) {
        Row() {
          Text($r('app.string.usage_plans')).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary')).layoutWeight(1)
          if (this.stale()) Text($r('app.string.usage_stale')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.warn'))
        }.width('100%')
        ForEach([this.data()], (owner: UsageSnapshot) => {
          if (this.accounts(owner).length > 0 || owner.routing.length > 0) {
            this.quotaGrid(this.accounts(owner), owner, this.currentScope() + ':')
          }
        }, (owner: UsageSnapshot) => JSON.stringify([this.currentScope(), owner.generatedAtMs, owner.updatedAtMs]))
        ForEach(this.pluginQuotaRows, (row: PluginQuotaRow) => {
          this.pluginQuotaRow(row)
        }, (row: PluginQuotaRow) => this.currentScope() + ':' + row.engine.providerId)
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
  private pluginQuotaGroups(row: PluginQuotaRow): QuotaDetailGroup[] {
    const groups = new Map<string, QuotaDetailGroup>();
    for (const window of row.usage.windows) {
      const separator = window.label.lastIndexOf(' · ');
      const name = separator < 0 ? row.engine.name : window.label.slice(0, separator);
      const label = quotaWindowLabel(separator < 0 ? window.label : window.label.slice(separator + 3));
      let group = groups.get(name);
      if (group === undefined) {
        group = new QuotaDetailGroup();
        group.name = name;
        groups.set(name, group);
      }
      group.windows.push(new QuotaDetailWindow(label, window.remainingPercent, window.resetsAt));
    }
    return Array.from(groups.values(), (group: QuotaDetailGroup): QuotaDetailGroup => {
      group.windows.sort((a: QuotaDetailWindow, b: QuotaDetailWindow): number =>
        quotaWindowOrder(a.label) - quotaWindowOrder(b.label));
      return group;
    });
  }

  private accountQuotaGroup(source: UsageSource): QuotaDetailGroup {
    const group = new QuotaDetailGroup();
    group.name = source.detail?.title || source.name;
    const windows = source.detail?.windows ?? [];
    group.windows = windows.map((window: UsageWindow, index: number): QuotaDetailWindow => {
      const remaining = window.fraction * 100;
      const percentSuffix = ' ' + this.quotaPercent(remaining);
      // The account legend already appends the percentage. The reset on the source is only for the primary window.
      const label = window.label.endsWith(percentSuffix) ? window.label.slice(0, -percentSuffix.length) : window.label;
      return new QuotaDetailWindow(quotaWindowLabel(label || this.usageCopy(String(index + 1))), remaining,
        windows.length === 1 ? source.resetsAtMs : 0);
    }).sort((a: QuotaDetailWindow, b: QuotaDetailWindow): number => quotaWindowOrder(a.label) - quotaWindowOrder(b.label));
    return group;
  }

  private quotaPercent(remaining: number): string { return String(Math.round(remaining)) + '%'; }

  @Builder
  quotaRingContent(window: QuotaDetailWindow) {
    Column({ space: 2 }) {
      Stack() {
        Progress({ value: window.remaining, total: 100, type: ProgressType.Ring })
          .width(36).height(36).style({ strokeWidth: 2 })
          .color(this.quotaRingTint(window.remaining)).backgroundColor($r('app.color.border'))
        Text(this.quotaPercent(window.remaining)).fontSize(UI_FONT_CAPTION_SMALL)
          .fontColor($r('app.color.text_primary')).maxLines(1)
      }
      Text(window.label).width('100%').fontSize(UI_FONT_CAPTION_SMALL).fontColor($r('app.color.text_secondary'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
    }.width(52).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).justifyContent(FlexAlign.Center)
  }

  private quotaRingA11y(group: string, window: QuotaDetailWindow): string {
    return harmonyV12String(this.getUIContext().getHostContext(), 'v131_usage_remaining',
      group + ' · ' + window.label, this.quotaPercent(window.remaining));
  }

  @Builder
  quotaRing($$: QuotaRingBinding) {
    if ($$.window.resetsAt > 0) {
      Button({ type: ButtonType.Normal }) {
        this.quotaRingContent($$.window)
      }.padding(0).backgroundColor(Color.Transparent).accessibilityGroup(true)
        .accessibilityText(this.quotaRingA11y($$.groupName, $$.window))
        .onClick((): void => { this.quotaResetPopupId = $$.key; })
        .bindPopup(this.quotaResetPopupId === $$.key, {
          message: harmonyV12String(this.getUIContext().getHostContext(), 'v131_usage_reset',
            new Date($$.window.resetsAt).toLocaleString()),
          placement: Placement.Bottom,
          autoCancel: true,
          onStateChange: (event): void => {
            if (!event.isVisible && this.quotaResetPopupId === $$.key) this.quotaResetPopupId = '';
          },
        })
    } else {
      Column() {
        this.quotaRingContent($$.window)
      }.accessibilityGroup(true).accessibilityText(this.quotaRingA11y($$.groupName, $$.window))
    }
  }

  @Builder
  quotaDetailGroup(group: QuotaDetailGroup, sourceId: string) {
    Row({ space: 8 }) {
      Text(group.name).layoutWeight(1).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (group.windows.length > 0) {
        Scroll() {
          Row({ space: 4 }) {
            ForEach(group.windows, (window: QuotaDetailWindow, index: number) => {
              this.quotaRing({ groupName: group.name, window: window, key: JSON.stringify([sourceId, group.name, index]) })
            }, (window: QuotaDetailWindow, index: number) => JSON.stringify([window.label, window.remaining, window.resetsAt, index]))
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).constraintSize({ maxWidth: '65%' })
      }
    }.width('100%').alignItems(VerticalAlign.Center)
  }

  @Builder
  pluginQuotaRow(row: PluginQuotaRow) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        PluginEngineMark({ iconDataUrl: row.engine.iconDataUrl, markSize: 24 })
        Text(row.engine.name).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      }.width('100%').alignItems(VerticalAlign.Center)
      ForEach(this.pluginQuotaGroups(row), (group: QuotaDetailGroup) => {
        this.quotaDetailGroup(group, 'plugin:' + row.engine.providerId)
      }, (group: QuotaDetailGroup) => JSON.stringify(group))
      ForEach(row.usage.balances, (balance: PluginUsageBalance) => {
        Text(balance.amount + ' ' + balance.currency).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      }, (balance: PluginUsageBalance, index: number) => balance.currency + ':' + String(index))
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  quotaDetails(source: UsageSource) {
    Column({ space: 8 }) {
      this.quotaDetailGroup(this.accountQuotaGroup(source), 'account:' + source.id)
      if (source.detail?.plan) {
        Text(source.detail?.plan ?? '').fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(12)
      .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_CONTENT)
  }

  @Builder
  quotaWarning(source: UsageSource) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph($r('sys.symbol.exclamationmark_circle')).fontSize('16vp').fontColor([$r('app.color.warn')])
    }.width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).padding(0).backgroundColor(Color.Transparent).flexShrink(0)
      .accessibilityText(this.usageCopy('unused'))
      .onClick((): void => { this.quotaWarningId = source.id; })
      .bindPopup(this.quotaWarningId === source.id, {
        message: this.usageCopy('unused'),
        placement: Placement.Bottom,
        autoCancel: true,
        onStateChange: (event): void => {
          if (!event.isVisible && this.quotaWarningId === source.id) this.quotaWarningId = '';
        },
      })
  }

  @Builder
  quotaColumn($$: UsageQuotaColumnBinding) {
    Column({ space: $$.compact ? 5 : 8 }) {
      Text(($$.source.value || $$.source.label || '—') + ($$.source.reserve || !$$.source.value ? '' : $$.source.unit))
        .fontSize($$.compact ? UI_FONT_LIST_TITLE : UI_FONT_TITLE_S).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        .width('100%').textAlign(TextAlign.Center).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      if ($$.group.some((source: UsageSource): boolean => source.reserve && source.unit.length > 0)) {
        Text($$.source.reserve && $$.source.unit ? $$.source.unit : ' ')
          .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).maxLines(1)
      }
      Stack({ alignContent: Alignment.Bottom }) {
        if (!$$.source.reserve && $$.source.cycleFill > $$.source.fill + 0.01) {
          Column().width('100%').height(`${$$.source.cycleFill * 100}%`)
            .backgroundColor($r('app.color.text_secondary')).opacity(0.12).borderRadius(UI_RADIUS_PILL)
        }
        Column().width('100%').height($$.source.fill > 0 ? Math.max(3, ($$.compact ? 58 : 68) * $$.source.fill) : 0)
          .backgroundColor(this.quotaTint($$.source)).borderRadius(10)
      }.width($$.compact ? 26 : 30).height($$.compact ? 64 : 74).padding(3).clip(true).borderRadius(14)
        .border({ width: $$.source.emphasized ? 1.25 : 1, color: $r('app.color.border') })
        .backgroundColor($r('app.color.bg_chip')).opacity(this.snapshotStale($$.owner) || $$.source.stale ? 0.45 : 1)
      Flex({ alignItems: ItemAlign.Center, justifyContent: FlexAlign.Center }) {
        if (builtinEngineMark($$.source.logo) !== '') {
          Image(builtinEngineMark($$.source.logo))
            .width($$.compact ? 16 : 24).height($$.compact ? 16 : 24).objectFit(ImageFit.Contain).flexShrink(0)
        } else {
          // MobileProviderMark uses the first code point of monogram, or of name when absent.
          Text((Array.from(($$.source.monogram || $$.source.name).trim())[0] ?? '?').toUpperCase())
            .fontSize(UI_FONT_CAPTION_SMALL).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            .width($$.compact ? 16 : 18).height($$.compact ? 16 : 18).textAlign(TextAlign.Center).align(Alignment.Center).flexShrink(0)
            .border({ width: 1, color: $r('app.color.text_primary') }).borderRadius(4)
        }
        if ($$.source.accountCount > 1) {
          Text('×' + $$.source.accountCount).fontSize(UI_FONT_CAPTION_SMALL).fontColor($r('app.color.text_secondary'))
        }
        Text($$.source.name).fontSize($$.compact ? UI_FONT_CAPTION : UI_FONT_BODY).fontColor($r('app.color.text_primary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
          .constraintSize({ minWidth: 0, maxWidth: '100%' }).margin({ left: 2 })
      }.width('100%').constraintSize({ minHeight: $$.compact ? 16 : 24 })
      Flex({ alignItems: ItemAlign.Start, justifyContent: FlexAlign.Center }) {
        Text(usageResetLabel($$.source, $$.owner.strings, this.now, this.text('usage_reset_pending')))
          .fontSize($$.compact ? UI_FONT_CAPTION_SMALL : UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
          .flexShrink(1).constraintSize({ minWidth: 0 })
          // Align the first line across columns, including when a narrow label wraps beside the warning.
          .padding({ top: $$.compact ? 16 : 14 })
        if ($$.source.unusedAtReset && !$$.source.stale && !this.snapshotStale($$.owner)) {
          this.quotaWarning($$.source)
        }
      }.width('100%').height(UI_TOUCH_TARGET_MIN)
      if ($$.group.some((source: UsageSource): boolean => source.stale)) {
        Text($$.source.stale ? $r('app.string.usage_stale') : ' ')
          .fontSize(UI_FONT_CAPTION_SMALL).fontColor($r('app.color.warn')).textAlign(TextAlign.Center)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if ($$.source.children.length > 0) {
        UiIconButton({ label: $$.source.title || $$.source.name, glyph: $r('sys.symbol.chevron_right'),
          onAction: (): void => $$.onOpen($$.source) })
      } else if ($$.source.detail !== null) {
        Button({ type: ButtonType.Normal }) {
          SymbolGlyph(this.expandedQuota === $$.expandKey ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(UI_FONT_SECONDARY).fontColor([$r('app.color.text_secondary')])
        }.height(44).width('100%').padding(0).backgroundColor(Color.Transparent)
          .accessibilityText($$.source.detail?.title || $$.source.name)
          .onClick((): void => { this.expandedQuota = this.expandedQuota === $$.expandKey ? '' : $$.expandKey; })
      }
    }
    .width('100%')
    .padding({ left: $$.compact ? 2 : 4, right: $$.compact ? 2 : 4 })
  }
  private rangeItems(): SegmentButtonV2Items {
    return new SegmentButtonV2Items(this.rangeLabels().map((label: string): SegmentButtonV2ItemOptions => {
      return { text: label };
    }));
  }

  @Builder
  tokenCard() {
    UiCard({ inset: UI_SPACE_PAGE }) {
      Column({ space: UI_SPACE_GROUP }) {
        Row({ space: 12 }) {
          Text(this.pickedDay >= 0 ? this.rangeCaption() : this.rangeIndex === 0 ? this.todayLabel()
            : this.rangeLabels()[this.rangeIndex]).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary')).layoutWeight(1)
          if (this.data().scope !== 'local' || this.deviceName) {
            Text(this.data().scope === 'local'
              ? harmonyV12String(this.getUIContext().getHostContext(), 'usage_only_device', this.deviceName)
              : $r('app.string.usage_all_devices'))
              .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).maxLines(2)
              .constraintSize({ maxWidth: '45%' }).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.width('100%')
        if (this.data().days.length > 0) {
          CapsuleSegmentButtonV2({ items: this.rangeItems(), selectedIndex: this.rangeIndex,
            onItemClicked: (index: number): void => {
              this.rangeIndex = index; this.pickedDay = -1; this.rebuildUsage();
            } })
          Column({ space: 6 }) {
            Text(this.rangeCaption()).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
            Text(usageCompact(this.summary.tokens) + ' token').fontSize(UI_FONT_TITLE_L).fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            if (this.summary.estimated !== null) {
              Text(this.text('usage_estimated') + ' ' + usageEstimateLabel(this.summary,
                (value: number): string => this.money(value), this.text('v152_usage_estimate_unavailable'),
                this.text('v152_usage_partial_estimate')))
                .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
            }
            if (this.summary.paid !== null) {
              Text(this.text('usage_paid') + ' ' + this.money(this.summary.paid))
                .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
            }
          }.width('100%').alignItems(HorizontalAlign.Start)
          Column({ space: 8 }) {
            Text(this.text('usage_average') + ' ' + usageCompact(this.summary.average) + ' token')
              .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).width('100%').textAlign(TextAlign.End)
            this.historyChart()
            Row() {
              Text(this.data().days[0].date).layoutWeight(1).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
                .wordBreak(WordBreak.BREAK_ALL)
              Text(this.today().date).layoutWeight(1).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
                .textAlign(TextAlign.End).wordBreak(WordBreak.BREAK_ALL)
            }.width('100%').constraintSize({ minHeight: 30 })
              .onClick((): void => { if (this.pickedDay >= 0) { this.pickedDay = -1; this.rebuildUsage(); } })
          }.width('100%')
          Divider().color($r('app.color.border'))
          if (usageHasModels(this.data())) {
            Text(this.usageCopy('models')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
          }
          Column({ space: 4 }) {
            ForEach(this.chartRows, (series: UsageSeries) => {
              Row({ space: 8 }) {
                if (this.modelKey === series.key) {
                  SymbolGlyph($r('sys.symbol.checkmark')).fontSize(16).fontColor([$r('app.color.accent')]).flexShrink(0)
                } else {
                  Circle().width(8).height(8).fill(this.tint(series)).flexShrink(0)
                }
                if (builtinEngineMark(series.harness) !== '') {
                  Image(builtinEngineMark(series.harness)).width(16).height(16).objectFit(ImageFit.Contain)
                    .accessibilityLevel('no').flexShrink(0)
                }
                UiListRow({ label: series.name, detail: this.modelRowDetail(series), value: usageCompact(series.total),
                  showChevron: !series.other && usageHasModels(this.data()), onRowClick: usageHasModels(this.data())
                    ? (): void => { this.modelKey = this.modelKey === series.key ? '' : series.key; this.rebuildUsage(); }
                    : undefined }).layoutWeight(1)
                if (series.other && series.details.length > 0) {
                  UiIconButton({ label: series.name, glyph: this.otherExpanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'),
                    onAction: (): void => { this.otherExpanded = !this.otherExpanded; } })
                }
              }.width('100%').alignItems(VerticalAlign.Center)
                .borderRadius(UI_RADIUS_CONTENT).backgroundColor(this.modelKey === series.key ? $r('app.color.bg_chip') : Color.Transparent)
              if (series.other && this.otherExpanded) {
                ForEach(series.details, (row: UsageModelTotal) => {
                  UiListRow({ label: row.name, value: usageCompact(row.tokens) })
                }, (row: UsageModelTotal, index: number) => JSON.stringify([index, row.name, row.tokens]))
              }
            }, (series: UsageSeries) => JSON.stringify([this.currentScope(), series.key, series.total, series.estimated, series.details]))
          }.width('100%')
        } else {
          UiEmptyState({ heading: $r('app.string.usage_no_history') })
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
  private chartColumnGap(): number {
    const count = this.data().days.length;
    return count < 2 ? 0 : Math.max(0, Math.min(3, (this.chartWidth - count * 4) / (count - 1)));
  }

  private averageDashes(): number[] {
    const indices: number[] = [];
    const count = Math.ceil(Math.max(0, this.chartWidth) / 8);
    for (let i = 0; i < count; i++) indices.push(i);
    return indices;
  }

  @Builder
  historyChart() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row({ space: this.chartColumnGap() }) {
        ForEach(this.data().days, (_day: UsageDay, index: number) => {
          Column() {
            ForEach(this.chartSeries(), (series: UsageSeries) => {
              Column().width('100%').height(180 * (series.values[index] ?? 0) / this.graphMax)
                .backgroundColor(this.tint(series))
            }, (series: UsageSeries) => `${series.colorIndex}:${series.name}`)
          }.layoutWeight(1).height(180).justifyContent(FlexAlign.End).borderRadius(2).clip(true)
            .opacity(this.dayActive(index) ? 1 : 0.23)
            .backgroundColor(this.pickedDay === index ? $r('app.color.bg_chip') : Color.Transparent)
            .accessibilityText(_day.date)
            .onClick((): void => { this.pickedDay = this.pickedDay === index ? -1 : index; this.rebuildUsage(); })
        }, (day: UsageDay, index: number) => this.currentScope() + ':' + `${index}:${day.date}`)
      }.width('100%').height(180)
      if (this.summary.average > 0) {
        Row({ space: 4 }) {
          ForEach(this.averageDashes(), (index: number) => {
            Rect().width(4).height(1.5).fill($r('app.color.text_secondary'))
          }, (index: number) => String(index))
        }.width('100%').height(2).clip(true).zIndex(1)
          .position({ x: 0, y: Math.min(178, 180 * (1 - this.summary.average / this.graphMax)) })
          .hitTestBehavior(HitTestMode.None)
      }
    }.width('100%').height(180)
      .onAreaChange((_old: Area, area: Area) => {
        const width = Number(area.width);
        if (width > 0 && width !== this.chartWidth) this.chartWidth = width;
      })
  }
}
