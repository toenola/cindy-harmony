import { UiIconButton } from './UiActions';
import { UI_FONT_TITLE_S, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
export struct SettingsHeader {
  @Require @Prop heading: ResourceStr = '';
  @Prop backHidden: boolean = false;
  goBack: () => void = () => {};
  @BuilderParam trailing: () => void = this.empty;

  @Builder
  private empty() {}

  build() {
    Row({ space: UI_SPACE_TIGHT }) {
      if (!this.backHidden) {
        UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: getContext(this).resourceManager.getStringSync($r('app.string.acct_remoteDesktop_back').id), onAction: this.goBack })
      }
      Text(this.heading).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary')).layoutWeight(1).accessibilityGroup(true)
      this.trailing()
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: this.backHidden ? UI_SPACE_PAGE : UI_SPACE_INLINE, right: UI_SPACE_PAGE })
  }
}
