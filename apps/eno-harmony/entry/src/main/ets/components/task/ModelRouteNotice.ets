import { SystemCardPresentation } from '../../core/messages/SystemCardPresentation';
import { UI_FONT_SECONDARY, UI_FONT_CAPTION, UI_ICON_SIZE_COMPACT, UI_LIST_CLICK_EFFECT, UI_SPACE_INLINE,
  UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
export struct ModelRouteNotice {
  @Prop card: SystemCardPresentation = new SystemCardPresentation();
  @State private expanded: boolean = false;

  build() {
    Column({ space: UI_SPACE_TIGHT }) {
      Row({ space: UI_SPACE_INLINE }) {
        SymbolGlyph(this.card.routeKind === 'model-group' ? $r('sys.symbol.computer')
          : this.card.routeKind === 'plugin' ? $r('sys.symbol.puzzle') : $r('sys.symbol.flag'))
          .fontSize(UI_ICON_SIZE_COMPACT)
          .fontColor([$r('app.color.text_secondary')])
          .accessibilityLevel('no')
        Text(this.card.summary)
          .fontSize(UI_FONT_SECONDARY)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(UI_ICON_SIZE_COMPACT)
          .fontColor([$r('app.color.text_secondary')])
          .accessibilityLevel('no')
      }.width('100%')
      if (this.expanded) {
        Text(this.card.title)
          .fontSize(UI_FONT_SECONDARY)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        if (this.card.body) {
          Text(this.card.body)
            .fontSize(UI_FONT_CAPTION)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .justifyContent(FlexAlign.Center)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .accessibilityGroup(true)
    .accessibilityText(this.card.body ? this.card.title + ' · ' + this.card.body : this.card.title)
    .onClick((): void => { this.expanded = !this.expanded; })
  }
}
