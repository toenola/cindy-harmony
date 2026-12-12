import { PrRow } from '../core/tasks/prTasks';
import { sessionPrStore } from '../core/tasks/SessionPrStore';
import { harmonyV12String } from '../core/HarmonyStrings';
import { openPrLink } from './SessionPrLinks';

@Component
export struct SessionPrStrip {
  @Prop @Watch('reset') deviceId: string = '';
  @Prop @Watch('reset') sessionId: string = '';
  @Prop home: boolean = false;
  @Prop @Watch('refresh') updatedAt: string = '';
  private refresh(): void { if (this.visibleNow) sessionPrStore.refresh(this.deviceId, this.sessionId); }
  @State private rows: PrRow[] = [];
  @State private expanded: boolean = false;
  private visibleNow: boolean = false;
  private off: () => void = () => {};
  private copy(key: string): string { return harmonyV12String(this.getUIContext().getHostContext(), 'v160_pr_' + key); }
  private reset(): void {
    this.off(); this.rows = []; this.expanded = false;
    if (this.visibleNow) this.subscribe();
  }
  private subscribe(): void {
    this.off = sessionPrStore.subscribe(this.deviceId, this.sessionId, !this.home,
      (rows: PrRow[]): void => { this.rows = this.home ? rows.slice().sort((a: PrRow, b: PrRow): number => b.lastSeenAt - a.lastSeenAt).slice(0, 1) : rows; });
  }
  aboutToDisappear(): void { this.off(); this.visibleNow = false; }
  private tint(row: PrRow): ResourceColor {
    return row.kind === 'failed' || row.kind === 'conflict' ? $r('app.color.danger')
      : row.kind === 'unknown' || row.kind === 'closed' || row.kind === 'draft' ? $r('app.color.text_secondary') : $r('app.color.accent');
  }
  private caption(row: PrRow): string {
    const parts: string[] = [];
    parts.push(row.label);
    parts.push(this.copy(row.kind));
    if (row.attention) parts.push('●');
    return parts.join(' ');
  }
  private details(row: PrRow): string {
    const parts = [this.copy(row.state)];
    if (row.conflicts) parts.push(this.copy('conflict'));
    const checks = row.checks;
    if (checks) {
      if (checks.passed) parts.push(this.copy('passed') + ' ' + checks.passed);
      if (checks.pending) parts.push(this.copy('pending') + ' ' + checks.pending);
      if (checks.failed) parts.push(this.copy('failed') + ' ' + checks.failed);
      if (checks.skipped) parts.push(this.copy('skipped') + ' ' + checks.skipped);
    }
    return parts.join(' · ');
  }
  build() {
    Column({ space: 6 }) {
      if (this.rows.length) {
        Row({ space: 6 }) {
          ForEach(this.rows.slice(0, 3), (row: PrRow) => {
            if (!this.home) { Circle().width(8).height(8).fill(this.tint(row)) }
            Text(this.caption(row)).fontSize(12).fontColor(this.tint(row)).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
          }, (row: PrRow) => JSON.stringify([row, this.caption(row)]))
          if (!this.home) {
            if (this.rows.length > 3) { Text('+' + (this.rows.length - 3)).fontColor($r('app.color.text_secondary')) }
            SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down')).fontSize(14)
          }
        }.constraintSize({ minHeight: this.home ? 16 : 40 })
          .onClick(this.home ? undefined : (): void => { this.expanded = !this.expanded; })
        if (!this.home && this.expanded) {
          Scroll() {
            Column({ space: 10 }) {
              ForEach(this.rows, (row: PrRow) => {
                Column({ space: 4 }) {
                  Text(row.label + ' ' + row.title).fontColor($r('app.color.accent')).maxLines(2)
                  Text(this.details(row)).fontSize(13).fontColor($r('app.color.text_secondary'))
                }.width('100%').alignItems(HorizontalAlign.Start).onClick((): void => openPrLink(this.getUIContext(), row.url))
              }, (row: PrRow) => JSON.stringify(row))
            }.width('100%')
          }.constraintSize({ maxHeight: 280 })
        }
      }
    }.width('100%').constraintSize({ minHeight: 1 }).alignItems(HorizontalAlign.Start)
      .onVisibleAreaChange([0], (visible: boolean): void => {
        if (visible === this.visibleNow) return;
        this.visibleNow = visible;
        if (visible) this.subscribe(); else this.off();
      })
  }
}
