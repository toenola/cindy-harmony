import { UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_LIST_CLICK_EFFECT, UI_RADIUS_CONTAINER, UI_SPACE_PAGE, UI_SPACE_TIGHT } from '../UiKit';
import { DRAWER_COMPANION_GAP, DRAWER_COMPANION_MIN_HEIGHT, DRAWER_COMPANION_PADDING_X,
  DRAWER_COMPANION_PADDING_Y, DRAWER_COMPANION_ROW_GAP } from '../common/UiSurfaceTokens';
import { surfaceSelectionFill } from '../common/UiSurfaceModifiers';

interface DrawerCompanionDetail {
  label: ResourceStr;
}

@Component
export struct DrawerCompanionRow {
  @Prop title: string = '';
  @Prop deviceLabel: string = '';
  @Prop preview: ResourceStr = '';
  @Prop pinned: boolean = false;
  @Prop selected: boolean = false;
  @BuilderParam avatar: () => void;
  @BuilderParam badge: () => void = this.emptyBadge;
  onOpen: () => void = (): void => {};

  @Builder
  private emptyBadge() {}

  @Builder
  private detail($$: DrawerCompanionDetail) {
    Text($$.label || ' ').fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .accessibilityLevel($$.label ? 'auto' : 'no')
  }

  build() {
    Row({ space: DRAWER_COMPANION_GAP }) {
      this.avatar()
      Column({ space: UI_SPACE_TIGHT }) {
        if (this.pinned) {
          Text($r('app.string.link162_pinned')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.accent'))
        }
        Text(this.title).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        this.detail({ label: this.deviceLabel || this.preview })
        this.detail({ label: this.deviceLabel ? this.preview : '' })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      this.badge()
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(UI_FONT_SECONDARY).fontColor([$r('app.color.text_tertiary')])
    }
    .constraintSize({ minHeight: DRAWER_COMPANION_MIN_HEIGHT })
    .padding({ left: DRAWER_COMPANION_PADDING_X, right: DRAWER_COMPANION_PADDING_X,
      top: DRAWER_COMPANION_PADDING_Y, bottom: DRAWER_COMPANION_PADDING_Y })
    .margin({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: DRAWER_COMPANION_ROW_GAP })
    .backgroundColor(this.selected ? surfaceSelectionFill(true) : Color.Transparent)
    .borderRadius(UI_RADIUS_CONTAINER)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .focusable(true)
    .onClick(this.onOpen)
  }
}
