import { FLOATING_GLASS_LEVEL } from './common/UiSurfaceTokens';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { UsageCardOptions } from './UsageCardOptions';
import { BlurStrategy, HdsNavigation, HdsNavigationTitleMode, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { builtinEngineMark } from './BuiltinEngineMark';
import { CapsuleSegmentButtonV2, SegmentButtonV2ItemOptions, SegmentButtonV2Items, LengthMetrics } from '@kit.ArkUI';
import { UiCard, UiListRow } from './common/UiList';
import { UiInlineError, UiEmptyState } from './common/UiStatus';
import { UiIconButton } from './common/UiActions';
import { uiToast } from './common/UiOverlay';
import { CardBrandMark, CardQuotaBar, cardPercent, cardResetClock, cardResetLabel } from '../usageformextension/UsageCardViews';

import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { AppServices } from '../core/AppServices';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { harmonyV12String } from '../core/HarmonyStrings';
import {
  UsageSnapshot, UsageSource, UsageSeries, UsageDay, UsageWindow, UsageTotals, usageCompact, usageEstimateLabel, usageChartSeries, UsageModelTotal, usageTotals, usageRangeStart, usageHasModels,
  usageResetLabel, usageCandidates,
} from '../core/usage/UsageDashboard';
import { UsagePeriod, usageAccountPeriods } from '../core/usage/UsageAccounts';
import { AllComputersUsageView, UsageAccountRow, UsageBalanceItem, UsageComputer, UsageComputerState,
  buildAllComputersUsageView, readAllComputersUsage, usageAccountRows, usageComputers } from '../core/usage/AllComputersUsage';
import { UI_FONT_TITLE_L, UI_FONT_TITLE_S, UI_FONT_LIST_TITLE, UI_FONT_BODY, UI_FONT_SECONDARY, UI_FONT_CAPTION,
  UI_FONT_CAPTION_SMALL, UI_RADIUS_CONTENT, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from './UiKit';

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
const PERIOD_COLUMN_MIN = 120;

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
  @State private otherExpanded: boolean = false;
  @State private expandedQuota: string = '';
  @State private quotaWarningId: string = '';
  @State private quotaResetPopupId: string = '';
  @State private chartRows: UsageSeries[] = [];
  @State private summary: UsageTotals = new UsageTotals();
  @State private graphMax: number = 1;
  @State private snapshot: UsageSnapshot | null = null;
  @State private computers: UsageComputer[] = [];
  @State private allView: AllComputersUsageView = new AllComputersUsageView();
  @State private accountRows: UsageAccountRow[] = [];
  @StorageProp('cindySystemFontSizeScale') private fontScale: number = 1;
  private computerStates: Map<string, UsageComputerState> = new Map<string, UsageComputerState>();
  @State private cardRevision: number = 0;
  @State private deviceName: string = '';
  @State private loading: boolean = false;
  @State private issue: string = '';
  @State private now: number = Date.now();
  @State private accountsWidth: number = 288;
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
      if (this.request) this.reloadRequested = true;
    }
    if (previous.length > 0) this.applyComputerStates();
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
    this.mounted = false; this.generation++;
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
    this.allView = new AllComputersUsageView(); this.accountRows = [];
    this.otherExpanded = false;
    this.pickedDay = -1; this.modelKey = ''; this.expandedQuota = ''; this.quotaWarningId = ''; this.rebuildUsage();
    this.quotaResetPopupId = '';
    if (this.request) this.reloadRequested = true;
  }
  private contextChanged(): void {
    if (!this.mounted) return;
    this.candidateKey = this.currentCandidateKey();
    this.syncIdentity();
    if (this.timer >= 0) clearInterval(this.timer);
    this.timer = -1;
    if (!this.active) {
      this.generation++;
      return;
    }
    this.now = Date.now();
    // Countdown only; never a network poll.
    this.timer = setInterval(() => { this.now = Date.now(); }, 60000);
    if (this.request) this.reloadRequested = true;
    else void this.refresh();
  }
  private async refresh(): Promise<void> {
    if (!this.mounted || !this.active || this.request) return;
    this.syncIdentity();
    this.syncComputers();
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
        '', current, (deviceId: string, state: UsageComputerState, complete: boolean): void => {
          if (!complete && this.computerStates.get(deviceId)?.snapshot) return;
          results.set(deviceId, state);
          this.computerStates.set(deviceId, state);
          this.applyComputerStates();
        }, (id: string): Promise<void> => AppServices.instance.openLink(id));
      if (!current()) return;
      if (!results.size) this.issue = this.currentCandidateKey() ? 'unavailable' : 'offline';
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
  private publishCards(results: Map<string, UsageComputerState>, epoch: number, started: number, current: () => boolean): void {
    if (!results.size) return;
    void AppServices.instance.syncUsageCards(results, epoch, started).then((): void => {
      if (current()) this.cardRevision++;
    }).catch((): void => { hilog.warn(0, 'CindyUsage', 'usage card sync failed'); });
  }

  private applyComputerStates(): void {
    const previousDays = this.snapshot?.days ?? [];
    this.allView = buildAllComputersUsageView(this.computers, this.computerStates);
    this.accountRows = usageAccountRows(this.allView, this.computers);
    this.snapshot = this.allView.tokenSnapshot;
    this.deviceName = this.allView.tokenDeviceName;
    if (this.pickedDay >= 0 && previousDays[this.pickedDay]?.date !== this.snapshot?.days[this.pickedDay]?.date) {
      this.pickedDay = -1;
    }
    this.rebuildUsage();
  }

  private balanceLabel(item: UsageBalanceItem): string {
    const title = item.source.detail?.title || item.source.name;
    return item.disambiguateDevice && item.deviceName ? `${title} · ${item.deviceName}` : title;
  }

  private computerNames(rows: UsageComputer[]): string {
    return rows.map((row: UsageComputer): string => row.name || this.text('v134_unnamed_computer')).join(' · ');
  }

  private data(): UsageSnapshot { return this.snapshot ?? new UsageSnapshot(); }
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
    return [this.text('usage_today'), this.text('usage_last_week'), this.text('usage_last_month')];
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
  private quotaRingTint(remaining: number): Resource {
    return this.quotaLevelTint(remaining <= QUOTA_CRIT_REMAINING_PERCENT ? 'error'
      : remaining <= QUOTA_WARN_REMAINING_PERCENT ? 'warn' : 'normal');
  }
  private notice(): string { return this.text(this.issue === 'offline' ? 'usage_offline' : 'usage_unavailable'); }

  @State private pullRefreshing: boolean = false;

  private async pullRefresh(): Promise<void> {
    if (this.pullRefreshing || this.loading) return;
    this.pullRefreshing = true;
    try {
      await this.refresh();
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
        glyph: $r('sys.symbol.arrow_clockwise'), floating: true, glassUnderlay: FLOATING_GLASS_LEVEL,
        actionEnabled: !this.loading, onAction: () => void this.refresh() })
      if (!this.splitPane) {
        UiIconButton({ label: this.backLabel, glyph: $r('sys.symbol.chevron_left'),
          floating: true, glassUnderlay: FLOATING_GLASS_LEVEL, onAction: () => this.onBack() })
      }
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
            this.allComputersBody()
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
  computerEmptyState(outdated: boolean) {
    if (outdated) {
      UiEmptyState({ heading: this.text('v143_ui_usage_update_title'), message: this.text('v143_ui_usage_update_copy') })
    } else {
      UiEmptyState({ heading: this.text('v143_ui_usage_waiting_title'), message: this.text('v143_ui_usage_waiting_copy') })
    }
  }

  @Builder
  allComputersBody() {
    if (this.allView.snapshotCount > 0) {
      if (this.issue) {
        UiInlineError({ message: this.notice() })
      }
      if (this.accountRows.length > 0 || this.allView.outdatedDevices.length > 0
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
      this.computerEmptyState(this.allView.outdatedDevices.length > 0 && this.allView.waitingDevices.length === 0)
    }
  }

  @Builder
  allPlansCard() {
    UiCard({ inset: UI_SPACE_PAGE, outlined: true }) {
      Column({ space: UI_SPACE_GROUP }) {
        Text($r('app.string.usage_plans')).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).width('100%')
        ForEach(this.accountRows, (row: UsageAccountRow, index: number) => {
          Column({ space: UI_SPACE_GROUP }) {
            if (index > 0) {
              Divider().color($r('app.color.border'))
            }
            this.accountItem(row)
          }.width('100%')
        }, (row: UsageAccountRow, index: number) => JSON.stringify([index > 0, row.key, row.sameName, row.deviceName,
          row.account, row.owner.generatedAtMs, row.owner.updatedAtMs]))
        if (this.allView.outdatedDevices.length > 0 || this.allView.waitingDevices.length > 0) {
          Column({ space: UI_SPACE_TIGHT }) {
            if (this.accountRows.length > 0) {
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
        .onAreaChange((_old: Area, area: Area) => {
          const width = Number(area.width);
          if (width > 0 && width !== this.accountsWidth) this.accountsWidth = width;
        })
    }
  }

  private accountName(row: UsageAccountRow): string {
    const name = row.source.accountCount > 1 ? row.source.name + ' ×' + row.source.accountCount : row.source.name;
    return row.sameName ? name + ' · ' + (row.deviceName || this.text('v134_unnamed_computer')) : name;
  }

  private accountStale(row: UsageAccountRow): boolean {
    return row.source.stale || this.snapshotStale(row.owner);
  }

  private toggleAccount(row: UsageAccountRow): void {
    if (row.source.detail !== null) this.expandedQuota = this.expandedQuota === row.key ? '' : row.key;
  }

  private periodsStacked(): boolean {
    return this.accountsWidth < PERIOD_COLUMN_MIN * 2 * this.fontScale + UI_SPACE_PAGE;
  }

  private periodLabel(row: UsageAccountRow, period: UsagePeriod): string {
    if (period.kind === 'five') return this.text('card_col_5h');
    if (period.kind === 'week') return this.text('card_col_week');
    return row.source.detail?.bigCaption || (row.source.value ? row.source.label : '');
  }

  private periodValue(row: UsageAccountRow, period: UsagePeriod): string {
    if (period.kind === 'other') return row.source.value ? row.source.value + row.source.unit : row.source.label || '—';
    return period.value < 0 ? '—' : cardPercent(period.value) + '%';
  }

  private periodReset(row: UsageAccountRow, period: UsagePeriod): ResourceStr {
    if (period.kind === 'five') return cardResetClock(period.resetAt, this.now);
    if (period.kind === 'week') return cardResetLabel(period.resetAt, this.now);
    return usageResetLabel(row.source, row.owner.strings, this.now, this.text('usage_reset_pending'));
  }

  @Builder
  accountPeriod(row: UsageAccountRow, period: UsagePeriod) {
    Column({ space: UI_SPACE_TIGHT }) {
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.End }) {
        Text() {
          Span(this.periodLabel(row, period)).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
          Span(' ' + this.periodValue(row, period)).fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }.margin({ right: UI_SPACE_TIGHT })
        Text(this.periodReset(row, period)).fontSize(UI_FONT_CAPTION_SMALL).fontColor($r('app.color.card_reset_text'))
      }.width('100%')
      CardQuotaBar({ value: period.value, logo: row.account.logo, barSize: 6 })
        .opacity(this.accountStale(row) ? 0.45 : 1)
    }.width('100%').accessibilityGroup(true)
  }

  @Builder
  accountItem(row: UsageAccountRow) {
    Column({ space: UI_SPACE_INLINE }) {
      Column({ space: UI_SPACE_TIGHT }) {
        Row({ space: UI_SPACE_INLINE }) {
          Row({ space: UI_SPACE_INLINE }) {
            CardBrandMark({ logo: row.account.logo, name: row.source.name, markSize: 20 })
            Text(this.accountName(row)).fontSize(UI_FONT_BODY).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (this.accountStale(row)) {
              Text($r('app.string.usage_stale')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.warn'))
            }
            if (row.source.detail !== null) {
              SymbolGlyph(this.expandedQuota === row.key ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                .fontSize(UI_FONT_SECONDARY).fontColor([$r('app.color.text_secondary')])
            }
          }.layoutWeight(1).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).accessibilityGroup(true)
            .onClick((): void => this.toggleAccount(row))
          if (row.source.unusedAtReset && !this.accountStale(row)) {
            this.quotaWarning(row.key)
          }
        }.width('100%')
        if (this.periodsStacked()) {
          Column({ space: UI_SPACE_INLINE }) {
            ForEach(usageAccountPeriods(row.account, row.source), (period: UsagePeriod) => {
              this.accountPeriod(row, period)
            }, (period: UsagePeriod) => period.kind)
          }.width('100%')
        } else {
          Row({ space: UI_SPACE_PAGE }) {
            ForEach(usageAccountPeriods(row.account, row.source), (period: UsagePeriod) => {
              Column() {
                this.accountPeriod(row, period)
              }.layoutWeight(1)
            }, (period: UsagePeriod) => period.kind)
          }.width('100%').alignItems(VerticalAlign.Bottom)
        }
      }.width('100%').onClick((): void => this.toggleAccount(row))
      if (this.expandedQuota === row.key) {
        this.quotaDetails(row.source, row.key)
      }
    }.width('100%')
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
      return new QuotaDetailWindow(quotaWindowLabel(label || this.text('usage_window_number', index + 1)), remaining,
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
  quotaDetails(source: UsageSource, key: string) {
    Column({ space: 8 }) {
      this.quotaDetailGroup(this.accountQuotaGroup(source), key)
      if (source.detail?.plan) {
        Text(source.detail?.plan ?? '').fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(12)
      .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_CONTENT)
  }

  @Builder
  quotaWarning(key: string) {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph($r('sys.symbol.exclamationmark_circle')).fontSize('16vp').fontColor([$r('app.color.warn')])
    }.width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).padding(0).backgroundColor(Color.Transparent).flexShrink(0)
      .accessibilityText(this.text('usage_unused_hint'))
      .onClick((): void => { this.quotaWarningId = key; })
      .bindPopup(this.quotaWarningId === key, {
        message: this.text('usage_unused_hint'),
        placement: Placement.Bottom,
        autoCancel: true,
        onStateChange: (event): void => {
          if (!event.isVisible && this.quotaWarningId === key) this.quotaWarningId = '';
        },
      })
  }

  private rangeItems(): SegmentButtonV2Items {
    return new SegmentButtonV2Items(this.rangeLabels().map((label: string): SegmentButtonV2ItemOptions => {
      return { text: label };
    }));
  }

  @Builder
  tokenCard() {
    UiCard({ inset: UI_SPACE_PAGE, outlined: true }) {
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
            Text(this.text('usage_models_hint')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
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
            }, (series: UsageSeries) => JSON.stringify([series.key, series.total, series.estimated, series.details]))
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
        }, (day: UsageDay, index: number) => `${index}:${day.date}`)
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
