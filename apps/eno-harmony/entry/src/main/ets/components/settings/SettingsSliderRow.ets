import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_ACTION, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT, UI_ICON_SIZE_STANDARD, UI_SPACE_INLINE,
  UI_TOUCH_TARGET_MIN } from '../UiKit';
import { uiAccessibleString } from '../common/UiAccessibility';

@Component
export struct SettingsSliderRow {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop label: ResourceStr = '';
  @Require @Prop stepLabels: string[] = [];
  @Require @Prop @Watch('showSaved') savedIndex: number = 0;
  @Require @Prop smallGlyph: Resource = $r('sys.symbol.textformat');
  @Require @Prop largeGlyph: Resource = $r('sys.symbol.textformat');
  @Prop rowEnabled: boolean = true;
  @State private shownIndex: number = 0;
  private committing: boolean = false;
  onPreview: (index: number) => void = (_index: number): void => {};
  onCommit: (index: number) => Promise<boolean> = async (_index: number): Promise<boolean> => true;

  aboutToAppear(): void { this.shownIndex = this.savedIndex; }

  private showSaved(): void { this.show(this.savedIndex); }

  private show(index: number): void {
    if (index === this.shownIndex) return;
    this.shownIndex = index;
    this.onPreview(index);
  }

  private async commit(): Promise<void> {
    if (this.committing || this.shownIndex === this.savedIndex) return;
    this.committing = true;
    const saved = await this.onCommit(this.shownIndex);
    this.committing = false;
    if (!saved) this.showSaved();
  }

  private slide(value: number, mode: SliderChangeMode): void {
    this.show(Math.round(value));
    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) void this.commit();
  }

  build() {
    Column({ space: UI_SPACE_INLINE }) {
      Row({ space: UI_SPACE_INLINE }) {
        Text(this.label)
          .fontSize(readingFont(UI_FONT_ACTION, this.readingSize))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        Text(this.stepLabels[this.shownIndex])
          .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
          .fontColor($r('app.color.text_secondary'))
      }
      .width('100%')
      .accessibilityLevel('no-hide-descendants')
      Row({ space: UI_SPACE_INLINE }) {
        SymbolGlyph(this.smallGlyph).fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_secondary')])
          .accessibilityLevel('no')
        Slider({ value: this.shownIndex, min: 0, max: this.stepLabels.length - 1, step: 1, style: SliderStyle.InSet })
          .showSteps(true)
          .layoutWeight(1)
          .enabled(this.rowEnabled)
          .accessibilityText(uiAccessibleString(this.getUIContext(), this.label) + ' · ' + this.stepLabels[this.shownIndex])
          .onChange((value: number, mode: SliderChangeMode): void => this.slide(value, mode))
        SymbolGlyph(this.largeGlyph).fontSize(UI_ICON_SIZE_STANDARD).fontColor([$r('app.color.text_secondary')])
          .accessibilityLevel('no')
      }
      .width('100%')
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    }
    .width('100%')
  }
}
