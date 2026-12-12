import { RemoteSession, recordOrEmpty } from '../../core/tasks/TaskModels';
import { contextOptions, readTaskDetail } from '../../core/tasks/TaskDetails';
import { contextDetails, costDetails, DetailRow } from '../../core/tasks/portable/details';
import { UI_FONT_BODY, UI_FONT_SECONDARY } from '../UiKit';
import { UiActionButton } from '../common/UiActions';

@Component
export struct TaskUsageDetails {
  device: string = '';
  session: RemoteSession = new RemoteSession();
  messageId: string = '';
  clientId: string = '';
  current: () => boolean = () => false;
  onRefresh: () => void = () => {};
  @State private loading: boolean = false;
  @State private problem: string = '';
  @State private summary: string = '';
  @State private rows: DetailRow[] = [];
  private active: boolean = false;

  aboutToAppear(): void {
    this.active = true;
    void this.load();
  }

  aboutToDisappear(): void {
    this.active = false;
  }

  private async load(): Promise<void> {
    const valid = (): boolean => this.active && this.current();
    this.loading = true;
    this.problem = '';
    try {
      if (this.messageId) {
        const params: Record<string, Object> = { 'includeBreakdown': true, 'clientId': this.clientId };
        const raw = await readTaskDetail(this.device, 'local-db:messages:estimatedSessionValue',
          [this.messageId, params], valid);
        if (!valid()) return;
        const breakdown = recordOrEmpty(raw)['costBreakdown'];
        if (Array.isArray(breakdown)) this.rows = costDetails(breakdown);
        else this.problem = '暂无费用明细';
      } else {
        const raw = await readTaskDetail(this.device, 'maker:get-context-usage',
          [this.session.id, contextOptions(this.session)], valid);
        if (!valid()) return;
        const usage = contextDetails(raw);
        this.summary = usage.detail;
        this.rows = usage.rows;
      }
    } catch (e) {
      if (valid()) this.problem = this.messageId ? '暂无费用明细' : (e as Error).message;
    } finally {
      if (valid()) this.loading = false;
    }
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        if (!this.messageId) {
          Row() {
            Text(this.session.model).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).layoutWeight(1)
            UiActionButton({ label: '刷新', actionEnabled: !this.loading, onAction: (): void => {
              this.onRefresh();
              void this.load();
            } })
          }.width('100%')
        }
        if (this.loading) {
          LoadingProgress().height(28).width(28)
        }
        if (this.problem) {
          Text(this.problem).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        }
        if (this.summary) {
          Text(this.summary).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
        }
        ForEach(this.rows, (row: DetailRow) => {
          Column({ space: 4 }) {
            Row({ space: 8 }) {
              Text(row.label).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).layoutWeight(1)
              Text(row.value).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
                .constraintSize({ maxWidth: '64%' }).textAlign(TextAlign.End)
            }.width('100%')
            if (row.note) {
              Text(row.note).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
            }
          }.width('100%').alignItems(HorizontalAlign.Start)
        }, (row: DetailRow, index: number): string => index + JSON.stringify(row))
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 20, right: 20, bottom: 28 })
    }.width('100%').height('100%').align(Alignment.Top)
  }
}
