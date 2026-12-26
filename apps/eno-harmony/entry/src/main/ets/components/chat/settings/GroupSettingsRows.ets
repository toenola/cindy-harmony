import { TeammateRosterEntry } from '../../../core/tasks/TeammateRoster';
import { TeammateAvatar } from '../../TeammateAvatar';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_ACTION_SMALL, UI_FONT_BODY, UI_FONT_CAPTION, UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT,
  UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../../UiKit';
import { uiAccessibleString } from '../../common/UiAccessibility';
import { UiIconButton } from '../../common/UiActions';
import { UiListRow } from '../../common/UiList';
import { uiMenuOptions } from '../../common/UiOverlay';
import { glassTint, LocalControl, surfaceContentOpacity, surfaceSelectionFill } from '../../common/UiSurfaceModifiers';
import { DRAWER_COMPANION_MIN_HEIGHT, GROUP_SETTINGS_ROW_AVATAR, SHEET_GLASS_LEVEL, UI_RADIUS_CONTROL } from '../../common/UiSurfaceTokens';

export const GROUP_HINT_LINES = 8;

export type GroupRowTrailing = 'none' | 'chevron' | 'more' | 'add' | 'check';

const TRAILING_GLYPHS: Record<string, Resource> = {
  'chevron': $r('sys.symbol.chevron_right'),
  'more': $r('sys.symbol.ellipsis_circle'),
  'add': $r('sys.symbol.plus'),
  'check': $r('sys.symbol.checkmark'),
};

@Component
export struct GroupPersonRow {
  @Require @Prop label: ResourceStr = '';
  @Prop hint?: ResourceStr;
  @Prop avatar: TeammateRosterEntry = new TeammateRosterEntry();
  @Prop online: boolean = true;
  @Prop detail?: ResourceStr;
  @Prop value?: ResourceStr;
  @Prop badge?: ResourceStr;
  @Prop tag?: ResourceStr;
  @Prop dimmed: boolean = false;
  @Prop checkedRow: boolean = false;
  @Prop trailing: GroupRowTrailing = 'none';
  @Prop rowEnabled: boolean = true;
  onRowClick?: () => void;

  private spokenLabel(): string {
    return [this.label, this.badge, this.tag, this.value, this.detail, this.hint]
      .map((entry: ResourceStr | undefined): string => uiAccessibleString(this.getUIContext(), entry))
      .filter((entry: string): boolean => entry.length > 0).join(' · ');
  }

  @Builder
  private rowContent() {
    Row({ space: UI_SPACE_GROUP }) {
      TeammateAvatar({ teammate: this.avatar, diameter: GROUP_SETTINGS_ROW_AVATAR, online: this.online })
        .opacity(surfaceContentOpacity(!this.dimmed))
      Column({ space: UI_SPACE_TIGHT }) {
        Row({ space: UI_SPACE_INLINE }) {
          Text(this.label).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary')).flexShrink(1)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.badge !== undefined) {
            Text(this.badge).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).maxLines(1).flexShrink(0)
          }
          if (this.tag !== undefined) {
            Text(this.tag).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.accent')).maxLines(1).flexShrink(0)
          }
        }.width('100%')
        if (this.detail !== undefined) {
          Text(this.detail).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
            .width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if (this.hint !== undefined) {
          Text(this.hint).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).width('100%')
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (this.value !== undefined) {
        Text(this.value).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          .constraintSize({ maxWidth: '40%' }).textAlign(TextAlign.End)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (this.trailing !== 'none') {
        SymbolGlyph(TRAILING_GLYPHS[this.trailing]).fontSize(UI_ICON_SIZE_COMPACT).flexShrink(0)
          .fontColor([this.trailing === 'check' ? $r('app.color.accent') : $r('app.color.text_secondary')])
      }
    }
    .width('100%').constraintSize({ minHeight: DRAWER_COMPANION_MIN_HEIGHT })
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
    .focusable(false).accessibilityLevel('no-hide-descendants')
  }

  build() {
    if (this.onRowClick !== undefined) {
      Button() { this.rowContent() }
        .type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL)
        .backgroundColor(surfaceSelectionFill(this.checkedRow))
        .borderRadius(UI_RADIUS_CONTROL).width('100%').padding(0)
        .constraintSize({ minHeight: DRAWER_COMPANION_MIN_HEIGHT })
        .enabled(this.rowEnabled)
        .accessibilitySelected(this.checkedRow)
        .accessibilityLevel('yes').accessibilityText(this.spokenLabel())
        .onClick((): void => { if (this.rowEnabled) this.onRowClick?.(); })
    } else {
      Column() { this.rowContent() }.width('100%').focusable(false)
        .accessibilityLevel('yes').accessibilityText(this.spokenLabel())
    }
  }
}

export interface GroupChoice {
  id: string;
  label: ResourceStr;
}

@Component
export struct GroupChoiceRow {
  @Require @Prop label: ResourceStr = '';
  @Prop detail?: ResourceStr;
  @Prop value?: ResourceStr;
  @Prop current: string = '';
  @Prop options: GroupChoice[] = [];
  @Prop rowEnabled: boolean = true;
  @State private menuOpen: boolean = false;
  onChoose: (id: string) => void = (): void => {};

  private currentLabel(): ResourceStr {
    return this.value ?? this.options.find((option: GroupChoice): boolean => option.id === this.current)?.label ?? '';
  }

  @Builder
  private menu() {
    Menu() {
      ForEach(this.options, (option: GroupChoice) => {
        MenuItem({ content: option.label }).selected(option.id === this.current).selectIcon(true)
          .onClick((): void => {
            this.menuOpen = false;
            if (this.rowEnabled && option.id !== this.current) this.onChoose(option.id);
          })
      }, (option: GroupChoice): string => option.id + ':' + String(option.id === this.current))
    }
  }

  @Builder
  private valueAnchor() {
    Row({ space: UI_SPACE_TIGHT }) {
      Text(this.currentLabel()).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.End).flexShrink(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(UI_ICON_SIZE_COMPACT).flexShrink(0)
        .fontColor([$r('app.color.text_secondary')])
    }
    .constraintSize({ maxWidth: '45%' })
    .bindMenu(this.menuOpen, this.menu(), uiMenuOptions((): void => { this.menuOpen = false; }, Placement.BottomRight))
  }

  build() {
    UiListRow({ label: this.label, detail: this.detail, detailLines: GROUP_HINT_LINES, value: this.currentLabel(),
      hasTrailing: true, trailing: (): void => this.valueAnchor(), rowEnabled: this.rowEnabled,
      onRowClick: (): void => { this.menuOpen = true; } })
  }
}

@Component
export struct GroupPillButton {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop label: ResourceStr = '';
  @Prop glyph?: Resource;
  @Prop opensMenu: boolean = false;
  @Prop actionEnabled: boolean = true;
  onAction: () => void = (): void => {};

  build() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: UI_SPACE_TIGHT }) {
        if (this.glyph !== undefined) {
          SymbolGlyph(this.glyph).fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_primary')])
        }
        Text(this.label).fontSize(UI_FONT_ACTION_SMALL).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).maxLines(1)
        if (this.opensMenu) {
          SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(UI_SPACE_PAGE).fontColor([$r('app.color.text_secondary')])
        }
      }
    }
    .buttonStyle(ButtonStyleMode.TEXTUAL).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP }).enabled(this.actionEnabled)
    .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode), true))
    .onClick((): void => this.onAction())
  }
}

@Component
export struct GroupTextField {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop value: string = '';
  @Prop label: ResourceStr = '';
  @Prop placeholder: ResourceStr = '';
  @Prop hint?: ResourceStr;
  @Prop limit: number = 40;
  @Prop multiline: boolean = false;
  @Prop fieldEnabled: boolean = true;
  @Prop fieldId: string = '';
  onInput: (value: string) => void = (): void => {};
  onFocusField: (id: string) => void = (): void => {};

  build() {
    Column({ space: UI_SPACE_INLINE }) {
      Text(this.label).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
      if (this.multiline) {
        TextArea({ text: this.value, placeholder: this.placeholder }).id(this.fieldId)
          .width('100%').constraintSize({ minHeight: 120, maxHeight: 240 })
          .fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).maxLength(this.limit)
          .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode)))
          .enabled(this.fieldEnabled).accessibilityText(uiAccessibleString(this.getUIContext(), this.label))
          .onFocus((): void => this.onFocusField(this.fieldId))
          .onBlur((): void => this.onFocusField(''))
          .onChange((value: string): void => this.onInput(value))
      } else {
        TextInput({ text: this.value, placeholder: this.placeholder }).id(this.fieldId)
          .width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
          .fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).maxLength(this.limit)
          .enterKeyType(EnterKeyType.Done)
          .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode), true))
          .enabled(this.fieldEnabled).accessibilityText(uiAccessibleString(this.getUIContext(), this.label))
          .onFocus((): void => this.onFocusField(this.fieldId))
          .onBlur((): void => this.onFocusField(''))
          .onChange((value: string): void => this.onInput(value))
      }
      if (this.hint !== undefined) { GroupNote({ note: this.hint }) }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct GroupSearchField {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop value: string = '';
  @Prop label: ResourceStr = '';
  onInput: (value: string) => void = (): void => {};

  build() {
    Row({ space: UI_SPACE_INLINE }) {
      SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(UI_ICON_SIZE_COMPACT)
        .fontColor([$r('app.color.text_secondary')]).accessibilityLevel('no')
      TextInput({ text: this.value, placeholder: this.label }).layoutWeight(1)
        .fontSize(UI_FONT_BODY).placeholderFont({ size: UI_FONT_BODY }).fontColor($r('app.color.text_primary'))
        .backgroundColor(Color.Transparent).padding(0)
        .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).enterKeyType(EnterKeyType.Search)
        .accessibilityText(uiAccessibleString(this.getUIContext(), this.label))
        .onChange((value: string): void => this.onInput(value))
      if (this.value.length > 0) {
        UiIconButton({ glyph: $r('sys.symbol.xmark'),
          label: uiAccessibleString(this.getUIContext(), $r('app.string.v12_clear')),
          onAction: (): void => this.onInput('') })
      }
    }
    .width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_TIGHT })
    .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode), true))
  }
}

@Component
export struct GroupNote {
  @Prop note: ResourceStr = '';
  @Prop centered: boolean = false;

  build() {
    Text(this.note).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).width('100%')
      .textAlign(this.centered ? TextAlign.Center : TextAlign.Start)
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
  }
}
