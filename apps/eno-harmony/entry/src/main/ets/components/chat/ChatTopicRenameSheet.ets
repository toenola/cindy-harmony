import { UI_FONT_SECONDARY, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../UiKit';
import { UiPaneSheet } from '../common/UiPaneSheet';
import { UiSingleLineInput } from '../common/UiSingleLineInput';
import { uiToast } from '../common/UiOverlay';
import { BOT_GROUP_TOPIC_TITLE_MAX_CHARS, limitBotGroupTopicTitleEdit, normalizeBotGroupTopicTitle } from '../../core/chat/groupCards';

@Component
export struct ChatTopicRenameSheet {
  @Prop initialTitle: string = '';
  @Prop keyboardInset: number = 0;
  save: (title: string) => Promise<void> = async (): Promise<void> => {};
  onClose: () => void = (): void => {};
  @State private draft: string = '';
  @State private touched: boolean = false;
  @State private saving: boolean = false;

  aboutToAppear(): void { this.draft = this.initialTitle; }

  private edit(value: string): void {
    if (value === this.draft) return;
    const limited = limitBotGroupTopicTitleEdit(value, this.draft);
    this.touched = true;
    this.draft = value;
    if (limited !== value) setTimeout((): void => { if (this.draft === value) this.draft = limited; });
  }

  private emptyTitle(): boolean { return this.touched && !normalizeBotGroupTopicTitle(this.draft); }

  private canSave(): boolean {
    const title = normalizeBotGroupTopicTitle(this.draft);
    return !this.saving && !!title && title !== normalizeBotGroupTopicTitle(this.initialTitle);
  }

  private async submit(): Promise<void> {
    const title = normalizeBotGroupTopicTitle(this.draft);
    if (!title || this.saving) return;
    this.saving = true;
    try {
      await this.save(title);
      this.onClose();
    } catch (error) {
      uiToast(this.getUIContext(), (error as Error).message === 'TOPIC_RENAME_FORBIDDEN'
        ? $r('app.string.g2_rename_topic_forbidden') : $r('app.string.g2_rename_topic_failed'));
    } finally {
      this.saving = false;
    }
  }

  private close(): void { if (!this.saving) this.onClose(); }

  @Builder
  private editor() {
    Column() {
      Row({ space: UI_SPACE_INLINE }) {
        Text(this.emptyTitle() ? $r('app.string.g2_rename_topic_empty') : $r('app.string.g2_rename_topic_hint'))
          .fontSize(UI_FONT_SECONDARY).layoutWeight(1)
          .fontColor(this.emptyTitle() ? $r('app.color.danger') : $r('app.color.text_secondary'))
        Text(Array.from(this.draft).length + '/' + BOT_GROUP_TOPIC_TITLE_MAX_CHARS)
          .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_tertiary'))
      }.width('100%').alignItems(VerticalAlign.Top).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
      UiSingleLineInput({ label: $r('app.string.g2_rename_topic_placeholder'), value: this.draft,
        fieldEnabled: !this.saving, canSave: this.canSave(),
        onChange: (value: string): void => this.edit(value),
        onCancel: (): void => this.close(), onSave: (): void => { void this.submit(); } })
    }.width('100%')
  }

  build() {
    Column() {
      UiPaneSheet({ heading: $r('app.string.g2_rename_topic'), showHeaderClose: false, keyboardInset: this.keyboardInset,
        content: (): void => this.editor(), onRequestClose: (): void => this.close() })
    }.width('100%').height('100%').padding({ bottom: this.keyboardInset })
  }
}
