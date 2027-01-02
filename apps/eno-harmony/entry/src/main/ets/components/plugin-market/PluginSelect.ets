import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_SECONDARY, UI_RADIUS_PILL, UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
export struct PluginSelect {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop options: string[] = [];
  @Require @Prop selectedIndex: number = 0;
  @Require @Prop face: string = '';
  @Require @Prop spoken: string = '';
  @Prop selectEnabled: boolean = true;
  onPick: (index: number) => void = (_index: number): void => {};

  build() {
    Select(this.options.map((option: string): SelectOption => ({ value: option })))
      .selected(this.selectedIndex)
      .value(this.face)
      .font({ size: readingFont(UI_FONT_SECONDARY, this.readingSize), weight: FontWeight.Medium })
      .fontColor($r('app.color.text_primary'))
      .backgroundColor($r('sys.color.segment_button_v2_tab_button_background'))
      .borderRadius(UI_RADIUS_PILL)
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
      .enabled(this.selectEnabled)
      .accessibilityText(this.spoken)
      .onSelect((index: number): void => this.onPick(index))
  }
}
