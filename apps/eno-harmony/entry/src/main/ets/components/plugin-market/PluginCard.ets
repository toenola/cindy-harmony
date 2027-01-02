import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_ACTION, UI_FONT_ACTION_SMALL, UI_FONT_HINT, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT,
  UI_RADIUS_PILL, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_TIGHT } from '../UiKit';
import { UI_RADIUS_CARD } from '../common/UiSurfaceTokens';
import { PluginIcon } from './PluginIcon';

export class PluginCardFace {
  key: string = '';
  name: string = '';
  official: string = '';
  time: string = '';
  computer: string = '';
  intro: string = '';
  action: string = '';
  status: string = '';
  attention: boolean = false;
  icons: string[] = [];
}

@Component
export struct PluginCard {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Prop face: PluginCardFace = new PluginCardFace();
  @Prop roomy: boolean = true;
  @Prop menuShown: boolean = false;
  onOpen: () => void = () => {};

  @Builder
  private title() {
    Text(this.face.name).fontSize(readingFont(UI_FONT_ACTION, this.readingSize)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).wordBreak(WordBreak.BREAK_ALL).flexShrink(1)
  }

  @Builder
  private marks() {
    if (this.face.official) {
      Text(this.face.official).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor($r('app.color.accent')).maxLines(1).flexShrink(0)
    }
    if (this.face.time) {
      Text(this.face.time).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor($r('app.color.text_tertiary')).maxLines(1).flexShrink(0)
    }
  }

  @Builder
  private intro() {
    Text(this.face.intro).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).wordBreak(WordBreak.BREAK_ALL).width('100%')
  }

  @Builder
  private computer() {
    Text(this.face.computer).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).fontColor($r('app.color.text_secondary'))
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
  }

  @Builder
  private trailing() {
    if (this.face.action) {
      Text(this.face.action).fontSize(readingFont(UI_FONT_ACTION_SMALL, this.readingSize)).fontWeight(FontWeight.Medium).fontColor($r('app.color.accent'))
        .maxLines(1).backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_PILL).flexShrink(0)
        .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
    } else if (this.face.status) {
      Text(this.face.status).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).textAlign(TextAlign.End)
        .fontColor(this.face.attention ? $r('app.color.warn') : $r('app.color.text_tertiary'))
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '40%' }).flexShrink(0)
    }
    if (this.menuShown) {
      SymbolGlyph($r('sys.symbol.ellipsis_circle')).fontSize(UI_ICON_SIZE_COMPACT)
        .fontColor([$r('app.color.text_secondary')]).flexShrink(0)
    }
  }

  @Builder
  private content() {
    if (this.roomy) {
      Row({ space: UI_SPACE_GROUP }) {
        PluginIcon({ sources: this.face.icons })
        Column({ space: UI_SPACE_TIGHT }) {
          Row({ space: UI_SPACE_INLINE }) {
            this.title()
            this.marks()
          }.width('100%')
          if (this.face.intro) { this.intro() }
          if (this.face.computer) { this.computer() }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        this.trailing()
      }.width('100%').padding(UI_SPACE_GROUP).focusable(false).accessibilityLevel('no-hide-descendants')
    } else {
      Column({ space: UI_SPACE_INLINE }) {
        Row({ space: UI_SPACE_INLINE }) {
          PluginIcon({ sources: this.face.icons })
          Column({ space: UI_SPACE_TIGHT }) {
            this.title()
            Row({ space: UI_SPACE_INLINE }) { this.marks() }
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%')
        Row({ space: UI_SPACE_INLINE }) {
          Column({ space: UI_SPACE_TIGHT }) {
            if (this.face.intro) { this.intro() }
            if (this.face.computer) { this.computer() }
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          this.trailing()
        }.width('100%')
      }.width('100%').padding(UI_SPACE_GROUP).focusable(false).accessibilityLevel('no-hide-descendants')
    }
  }

  build() {
    Button() { this.content() }
      .type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL).width('100%').padding(0)
      .backgroundColor($r('app.color.bg_card')).borderRadius(UI_RADIUS_CARD)
      .accessibilityLevel('yes')
      .accessibilityText([this.face.name, this.face.official, this.face.time, this.face.intro, this.face.computer, this.face.action, this.face.status]
        .filter((part: string): boolean => !!part).join(' · '))
      .onClick(() => this.onOpen())
  }
}
