import { UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../UiKit';
import { uiAccessibleString } from './UiAccessibility';

@Component
export struct UiFactRow {
  @Require @Prop label: ResourceStr = '';
  @Require @Prop value: ResourceStr = '';

  build() {
    Row({ space: UI_SPACE_GROUP }) {
      Text(this.label).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        .constraintSize({ maxWidth: '45%' })
      Text(this.value).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary'))
        .layoutWeight(1).textAlign(TextAlign.End)
    }
    .width('100%').alignItems(VerticalAlign.Top)
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
    .accessibilityGroup(true)
    .accessibilityText([this.label, this.value].map((part: ResourceStr): string =>
      uiAccessibleString(this.getUIContext(), part)).join(' · '))
  }
}
