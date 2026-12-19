import { SHEET_GLASS_LEVEL } from './UiSurfaceTokens';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_BODY, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { UiIconButton } from './UiActions';
import { uiAccessibleString } from './UiAccessibility';
import { glassTint, LocalControl } from './UiSurfaceModifiers';

@Component
export struct UiSingleLineInput {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop value: string = '';
  @Prop label: ResourceStr = '';
  @Prop fieldEnabled: boolean = true;
  @Prop canSave: boolean = false;
  @Prop generating: boolean = false;
  onChange: (value: string) => void = () => {};
  onCancel: () => void = () => {};
  onSave: () => void = () => {};
  onGenerate?: () => void;

  build() {
    Row({ space: UI_SPACE_INLINE }) {
      Row() {
        TextInput({ placeholder: this.label, text: this.value })
          .layoutWeight(1)
          .fontSize(UI_FONT_BODY)
          .placeholderFont({ size: UI_FONT_BODY })
          .backgroundColor(Color.Transparent)
          .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
          .defaultFocus(true)
          .enableKeyboardOnFocus(true)
          .enterKeyType(EnterKeyType.Done)
          .accessibilityText(uiAccessibleString(this.getUIContext(), this.label))
          .enabled(this.fieldEnabled)
          .onChange((value: string) => this.onChange(value))
          .onSubmit(() => { if (this.canSave) this.onSave(); })
        if (this.value.length > 0) {
          UiIconButton({ glyph: $r('sys.symbol.xmark'),
            label: uiAccessibleString(this.getUIContext(), $r('app.string.v12_clear')),
            actionEnabled: this.fieldEnabled, onAction: () => this.onChange('') })
        }
        if (this.onGenerate !== undefined) {
          UiIconButton({ glyph: $r('sys.symbol.wand_and_stars'),
            label: uiAccessibleString(this.getUIContext(), $r('app.string.task_detail_ai_title')),
            actionEnabled: this.fieldEnabled, loading: this.generating,
            loadingLabel: $r('app.string.task_detail_ai_title'), onAction: () => this.onGenerate?.() })
        }
      }.layoutWeight(1).attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode), true))
      UiIconButton({ glyph: $r('sys.symbol.xmark'),
        label: uiAccessibleString(this.getUIContext(), $r('app.string.v139_home_cancel')),
        localGlass: true, glassUnderlay: SHEET_GLASS_LEVEL, actionEnabled: this.fieldEnabled, onAction: () => this.onCancel() })
      UiIconButton({ glyph: $r('sys.symbol.checkmark'),
        label: uiAccessibleString(this.getUIContext(), $r('app.string.v139_home_save')),
        localGlass: true, glassUnderlay: SHEET_GLASS_LEVEL, iconRole: 'accent', actionEnabled: this.canSave, onAction: () => this.onSave() })
    }
    .width('100%')
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_PAGE })
  }
}
