import { ResultCard } from '../../core/tasks/portable/details';
import { delegationTitle, readTaskDetail } from '../../core/tasks/TaskDetails';
import { readStr, recordOrEmpty } from '../../core/tasks/TaskModels';
import { InlineToken, tokenizeInline } from '../../core/messages/MarkdownParser';
import { workdirName } from '../../core/files/WorkdirFiles';
import { GlassCardStyle } from '../common/UiSurfaceModifiers';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_BODY, UI_FONT_SECONDARY, UI_TOUCH_TARGET_MIN, UI_CLICK_EFFECT } from '../UiKit';

@Component
export struct CompanionTaskResultCard {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Require card: ResultCard;
  device: string = '';
  parentSession: string = '';
  openFile: (session: string, path: string) => void = () => {};
  @BuilderParam renderBody: () => void;
  @State private expanded: boolean = false;
  @State private showError: boolean = false;
  @State private title: string = '';
  @State private files: string[] = [];
  current: () => boolean = () => false;
  private verification: number = 0;
  private active: boolean = false;
  private preview: string = '';

  private taskCopy(key: string): string {
    return this.getUIContext().getHostContext()!.resourceManager.getStringByNameSync(key);
  }

  aboutToAppear(): void {
    this.active = true;
    this.preview = tokenizeInline(this.card.body).map((token: InlineToken): string => token.value)
      .join('').replace(/\s+/g, ' ').trim();
    if (!this.card.title) {
      delegationTitle(this.device, this.parentSession, this.card.id, (): boolean => this.active && this.current())
        .then((title: string): void => { if (this.active && this.current()) this.title = title; })
        .catch((): void => {});
    }
  }

  aboutToDisappear(): void {
    this.active = false;
  }

  private async verify(path: string): Promise<void> {
    if (!this.card.child) return;
    const generation = this.verification;
    const valid = (): boolean => this.active && this.expanded && generation === this.verification && this.current();
    const params: Record<string, Object> = { 'path': path };
    try {
      const raw = await readTaskDetail(this.device, 'fs:stat-path', [params], valid);
      if (valid() && !this.files.includes(path) && readStr(recordOrEmpty(raw), 'kind') === 'file') {
        this.files = this.files.concat([path]);
      }
    } catch (_) {
      return;
    }
  }

  build() {
    Column({ space: 10 }) {
      Column({ space: 6 }) {
        Row() {
          Text(this.taskCopy('v160_task_result')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          Text(this.taskCopy(this.card.status)).fontSize(UI_FONT_SECONDARY)
            .fontColor(this.card.failed ? $r('app.color.danger') : $r('app.color.text_secondary'))
          SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(14).fontColor([$r('app.color.text_secondary')]).margin({ left: 6 })
        }.width('100%')
        Text(this.card.title || this.title || this.card.objective || this.taskCopy('v160_task_background'))
          .fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (!this.expanded && this.preview) {
          Text(this.preview).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
            .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.width('100%').alignItems(HorizontalAlign.Start).onClick(() => {
        this.verification++;
        this.expanded = !this.expanded;
        this.files = [];
        if (this.expanded) this.card.paths.forEach((path: string) => { void this.verify(path); });
      })
      if (this.expanded) {
        Divider()
        if (this.card.body) {
          this.renderBody()
        } else {
          Text(this.taskCopy('v160_task_no_text')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        }
        ForEach(this.card.paths, (path: string) => {
          Text(workdirName(path)).fontSize(UI_FONT_SECONDARY)
            .fontColor(this.files.includes(path) ? $r('sys.color.font_emphasize') : $r('app.color.text_secondary'))
            .enabled(this.files.includes(path))
            .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).clickEffect(UI_CLICK_EFFECT)
            .onClick(() => this.openFile(this.card.child, path))
        }, (path: string): string => path + this.files.includes(path))
        if (this.card.error) {
          Text(this.taskCopy('v160_task_errors')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
            .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).clickEffect(UI_CLICK_EFFECT)
            .onClick(() => { this.showError = !this.showError; })
          if (this.showError) {
            Text(this.card.error).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice)
          }
        }
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding(14).attributeModifier(new GlassCardStyle(this.glassColorMode))
  }
}
