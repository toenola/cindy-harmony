import { UI_FONT_CAPTION, UI_FONT_SECONDARY, UI_RADIUS_CONTAINER, UI_SPACE_INLINE, UI_TOUCH_TARGET_MIN } from './UiKit';
import { TurnSummary } from '../core/messages/portable/taskPresentation';
import { harmonyV12String } from '../core/HarmonyStrings';

@Component
export struct TaskTurnHeader {
  @Require @Prop title: string;
  @Prop attention: string = '';
  @Prop detail: string = '';
  @Prop expanded: boolean = false;
  onToggle: () => void = () => {};

  build() {
    Row({ space: UI_SPACE_INLINE }) {
      if (this.attention) {
        Circle().width(8).height(8).fill(this.attention === 'error' ? $r('app.color.status_friendly_error') : $r('app.color.status_friendly_awaiting'))
      }
      Column({ space: 4 }) {
        Text(this.title).fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        if (this.detail) {
          Text(this.detail).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
        .fontColor([$r('app.color.text_tertiary')]).fontSize(UI_FONT_SECONDARY)
    }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).onClick(() => this.onToggle())
  }
}

@Component
export struct TurnChangesCard {
  @Require @Prop summary: TurnSummary;
  @Prop expanded: boolean = false;
  onToggle: () => void = () => {};
  onOpen: (path: string, name: string) => void = () => {};

  build() {
    Column({ space: 4 }) {
      TaskTurnHeader({ title: harmonyV12String(this.getUIContext().getHostContext(), 'v171_changesTitle')
        .replace('{{count}}', String(this.summary.fileCount)),
        detail: '+' + this.summary.additions + ' −' + this.summary.deletions,
        expanded: this.expanded, onToggle: this.onToggle })
      if (this.summary.partial) {
        Text($r('app.string.v171_changesPartial')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
      }
      if (this.expanded) {
        ForEach(this.summary.paths, (path: string, index: number) => {
          Row({ space: UI_SPACE_INLINE }) {
            Text(this.summary.fileNames[index]).layoutWeight(1).fontSize(UI_FONT_SECONDARY)
              .fontColor($r('app.color.text_primary')).wordBreak(WordBreak.BREAK_ALL)
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(UI_FONT_CAPTION).fontColor([$r('app.color.text_tertiary')])
          }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
            .onClick(() => this.onOpen(path, this.summary.fileNames[index]))
        }, (path: string, index: number): string => String(index) + path)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_INLINE)
      .border({ width: 1, color: $r('app.color.border') }).borderRadius(UI_RADIUS_CONTAINER)
  }
}
