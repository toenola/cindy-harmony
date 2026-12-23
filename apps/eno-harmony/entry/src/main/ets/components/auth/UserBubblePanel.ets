import { AppAppearance } from '../../core/settings/AppAppearance';
import { USER_BUBBLE_PRESETS, bubbleHueColor, userBubbleSeed } from '../../core/settings/display';
import { bubbleColors, bubbleHexHue, validBubbleHex } from '../../core/settings/UserBubble';
import { paneSheetNodeId } from '../common/UiPaneSheet';
import { UiWindowPaneSheet } from '../common/UiWindowPaneSheet';
import { UiCard } from '../common/UiList';
import { UI_SPACE_GROUP, UI_SPACE_PAGE, UI_SPACE_INLINE } from '../UiKit';
import { SHEET_PRIMARY_ACTION_HEIGHT, SHEET_DISABLED_OPACITY, SELECTION_OUTLINE_WIDTH } from '../common/UiSurfaceTokens';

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
              Button(this.label(key)).fontColor(bubbleColors(key, this.mode)?.foreground ?? $r('app.color.text_primary'))
                .backgroundColor(bubbleColors(key, this.mode)?.background ?? $r('app.color.bg_card'))
                .border({ width: this.selected === key ? SELECTION_OUTLINE_WIDTH : 0, color: $r('app.color.accent') }).margin(4)
                .onClick(() => { this.selected = key; this.hex = ''; })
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
      Button(this.label(this.failed ? 'retry' : 'apply'), { type: ButtonType.Capsule })
        .width('100%').height(SHEET_PRIMARY_ACTION_HEIGHT).backgroundColor($r('app.color.chat_cta')).fontColor($r('app.color.chat_cta_text'))
        .enabled(this.canApply()).opacity(this.canApply() ? 1 : SHEET_DISABLED_OPACITY).onClick(() => { void this.saveColor(); })
    }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE }).enabled(!this.saving)
  }

  aboutToAppear(): void {
    this.selected = this.preference;
    this.hex = this.preference.startsWith('#') ? this.preference : '';
    if (this.hex) this.hue = bubbleHexHue(this.hex);
  }

  build() {
    UiWindowPaneSheet({ heading: $r('app.string.display_bubble_title'), hasFooter: true, onRequestClose: this.close,
      focusedInputId: this.hexFocused ? this.hexInputId : '',
      footer: (): void => { this.editorFooter(); },
      content: (): void => { this.editor(); } })
  }
}

@Component
export struct UserBubblePanel {
  @StorageProp('cindyUserBubble') preference: string = 'default';
  showEditor: () => void = () => {};

  private label(key: string): string {
    return getContext(this).resourceManager.getStringByNameSync('display_bubble_' + key);
  }

  build() {
    Row({ space: 10 }) {
      Text(this.label('title')).layoutWeight(1).fontColor($r('app.color.text_primary'))
      Circle().width(24).height(24).fill(userBubbleSeed(this.preference) ?? $r('app.color.bg_card'))
      Text(this.label(this.preference.startsWith('#') ? 'custom' : this.preference)).fontColor($r('app.color.text_secondary'))
    }.width('100%').constraintSize({ minHeight: 48 }).padding({ left: 16, right: 16 })
      .onClick(() => this.showEditor())
  }
}
