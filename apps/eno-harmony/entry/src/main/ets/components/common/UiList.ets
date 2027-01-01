import { READING_SIZE_KEY, DEFAULT_READING_SIZE, readingFont } from '../../core/settings/ReadingAppearance';
import { OperationType, SubHeader } from '@kit.ArkUI';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_CAPTION, UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT,
  UI_RADIUS_CONTROL, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { uiAccessibleString } from './UiAccessibility';
import { newCardSurfaceId, cardIsOnGlass } from './UiGlassScope';
import { UiCardSurface, surfaceSelectionFill } from './UiSurfaceModifiers';

@Component
export struct UiCard {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @BuilderParam content: () => void = this.emptyContent;
  @Prop inset: number = UI_SPACE_PAGE;
  @Prop outlined: boolean = false;
  @State private onGlass: boolean = false;
  private readonly surfaceId: string = newCardSurfaceId();

  @Builder
  private emptyContent() {}

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(this.inset)
    .clip(this.outlined)
    .id(this.surfaceId)
    .attributeModifier(new UiCardSurface(this.onGlass, this.outlined, this.glassColorMode))
    .onAttach((): void => { this.onGlass = cardIsOnGlass(this.getUIContext(), this.surfaceId); })
  }
}

/** A single native Button owns an actionable row; its content slots never receive separate focus. */
@Component
export struct UiListRow {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop label: ResourceStr = '';
  @Prop value?: ResourceStr;
  @Prop detail?: ResourceStr;
  @Prop detailLines: number = 2;
  @Prop detailError: boolean = false;
  @Prop leadingGlyph?: Resource;
  @Prop hasTrailing: boolean = false;
  @BuilderParam trailing: () => void = this.emptyTrailing;
  @Prop destructive: boolean = false;
  @Prop leadingDot?: ResourceColor;
  @Prop checkedRow: boolean = false;
  @Prop switchValue?: boolean;
  @Prop showChevron: boolean = false;
  @Prop showUnselectedIndicator: boolean = false;
  @Prop rowMinHeight: number = UI_TOUCH_TARGET_MIN;
  @Prop rowEnabled: boolean = true;
  /** Optional localized status and specific action hint. The Button supplies the generic activation hint. */
  @Prop status?: ResourceStr;
  @Prop actionHint?: ResourceStr;
  onRowClick?: () => void;

  private spokenLabel(): string {
    const context = this.getUIContext();
    return [this.label, this.value, this.detail, this.status]
      .map((entry: ResourceStr | undefined): string => uiAccessibleString(context, entry))
      .filter((entry: string): boolean => entry.length > 0)
      .join(' · ');
  }

  @Builder
  private emptyTrailing() {}

  @Builder
  private rowContent() {
    Row({ space: UI_SPACE_INLINE }) {
      if (this.leadingDot !== undefined) {
        Circle().width(UI_SPACE_INLINE).height(UI_SPACE_INLINE).fill(this.leadingDot)
      }
      if (this.leadingGlyph !== undefined) {
        SymbolGlyph(this.leadingGlyph).fontSize(UI_ICON_SIZE_COMPACT)
          .fontColor([$r('app.color.text_secondary')]).flexShrink(0)
      }
      Column({ space: UI_SPACE_TIGHT }) {
        Text(this.label)
          .fontSize(readingFont(UI_FONT_LIST_TITLE, this.readingSize)).fontWeight(FontWeight.Medium)
          .fontColor(this.destructive ? $r('app.color.danger') : $r('app.color.text_primary'))
          .width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.detail !== undefined) {
          Text(this.detail)
            .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
            .fontColor(this.detailError ? $r('app.color.danger') : $r('app.color.text_secondary'))
            .width('100%').maxLines(this.detailLines).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (this.hasTrailing) {
        this.trailing()
      } else if (this.value !== undefined) {
        Text(this.value)
          .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
          .constraintSize({ maxWidth: '45%' })
          .textAlign(TextAlign.End).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (this.switchValue !== undefined) {
        Toggle({ type: ToggleType.Switch, isOn: this.switchValue })
          .hitTestBehavior(HitTestMode.None).focusable(false)
      } else if (this.checkedRow) {
        SymbolGlyph($r('sys.symbol.checkmark')).fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.accent')])
      } else if (this.showChevron) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_secondary')])
          .flexShrink(0)
      } else if (this.showUnselectedIndicator) {
        SymbolGlyph($r('sys.symbol.circle'))
          .fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_secondary')])
          .flexShrink(0)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: this.rowMinHeight })
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
    .focusable(false)
    .accessibilityLevel('no-hide-descendants')
  }

  build() {
    if (this.onRowClick !== undefined) {
      Button() {
        this.rowContent()
      }
      .type(ButtonType.Normal)
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .backgroundColor(surfaceSelectionFill(this.checkedRow))
      .accessibilitySelected(this.checkedRow || this.switchValue === true)
      .borderRadius(UI_RADIUS_CONTROL)
      .width('100%')
      .constraintSize({ minHeight: this.rowMinHeight })
      .padding(0)
      .enabled(this.rowEnabled)
      .accessibilityLevel('yes')
      .accessibilityText(this.spokenLabel())
      .accessibilityDescription(uiAccessibleString(this.getUIContext(), this.actionHint))
      .onClick(() => { if (this.rowEnabled) this.onRowClick?.(); })
    } else {
      Column() {
        this.rowContent()
      }
      .width('100%')
      .focusable(false)
      .accessibilityLevel('yes')
      .accessibilityText(this.spokenLabel())
    }
  }
}

/** Migration counterpart to HarmonySettingsGroup. The owning page still holds the collapsed state. */
@Component
export struct UiListGroup {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop heading: ResourceStr = '';
  @Prop footer?: ResourceStr;
  @Prop outlined: boolean = false;
  @Prop headingHidden: boolean = false;
  @Prop expanded: boolean = true;
  /** Localized action for the current state, e.g. “Expand devices” or “Collapse devices”. */
  @Prop toggleLabel?: ResourceStr;
  onToggle?: () => void;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  private emptyContent() {}

  build() {
    Column({ space: UI_SPACE_INLINE }) {
      if (this.onToggle !== undefined && this.toggleLabel !== undefined) {
        SubHeader({
          primaryTitle: this.heading,
          operationType: OperationType.BUTTON,
          operationItem: [{ value: this.toggleLabel, action: () => this.onToggle?.() }],
        })
      } else if (!this.headingHidden) {
        SubHeader({ primaryTitle: this.heading })
      }
      if (this.onToggle === undefined || this.toggleLabel === undefined || this.expanded) {
        UiCard({ inset: 0, outlined: this.outlined }) {
          this.content()
        }
        if (this.footer !== undefined) {
          Text(this.footer)
            .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
            .fontColor($r('app.color.text_secondary'))
            .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
