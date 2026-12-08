import { ModelRouteRow, routeDefaultEffort, ModelRoutingBinding, ModelRoutingOffer, ModelRoutingResult } from '../../core/model-routing/ModelRoutingModels';
import { ModelRoutingSnapshot } from '../../core/model-routing/ModelRoutingStore';
import { UI_ICON_SIZE_COMPACT, UI_LIST_CLICK_EFFECT, UI_RADIUS_CONTAINER, UI_RADIUS_PILL, uiFontSize, uiLineHeight } from '../UiKit';

/** All static copy comes from the integrating page's localized resource keys. */
export class ModelRoutingLabels {
  title: string = '';
  empty: string = '';
  unsupported: string = '';
  loading: string = '';
  unavailable: string = '';
  refresh: string = '';
  unbind: string = '';
  managed: string = '';
  fixed: string = '';
  pending: string = '';
  fallback: string = '';
  kept: string = '';
  unsupportedEngine: string = '';
  selected: string = '';
  ordinary: string = '';
}
/** Native panel shared by the existing model sheet on new-task and task-detail pages.
 * No network/lifecycle work here; hiding this panel creates no background polling. */
interface ModelRoutingStatusBinding {
  text: string;
}

@Component
export struct ModelRoutingPanel {
  @Prop snapshot: ModelRoutingSnapshot = new ModelRoutingSnapshot();
  @Prop binding: ModelRoutingBinding | null = null;
  @Prop offer: ModelRoutingOffer | null = null;
  @Prop result: ModelRoutingResult | null = null;
  @Prop labels: ModelRoutingLabels = new ModelRoutingLabels();
  @Prop activeId: string = '';
  @Prop busy: boolean = false;
  @Prop draftEffort: string = '';
  @Prop editDraftEffort: boolean = false;
  followRouteLabel: string = '';
  effortLabel: (effort: string) => string = (effort: string): string => effort;
  onDraftEffort: (effort: string) => void = (_effort: string): void => {};
  @Prop reason: string = '';
  @Prop executionSource: string = '';
  @Prop sessionError: string = '';
  onSelect: (id: string) => void = (_id: string): void => {};
  onRefresh: () => void = (): void => {};
  onUnbind: () => void = (): void => {};
  onFallback: () => void = (): void => {};
  onOrdinary: () => void = (): void => {};
  deviceName: (device: string) => string = (device: string): string => device;
  @Prop quotaHints: Map<string, string> = new Map();

  private effortMenu(): MenuElement[] {
    const items: MenuElement[] = [{ value: this.followRouteLabel, action: (): void => this.onDraftEffort('') }];
    for (const effort of ['low', 'medium', 'high', 'xhigh', 'max']) {
      items.push({ value: this.effortLabel(effort), action: (): void => this.onDraftEffort(effort) });
    }
    return items;
  }

  @Builder
  private routeRow(row: ModelRouteRow) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        SymbolGlyph($r('sys.symbol.wand_and_stars'))
          .fontSize(UI_ICON_SIZE_COMPACT)
          .fontColor([$r('app.color.text_secondary')])
          .accessibilityLevel('no')
        Column({ space: 4 }) {
          Text(row.name + (this.activeId === row.id ? ' · ' + this.labels.selected : ''))
            .fontSize(uiFontSize(14)).fontColor($r('app.color.text_primary')).width('100%')
            .textAlign(TextAlign.Start)
          if (this.editDraftEffort) {
            Text(this.effortLabel(routeDefaultEffort(row))).fontSize(uiFontSize(12))
              .fontColor($r('app.color.text_secondary')).width('100%')
          }
          if (row.parentName) {
            Text(row.parentName).fontSize(uiFontSize(12)).fontColor($r('app.color.text_secondary')).width('100%')
          }
          if (this.quotaHints.get(row.id)) {
            Text(this.quotaHints.get(row.id) ?? '').fontSize(uiFontSize(12)).fontColor($r('app.color.text_secondary'))
              .width('100%').textAlign(TextAlign.Start).lineHeight(uiLineHeight(17))
          }
        }.layoutWeight(1)
      }.width('100%').padding(12).alignItems(VerticalAlign.Center)
    }
    .width('100%').constraintSize({ minHeight: 48 }).backgroundColor(Color.Transparent)
    .borderRadius(UI_RADIUS_CONTAINER).clickEffect(UI_LIST_CLICK_EFFECT)
    .enabled(!this.busy && this.snapshot.status === 'ready').onClick(() => { this.onSelect(row.id); })
    if (this.editDraftEffort && this.activeId === row.id) {
      Button(this.effortLabel(this.draftEffort || routeDefaultEffort(row))
        + (this.draftEffort ? '' : ' · ' + this.followRouteLabel))
        .height(44).fontSize(uiFontSize(13)).backgroundColor($r('app.color.bg_chip'))
        .fontColor($r('app.color.text_primary')).enabled(!this.busy).bindMenu(this.effortMenu())
    }
  }
  @Builder
  private statusLine($$: ModelRoutingStatusBinding) {
    Text($$.text).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
      .lineHeight(uiLineHeight(19)).width('100%').textAlign(TextAlign.Start)
  }
  build() {
    Column({ space: 10 }) {
      Text(this.labels.title).fontSize(uiFontSize(14)).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).width('100%')
      if (this.binding !== null) {
        this.statusLine({
          text: this.binding.routeName + ' · ' + (this.binding.autoSwitch ? this.labels.managed : this.labels.fixed),
        })
        if (this.binding.pendingSwitch) { this.statusLine({ text: this.labels.pending }) }
        Button(this.labels.unbind).height(44).borderRadius(UI_RADIUS_PILL)
          .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.bg_chip'))
          .enabled(!this.busy).onClick(() => { this.onUnbind(); })
      }
      if (this.executionSource) { this.statusLine({ text: this.executionSource }) }
      if (this.reason) { this.statusLine({ text: this.reason }) }
      if (this.result !== null && this.result.outcome !== 'routed' && this.result.outcome !== 'missing') {
        this.statusLine({ text: this.labels.kept })
      }
      if (this.sessionError) {
        this.statusLine({
          text: this.sessionError.indexOf('MODEL_ROUTING_ENGINE_UNSUPPORTED') >= 0
          ? this.labels.unsupportedEngine : this.labels.unavailable,
        })
      }
      if (this.snapshot.status === 'loading') { this.statusLine({ text: this.labels.loading }) }
      else if (this.snapshot.status === 'unsupported') { this.statusLine({ text: this.labels.unsupported }) }
      else if (this.snapshot.status === 'error') { this.statusLine({ text: this.labels.unavailable }) }
      else if (this.snapshot.status === 'ready' && this.snapshot.catalog !== null) {
        if (this.snapshot.catalog.routes.length === 0 && this.snapshot.catalog.expandedRoutes.length === 0) {
          this.statusLine({ text: this.labels.empty })
        }
        ForEach(this.snapshot.catalog.routes, (row: ModelRouteRow) => { this.routeRow(row) },
          (row: ModelRouteRow): string => row.id)
        ForEach(this.snapshot.catalog.expandedRoutes, (row: ModelRouteRow) => { this.routeRow(row) },
          (row: ModelRouteRow): string => row.id)
      }
      if (this.offer !== null) {
        if (this.offer.route.agentKind === 'acp') { this.statusLine({ text: this.labels.unsupportedEngine }) }
        else {
          Button(this.labels.fallback + ' · ' + this.offer.modelName + ' · ' + this.offer.sourceName
            + (this.offer.route.agentDeviceId ? ' · ' + this.deviceName(this.offer.route.agentDeviceId) : ''))
            .constraintSize({ minHeight: 44 }).borderRadius(UI_RADIUS_PILL)
            .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.bg_chip'))
            .enabled(!this.busy).onClick(() => { this.onFallback(); })
        }
      }
      Button(this.labels.ordinary).height(44).borderRadius(UI_RADIUS_PILL)
        .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.bg_chip'))
        .enabled(!this.busy).onClick(() => { this.onOrdinary(); })
      Button(this.labels.refresh).height(44).borderRadius(UI_RADIUS_PILL)
        .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.bg_chip'))
        .enabled(!this.busy && this.snapshot.status !== 'loading').onClick(() => { this.onRefresh(); })
    }.width('100%').padding(12)
  }
}
