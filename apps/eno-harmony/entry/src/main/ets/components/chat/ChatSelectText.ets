import { pasteboard } from '@kit.BasicServicesKit';
import { UiActionButton } from '../common/UiActions';
import { uiToast } from '../common/UiOverlay';
import { UiPaneSheet } from '../common/UiPaneSheet';
import { UI_FONT_BODY, UI_SPACE_PAGE } from '../UiKit';

@Component
export struct ChatSelectText {
  @Prop text: string = '';
  onClose: () => void = () => {};

  private async copyAll(): Promise<void> {
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.text));
    } catch (_error) {
      uiToast(this.getUIContext(), $r('app.string.group169_copy_failed'));
      return;
    }
    uiToast(this.getUIContext(), $r('app.string.v152_svg_copied'));
    this.onClose();
  }

  @Builder
  copyAction() {
    UiActionButton({ label: $r('app.string.group169_select_copy'), compact: true, onAction: (): void => { void this.copyAll(); } })
  }

  @Builder
  selectionContent() {
    Text(this.text).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
      .copyOption(CopyOptions.LocalDevice).textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE)
      .width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
  }

  build() {
    UiPaneSheet({ heading: $r('app.string.g1_select_text'), headerAction: (): void => this.copyAction(),
      content: (): void => this.selectionContent(), onRequestClose: this.onClose })
  }
}
