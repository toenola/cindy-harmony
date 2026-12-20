import { UiPaneSheet, UiPaneSheetDetent } from '../common/UiPaneSheet';
import { UI_FONT_BODY, UI_SPACE_PAGE } from '../UiKit';

@Component
export struct ChatSelectText {
  @Prop text: string = '';
  onClose: () => void = () => {};

  @Builder
  selectionContent() {
    Text(this.text).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
      .copyOption(CopyOptions.LocalDevice).textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE)
      .width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
  }

  build() {
    UiPaneSheet({ heading: $r('app.string.g1_select_text'), detent: UiPaneSheetDetent.Medium, canExpand: true,
      content: (): void => this.selectionContent(), onRequestClose: this.onClose })
  }
}
