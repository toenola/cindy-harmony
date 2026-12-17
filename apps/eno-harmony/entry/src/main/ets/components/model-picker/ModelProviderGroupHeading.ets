import { UI_FONT_CAPTION } from '../UiKit';

@Component
export struct ModelProviderGroupHeading {
  @Prop title: string = '';
  @Prop account: string = '';
  @Prop computer: string = '';

  private detail(): string {
    return [this.account, this.computer].filter((part: string): boolean => part.length > 0).join(' · ');
  }

  build() {
    Text() {
      Span(this.title).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
      Span(this.detail() ? ' · ' + this.detail() : '').fontColor($r('app.color.text_tertiary'))
    }
    .fontSize(UI_FONT_CAPTION)
    .width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
    .wordBreak(WordBreak.BREAK_WORD)
    .padding({ left: 12, right: 12, top: 10, bottom: 6 })
    .accessibilityText([this.title, this.account, this.computer].filter((part: string): boolean => part.length > 0).join(' · '))
  }
}
