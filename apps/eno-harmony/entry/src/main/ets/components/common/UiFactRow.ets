import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_SECONDARY, UI_SPACE_GROUP } from '../UiKit';
import { uiAccessibleString } from './UiAccessibility';

@Component
export struct UiFactRow {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop label: ResourceStr = '';
  @Require @Prop value: ResourceStr = '';

  build() {
    Row({ space: UI_SPACE_GROUP }) {
      Text(this.label).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
        .constraintSize({ maxWidth: '45%' })
      Text(this.value).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_primary'))
        .layoutWeight(1).textAlign(TextAlign.End)
    }
    .width('100%').alignItems(VerticalAlign.Top)
    .accessibilityGroup(true)
    .accessibilityText([this.label, this.value].map((part: ResourceStr): string =>
      uiAccessibleString(this.getUIContext(), part)).join(' · '))
  }
}
