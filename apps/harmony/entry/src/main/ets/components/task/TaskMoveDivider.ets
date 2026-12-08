import { UI_RADIUS_PILL, uiFontSize, uiLineHeight } from '../UiKit';

@Component
export struct TaskMoveDivider {
  @Prop title: string = '';
  @Prop detail: string = '';

  build() {
    Column({ space: 4 }) {
      Row({ space: 8 }) {
        Divider().color($r('app.color.border')).layoutWeight(1)
        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.desktop_badge_arrowshape_turn_up_right'))
            .fontSize(uiFontSize(11))
            .fontColor([$r('app.color.text_tertiary')])
          Text(this.title)
            .fontSize(uiFontSize(11))
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
        }
        .constraintSize({ maxWidth: '80%' })
        .padding({ left: 9, right: 9, top: 5, bottom: 5 })
        .backgroundColor($r('app.color.bg_chip'))
        .border({ width: 1, color: $r('app.color.border') })
        .borderRadius(UI_RADIUS_PILL)
        Divider().color($r('app.color.border')).layoutWeight(1)
      }
      .width('100%')
      if (this.detail.length > 0) {
        Text(this.detail)
          .fontSize(uiFontSize(12))
          .lineHeight(uiLineHeight(18))
          .fontColor($r('app.color.text_tertiary'))
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ left: 24, right: 24 })
      }
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .accessibilityGroup(true)
    .accessibilityText(this.detail.length > 0 ? this.title + '\n' + this.detail : this.title)
  }
}
