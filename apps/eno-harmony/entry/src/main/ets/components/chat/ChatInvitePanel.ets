import { chatErrorText } from '../../core/chat/ChatStrings';
import { ChatInvitationStore } from '../../core/chat/ChatInvitationStore';
import { UiSheetPrimaryButton } from '../common/UiActions';
import { UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
export struct ChatInvitePanel {
  @Prop locale:string='zh-CN';
  @Prop @Watch('syncInitialInput') initialInput:string='';
  private syncInitialInput():void{this.input=this.initialInput;}
  store: ChatInvitationStore | null = null;
  @Prop inputLabel: string = '';
  @Prop previewLabel: string = '';
  @Prop acceptLabel: string = '';
  @Prop openLabel: string = '';
  @Prop retryLabel: string = '';
  @Prop uncertainLabel: string = '';
  onJoined: (groupId: string) => void = (_groupId: string): void => {};
  @State private input: string = '';
  @State private version: number = 0;
  private mounted: boolean = false;
  private off: (() => void) | null = null;
  aboutToAppear(): void {
    this.mounted = true;this.syncInitialInput(); this.off = this.store?.onChanged((): void => { if (this.mounted) this.version++; }) ?? null;
  }
  aboutToDisappear(): void { this.mounted = false; this.off?.(); this.off = null; }
  private async accept(): Promise<void> {
    const store = this.store; if (!store) return;
    await store.accept();
    if (this.mounted && store === this.store && store.phase === 'joined' && store.joinedRoom) this.onJoined(store.joinedRoom);
  }
  private failureText(code: string): ResourceStr {
    if (code === 'ADDRESS_UNAVAILABLE' || code === 'ADDRESS_NOT_FOUND') return $r('app.string.chat_public_address_unavailable');
    if (code === 'PUBLIC_ADDRESS_UNSUPPORTED') return $r('app.string.chat_public_address_unsupported');
    return chatErrorText(this.locale, code);
  }
  build() {
    Column({ space: UI_SPACE_GROUP }) {
      if (!this.initialInput) {
        TextInput({ text: this.input, placeholder: this.inputLabel }).height(UI_TOUCH_TARGET_MIN).maxLength(8192)
          .fontColor($r('app.color.text_primary')).enabled(this.version >= 0 && this.store?.phase !== 'joining' && this.store?.phase !== 'reading')
          .onChange((value: string): void => {
            if (value === this.input) return;
            this.input = value;
            this.store?.resetInput();
          })
        if (this.version >= 0 && (this.store?.phase === 'input' || this.store?.phase === 'error')) {
          UiSheetPrimaryButton({ label: this.previewLabel, actionEnabled: !!this.input.trim(), onAction: (): void => { this.store?.read(this.input); } })
        }
      }
      if (this.version >= 0 && (this.store?.phase === 'reading' || this.store?.phase === 'joining')) { LoadingProgress().width(32).height(32) }
      if (this.version >= 0 && this.store?.preview && this.store.phase !== 'error') {
        Text(this.store.preview.name).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
        Text(this.store.preview.publicAddress ? $r('app.string.chat_public_group') : this.store.preview.inviterName ?? '').fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
        if (this.store.phase === 'uncertain') { Text(this.uncertainLabel).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.warn')).width('100%') }
        if (this.store.phase === 'preview' || this.store.phase === 'uncertain') {
          UiSheetPrimaryButton({ label: this.store.preview.joined ? this.openLabel : this.store.phase === 'uncertain' ? this.retryLabel : this.acceptLabel,
            onAction: (): void => { this.accept(); } })
        }
        if (this.store.phase === 'joined' && this.store.joinedRoom) {
          UiSheetPrimaryButton({ label: this.openLabel, onAction: (): void => {
            const room=this.store?.joinedRoom;if(room)this.onJoined(room);
          } })
        }
      }
      if (this.version >= 0 && this.store?.error) {
        Text(this.failureText(this.store.error)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.danger')).width('100%')
        if (this.initialInput && this.store.phase === 'error' && this.store.error !== 'INVALID_INVITATION_LINK' &&
          this.store.error !== 'ADDRESS_UNAVAILABLE' && this.store.error !== 'PUBLIC_ADDRESS_UNSUPPORTED') {
          UiSheetPrimaryButton({ label: this.retryLabel, onAction: (): void => { this.store?.read(this.initialInput); } })
        }
      }
    }.padding(UI_SPACE_PAGE).width('100%').backgroundColor($r('app.color.bg_page'))
  }
}
