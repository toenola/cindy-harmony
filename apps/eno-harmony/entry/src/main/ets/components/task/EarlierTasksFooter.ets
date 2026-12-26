import { EarlierTasksState } from '../../core/tasks/EarlierTaskPages';
import { UI_FONT_CAPTION, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../UiKit';
import { UiActionButton } from '../common/UiActions';

@Component
export struct EarlierTasksFooter {
  @Prop deviceName: string = '';
  @Prop hinted: boolean = true;
  @Require @Prop state: EarlierTasksState = 'idle';
  @Require onLoad: () => void = (): void => {};

  build() {
    Column() {
      if (this.hinted) {
        Text() {
          if (this.deviceName) { Span(this.deviceName + ' · ') }
          Span($r('app.string.g2_earlier_more'))
        }.fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
      }
      UiActionButton({ compact: true, actionEnabled: this.state !== 'loading',
        label: this.state === 'loading' ? $r('app.string.g2_earlier_loading')
          : this.state === 'retry' ? $r('app.string.g2_earlier_retry') : $r('app.string.g2_earlier_load'),
        onAction: (): void => this.onLoad() })
    }.width('100%').alignItems(HorizontalAlign.Center)
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
  }
}
