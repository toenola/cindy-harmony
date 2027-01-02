import { AppAppearance } from '../../core/settings/AppAppearance';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { USER_BUBBLE_PRESETS, bubbleHueColor, userBubbleSeed } from '../../core/settings/display';
import { bubbleColors, bubbleHexHue, validBubbleHex } from '../../core/settings/UserBubble';
import { paneSheetNodeId } from '../common/UiPaneSheet';
import { UiWindowPaneSheet } from '../common/UiWindowPaneSheet';
import { UiCard } from '../common/UiList';
import { UI_FONT_ACTION, UI_FONT_SECONDARY, UI_ICON_SIZE_STANDARD, UI_RADIUS_CONTENT, UI_RADIUS_PILL, UI_SPACE_GROUP,
  UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT } from '../UiKit';
import { UiSheetPrimaryButton } from '../common/UiActions';
import { SelectionMark } from '../settings/ImageChoice';
import { SETTINGS_ROW_INSET, SETTINGS_ROW_MIN_HEIGHT } from '../common/UiSurfaceTokens';

@Component
export struct UserBubbleEditor {
  @StorageProp('cindyUserBubble') preference: string = 'default';
  @StorageProp('cindyColorMode') mode: number = -1;
  @StorageProp('cindyLanguage') language: string = '';
  close: () => void = () => {};
  @State private saving: boolean = false;
  @State private failed: boolean = false;
  @State private selected: string = 'default';
  @State private hex: string = '';
  @State private hexFocused: boolean = false;
  private readonly hexInputId: string = paneSheetNodeId();
  @State private hue: number = 0;

  private label(key: string): string {
    return getContext(this).resourceManager.getStringByNameSync('display_bubble_' + key);
  }

  private canApply(): boolean {
    return validBubbleHex(this.hex) || (!this.hex && !this.selected.startsWith('#'));
  }

  private async saveColor(): Promise<void> {
    if (this.saving) return;
    this.saving = true;
    try {
      await AppAppearance.instance.bubble(this.selected);
      this.close();
    } catch (_) { this.failed = true; }
    finally { this.saving = false; }
  }

  @Builder
  private presetChoice(key: string) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: UI_SPACE_TIGHT }) {
        Text(this.label(key)).fontSize(UI_FONT_ACTION).fontWeight(FontWeight.Medium)
          .fontColor(bubbleColors(key, this.mode)?.foreground ?? $r('app.color.text_primary'))
          .backgroundColor(bubbleColors(key, this.mode)?.background ?? $r('app.color.bg_card'))
          .borderRadius(UI_RADIUS_PILL)
          .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
        SelectionMark({ chosen: this.selected === key })
      }.accessibilityLevel('no-hide-descendants')
    }
    .buttonStyle(ButtonStyleMode.TEXTUAL).backgroundColor(Color.Transparent).borderRadius(UI_RADIUS_CONTENT)
    .padding(0).margin(UI_SPACE_TIGHT)
    .accessibilityLevel('yes').accessibilityText(this.label(key)).accessibilitySelected(this.selected === key)
    .onClick(() => { this.selected = key; this.hex = ''; })
  }

  @Builder
  private editor() {
    Column({ space: UI_SPACE_GROUP }) {
      UiCard() {
        Column({ space: UI_SPACE_INLINE }) {
          Text(this.label('sampleUser')).alignSelf(ItemAlign.End).padding(14).borderRadius(16)
            .backgroundColor(bubbleColors(this.selected, this.mode)?.background ?? $r('app.color.bg_card'))
            .fontColor(bubbleColors(this.selected, this.mode)?.foreground ?? $r('app.color.text_primary'))
            .border({ width: 1, color: bubbleColors(this.selected, this.mode)?.border ?? $r('app.color.chat_bubble_border') })
          Text(this.label('sampleAssistant')).fontColor($r('app.color.text_primary'))
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
      UiCard() {
        Column({ space: UI_SPACE_INLINE }) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(USER_BUBBLE_PRESETS, (key: string) => {
              this.presetChoice(key)
            }, (key: string): string => key + this.selected + this.mode + this.language)
          }
          Text(this.label('custom'))
          Row({ space: 8 }) {
            TextInput({ text: this.hex, placeholder: '#RRGGBB' }).layoutWeight(1).maxLength(7)
              .id(this.hexInputId)
              .onFocus(() => { this.hexFocused = true; })
              .onBlur(() => { this.hexFocused = false; })
              .onChange((value: string) => {
                this.hex = value;
                if (validBubbleHex(value)) {
                  this.selected = value;
                  this.hue = bubbleHexHue(value);
                }
              })
            Circle().width(28).height(28).fill(userBubbleSeed(this.selected) ?? $r('app.color.bg_card'))
          }
          Slider({ min: 0, max: 359, value: this.hue }).accessibilityText(this.label('hue'))
            .trackColor(new LinearGradient([{ color: '#ff0000', offset: 0 }, { color: '#ffff00', offset: 0.166 },
              { color: '#00ff00', offset: 0.333 }, { color: '#00ffff', offset: 0.5 }, { color: '#0000ff', offset: 0.666 },
              { color: '#ff00ff', offset: 0.833 }, { color: '#ff0000', offset: 1 }]))
            .onChange((value: number) => {
              this.hue = value;
              this.selected = bubbleHueColor(value);
              this.hex = this.selected;
            })
          Text(this.label('hint')).fontColor($r('app.color.text_secondary'))
        }.width('100%').alignItems(HorizontalAlign.Start)
      }
    }.width('100%').padding(UI_SPACE_PAGE).alignItems(HorizontalAlign.Start).enabled(!this.saving)
  }

  @Builder
  private editorFooter() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.failed) { Text(this.label('saveFailed')).fontColor($r('app.color.danger')) }
      UiSheetPrimaryButton({ label: this.label(this.failed ? 'retry' : 'apply'), actionEnabled: this.canApply(),
        onAction: (): void => { void this.saveColor(); } })
    }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE }).enabled(!this.saving)
  }

  aboutToAppear(): void {
    this.selected = this.preference;
    this.hex = this.preference.startsWith('#') ? this.preference : '';
    if (this.hex) this.hue = bubbleHexHue(this.hex);
  }

  build() {
    UiWindowPaneSheet({ heading: $r('app.string.display_bubble_title'), hasFooter: true, fitContent: true, onRequestClose: this.close,
      focusedInputId: this.hexFocused ? this.hexInputId : '',
      footer: (): void => { this.editorFooter(); },
      content: (): void => { this.editor(); } })
  }
}

@Component
export struct UserBubblePanel {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @StorageProp('cindyUserBubble') preference: string = 'default';
  @StorageProp('cindyLanguage') private language: string = '';
  showEditor: () => void = () => {};

  private presetName(_language: string): string {
    return getContext(this).resourceManager.getStringByNameSync('display_bubble_' +
      (this.preference.startsWith('#') ? 'custom' : this.preference));
  }

  build() {
    Row() {
      Text($r('app.string.display_bubble_title')).layoutWeight(1).fontWeight(FontWeight.Medium)
        .fontSize(readingFont(UI_FONT_ACTION, this.readingSize)).fontColor($r('app.color.text_primary'))
      Circle().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD)
        .fill(userBubbleSeed(this.preference) ?? $r('app.color.bg_card')).stroke($r('app.color.border')).strokeWidth(1)
        .margin({ left: UI_SPACE_INLINE }).accessibilityLevel('no')
      Text(this.presetName(this.language))
        .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
        .margin({ left: UI_SPACE_INLINE })
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(readingFont(UI_FONT_ACTION, this.readingSize)).fontColor([$r('app.color.text_tertiary')])
        .flexShrink(0).margin({ left: UI_SPACE_TIGHT }).accessibilityLevel('no')
    }
    .width('100%')
    .constraintSize({ minHeight: SETTINGS_ROW_MIN_HEIGHT })
    .padding({ left: SETTINGS_ROW_INSET, right: SETTINGS_ROW_INSET })
    .focusable(true)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .onClick((): void => this.showEditor())
  }
}
