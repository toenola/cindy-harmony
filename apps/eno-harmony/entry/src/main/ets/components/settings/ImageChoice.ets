import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_SECONDARY, UI_ICON_SIZE_STANDARD, UI_RADIUS_CONTENT, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../UiKit';
import { uiAccessibleString } from '../common/UiAccessibility';
import { GLASS_RIM_WIDTH, IMAGE_CHOICE_GRID_BREAKPOINT, IMAGE_CHOICE_MARK_GLYPH, IMAGE_CHOICE_MARK_SIZE,
  IMAGE_CHOICE_PICTURE_MAX_WIDTH } from '../common/UiSurfaceTokens';

export interface ImageChoiceItem {
  id: string;
  label: ResourceStr;
  picture?: ResourceStr;
}

@Component
export struct SelectionMark {
  @Require @Prop chosen: boolean = false;

  build() {
    Stack() {
      if (this.chosen) {
        Circle().width('100%').height('100%').fill($r('app.color.accent'))
        SymbolGlyph($r('sys.symbol.checkmark')).fontSize(IMAGE_CHOICE_MARK_GLYPH).fontColor([$r('app.color.chat_cta_text')])
      } else {
        Circle().width('100%').height('100%').fill(Color.Transparent).stroke($r('app.color.text_tertiary')).strokeWidth(1)
      }
    }
    .width(IMAGE_CHOICE_MARK_SIZE)
    .height(IMAGE_CHOICE_MARK_SIZE)
    .accessibilityLevel('no-hide-descendants')
  }
}

@Component
export struct ImageChoice {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop items: ImageChoiceItem[] = [];
  @Require @Prop selectedId: string = '';
  @Prop narrowColumns: number = 3;
  @Prop wideColumns: number = 3;
  @Prop pictureRatio: number = 1;
  @Prop pictureMaxWidth: number = IMAGE_CHOICE_PICTURE_MAX_WIDTH;
  onPick: (id: string) => void = (_id: string): void => {};

  @Builder
  private picture(item: ImageChoiceItem) {
    Stack() {
      if (item.picture !== undefined) {
        Image(item.picture).objectFit(ImageFit.Cover).width('100%').height('100%').draggable(false)
      } else {
        SymbolGlyph($r('sys.symbol.nosign')).fontSize(UI_ICON_SIZE_STANDARD).fontColor([$r('app.color.text_tertiary')])
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: this.pictureMaxWidth })
    .aspectRatio(this.pictureRatio)
    .backgroundColor($r('app.color.bg_chip'))
    .border({ width: GLASS_RIM_WIDTH, color: $r('app.color.border'), radius: UI_RADIUS_CONTENT })
    .clip(true)
  }

  build() {
    GridRow({ columns: { xs: this.narrowColumns, sm: this.wideColumns, md: this.wideColumns, lg: this.wideColumns },
      gutter: UI_SPACE_PAGE,
      breakpoints: { value: [IMAGE_CHOICE_GRID_BREAKPOINT], reference: BreakpointsReference.ComponentSize } }) {
      ForEach(this.items, (item: ImageChoiceItem) => {
        GridCol() {
          Button({ type: ButtonType.Normal }) {
            Column({ space: UI_SPACE_INLINE }) {
              this.picture(item)
              Text(item.label)
                .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .textAlign(TextAlign.Center)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              SelectionMark({ chosen: this.selectedId === item.id })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center)
            .accessibilityLevel('no-hide-descendants')
          }
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .backgroundColor(Color.Transparent)
          .borderRadius(UI_RADIUS_CONTENT)
          .width('100%')
          .padding(0)
          .accessibilityLevel('yes')
          .accessibilityText(uiAccessibleString(this.getUIContext(), item.label))
          .accessibilitySelected(this.selectedId === item.id)
          .onClick((): void => this.onPick(item.id))
        }
      }, (item: ImageChoiceItem): string => JSON.stringify([item.id, typeof item.picture === 'string' ? item.picture : '']))
    }
    .width('100%')
  }
}
