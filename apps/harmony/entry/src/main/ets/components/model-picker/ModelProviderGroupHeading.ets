import { UI_FONT_CAPTION, UI_FONT_LIST_TITLE } from '../UiKit';

@Component
export struct ModelProviderGroupHeading {
  @Prop title: string = '';
  @Prop account: string = '';
  @Prop computer: string = '';

  build() {
    Column({ space: 2 }) {
      Text(this.title)
        .fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).width('100%')
      if (this.account) {
        Text(this.account)
          .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
          .width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_WORD)
      }
      if (this.computer) {
        Text(this.computer)
          .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
          .width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          .wordBreak(WordBreak.BREAK_WORD)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 12, right: 12, top: 8, bottom: 6 })
    .accessibilityGroup(true)
  }
}
