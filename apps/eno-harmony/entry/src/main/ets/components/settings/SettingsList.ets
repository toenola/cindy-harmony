import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_ACTION, UI_FONT_CAPTION, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from '../UiKit';
import { uiAccessibleString } from '../common/UiAccessibility';
import { SETTINGS_DIVIDER_WIDTH, SETTINGS_ROW_FACE_INSET, SETTINGS_ROW_FACE_RADIUS, SETTINGS_ROW_ICON, SETTINGS_ROW_ICON_GLYPH,
  SETTINGS_ROW_INSET, SETTINGS_ROW_MIN_HEIGHT, SETTINGS_ROW_TEXT_START, SETTINGS_ROW_VALUE_MAX_WIDTH,
  SURFACE_DISABLED_CONTENT_OPACITY, UI_RADIUS_CARD, UI_RADIUS_PILL } from '../common/UiSurfaceTokens';

class SettingsRowSpeech implements AttributeModifier<ButtonAttribute> {
  private readonly toggles: boolean;
  private readonly checked: boolean | undefined;
  private readonly selected: boolean | undefined;

  constructor(toggles: boolean, checked: boolean | undefined, selected: boolean | undefined) {
    this.toggles = toggles;
    this.checked = checked;
    this.selected = selected;
  }

  applyNormalAttribute(instance: ButtonAttribute): void {
    instance.accessibilityRole(this.toggles ? AccessibilityRoleType.SWITCH : AccessibilityRoleType.BUTTON);
    if (this.toggles && this.checked !== undefined) instance.accessibilityChecked(this.checked);
    if (this.selected !== undefined) instance.accessibilitySelected(this.selected);
  }
}

@Component
export struct SettingsSection {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Prop heading?: ResourceStr;
  @Prop footer?: ResourceStr;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  private emptyContent() {}

  build() {
    Column() {
      if (this.heading !== undefined) {
        Text(this.heading)
          .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .padding({ left: SETTINGS_ROW_INSET, right: SETTINGS_ROW_INSET, top: UI_SPACE_GROUP, bottom: UI_SPACE_INLINE })
      }
      Column() {
        Column() {
          this.content()
        }
        .width('100%')
        .margin({ top: -SETTINGS_DIVIDER_WIDTH })
      }
      .width('100%')
      .backgroundColor($r('app.color.bg_card'))
      .borderRadius(UI_RADIUS_CARD)
      .clip(true)
      if (this.footer !== undefined) {
        Text(this.footer)
          .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
          .fontColor($r('app.color.text_secondary'))
          .padding({ left: SETTINGS_ROW_INSET, right: SETTINGS_ROW_INSET, top: UI_SPACE_INLINE })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

@Component
struct SettingsRowDivider {
  @Prop start: number = SETTINGS_ROW_INSET;
  @Prop concealed: boolean = false;

  build() {
    Divider()
      .strokeWidth(SETTINGS_DIVIDER_WIDTH)
      .color(this.concealed ? Color.Transparent : $r('app.color.border'))
      .margin({ left: this.start, right: SETTINGS_ROW_INSET })
      .accessibilityLevel('no')
  }
}

@Component
export struct SettingsRow {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop label: ResourceStr = '';
  @Prop detail?: ResourceStr;
  @Prop value?: ResourceStr;
  @Prop spokenStatus?: ResourceStr;
  @Prop icon?: Resource;
  @Prop iconTint: ResourceColor = $r('app.color.settings_icon_blue');
  @Prop chevron: boolean = false;
  @Prop chevronGlyph: Resource = $r('sys.symbol.chevron_right');
  @Prop switchValue?: boolean;
  @Prop checkedRow?: boolean;
  @Prop selectedRow?: boolean;
  @Prop dividerHidden: boolean = false;
  @Prop destructive: boolean = false;
  @Prop rowEnabled: boolean = true;
  @BuilderParam accessory?: () => void;
  onRowClick?: () => void;
  onSwitch?: (value: boolean) => void;

  private switchStandsAlone(): boolean {
    return this.switchValue !== undefined && this.onRowClick !== undefined;
  }

  private clickable(): boolean {
    return this.onRowClick !== undefined || this.switchValue !== undefined;
  }

  private toggle(): void {
    if (this.rowEnabled && this.switchValue !== undefined) this.onSwitch?.(!this.switchValue);
  }

  private activate(): void {
    if (!this.rowEnabled) return;
    if (this.onRowClick !== undefined) this.onRowClick();
    else this.toggle();
  }

  private spokenLabel(): string {
    const context = this.getUIContext();
    return [this.label, this.value, this.detail, this.spokenStatus]
      .map((entry: ResourceStr | undefined): string => uiAccessibleString(context, entry))
      .filter((entry: string): boolean => entry.length > 0)
      .join(' · ');
  }

  private speech(): SettingsRowSpeech {
    return new SettingsRowSpeech(this.switchValue !== undefined && !this.switchStandsAlone(), this.switchValue,
      this.checkedRow ?? this.selectedRow);
  }

  @Builder
  private iconDisc() {
    Stack() {
      SymbolGlyph(this.icon!).fontSize(SETTINGS_ROW_ICON_GLYPH).fontColor([$r('app.color.settings_icon_glyph')])
    }
    .width(SETTINGS_ROW_ICON)
    .height(SETTINGS_ROW_ICON)
    .margin({ right: SETTINGS_ROW_TEXT_START - SETTINGS_ROW_ICON - SETTINGS_ROW_INSET })
    .flexShrink(0)
    .borderRadius(UI_RADIUS_PILL)
    .backgroundColor(this.iconTint)
    .accessibilityLevel('no-hide-descendants')
  }

  @Builder
  private words() {
    Column({ space: UI_SPACE_TIGHT }) {
      Text(this.label)
        .fontSize(readingFont(UI_FONT_ACTION, this.readingSize))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.destructive ? $r('app.color.danger') : $r('app.color.text_primary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.detail !== undefined) {
        Text(this.detail)
          .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
          .fontColor($r('app.color.text_secondary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .padding({ top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
    .accessibilityLevel('no-hide-descendants')
  }

  @Builder
  private switchFace() {
    Toggle({ type: ToggleType.Switch, isOn: this.switchValue })
      .hitTestBehavior(HitTestMode.None)
      .focusable(false)
      .accessibilityLevel('no')
  }

  @Builder
  private tail() {
    if (this.value !== undefined) {
      Text(this.value)
        .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.End)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: SETTINGS_ROW_VALUE_MAX_WIDTH })
        .margin({ left: UI_SPACE_GROUP })
        .accessibilityLevel('no')
    }
    if (this.accessory !== undefined) {
      Row() {
        this.accessory()
      }
      .flexShrink(0)
      .margin({ left: UI_SPACE_INLINE })
      .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
    }
    if (this.switchStandsAlone()) {
      Stack() {
        this.switchFace()
      }
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
      .flexShrink(0)
      .margin({ left: UI_SPACE_GROUP })
      .hitTestBehavior(HitTestMode.Block)
      .accessibilityLevel('yes')
      .accessibilityRole(AccessibilityRoleType.SWITCH)
      .accessibilityText(uiAccessibleString(this.getUIContext(), this.label))
      .accessibilityChecked(this.switchValue === true)
      .onClick((): void => this.toggle())
    } else if (this.switchValue !== undefined) {
      Stack() {
        this.switchFace()
      }
      .flexShrink(0)
      .margin({ left: UI_SPACE_GROUP })
      .hitTestBehavior(HitTestMode.None)
    } else if (this.checkedRow !== undefined) {
      Stack() {
        if (this.checkedRow === true) {
          SymbolGlyph($r('sys.symbol.checkmark')).fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.accent')])
        }
      }
      .width(UI_ICON_SIZE_COMPACT)
      .height(UI_ICON_SIZE_COMPACT)
      .flexShrink(0)
      .margin({ left: UI_SPACE_GROUP })
      .accessibilityLevel('no-hide-descendants')
    } else if (this.chevron) {
      SymbolGlyph(this.chevronGlyph)
        .fontSize(readingFont(UI_FONT_ACTION, this.readingSize))
        .fontColor([$r('app.color.text_tertiary')])
        .flexShrink(0)
        .margin({ left: UI_SPACE_TIGHT })
        .accessibilityLevel('no')
    }
  }

  @Builder
  private face() {
    Row() {
      if (this.icon !== undefined) {
        this.iconDisc()
      }
      this.words()
      this.tail()
    }
    .width('100%')
    .constraintSize({ minHeight: SETTINGS_ROW_MIN_HEIGHT - 2 * SETTINGS_ROW_FACE_INSET })
    .padding({ left: SETTINGS_ROW_INSET - SETTINGS_ROW_FACE_INSET, right: SETTINGS_ROW_INSET - SETTINGS_ROW_FACE_INSET })
    .opacity(this.rowEnabled ? 1 : SURFACE_DISABLED_CONTENT_OPACITY)
    .focusable(false)
  }

  build() {
    Column() {
      SettingsRowDivider({ start: this.icon === undefined ? SETTINGS_ROW_INSET : SETTINGS_ROW_TEXT_START,
        concealed: this.dividerHidden || this.selectedRow === true })
      Column() {
        if (this.clickable()) {
          Button() {
            this.face()
          }
          .type(ButtonType.Normal)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .backgroundColor(this.selectedRow === true ? $r('app.color.bg_chip') : Color.Transparent)
          .borderRadius(SETTINGS_ROW_FACE_RADIUS)
          .width('100%')
          .constraintSize({ minHeight: SETTINGS_ROW_MIN_HEIGHT - 2 * SETTINGS_ROW_FACE_INSET })
          .padding(0)
          .enabled(this.rowEnabled)
          .accessibilityLevel('yes')
          .accessibilityText(this.spokenLabel())
          .attributeModifier(this.speech())
          .onClick((): void => this.activate())
        } else {
          Column() {
            this.face()
          }
          .width('100%')
          .accessibilityLevel('yes')
          .accessibilityText(this.spokenLabel())
        }
      }
      .width('100%')
      .padding(SETTINGS_ROW_FACE_INSET)
    }
    .width('100%')
  }
}

@Component
export struct SettingsCustomRow {
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  private emptyContent() {}

  build() {
    Column() {
      SettingsRowDivider()
      Column() {
        this.content()
      }
      .width('100%')
      .constraintSize({ minHeight: SETTINGS_ROW_MIN_HEIGHT })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Start)
      .padding(SETTINGS_ROW_INSET)
    }
    .width('100%')
  }
}

@Component
export struct SettingsTextRow {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop message: ResourceStr = '';
  @Prop tint: ResourceColor = $r('app.color.text_secondary');

  build() {
    Column() {
      SettingsRowDivider()
      Text(this.message)
        .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
        .fontColor(this.tint)
        .width('100%')
        .padding(SETTINGS_ROW_INSET)
    }
    .width('100%')
  }
}

@Component
export struct SettingsNote {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop message: ResourceStr = '';
  @Prop tint: ResourceColor = $r('app.color.text_secondary');

  build() {
    Text(this.message)
      .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
      .fontColor(this.tint)
      .width('100%')
      .padding({ left: SETTINGS_ROW_INSET, right: SETTINGS_ROW_INSET })
  }
}
