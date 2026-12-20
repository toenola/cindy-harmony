import { CONVERSATION_CONTEXT_HEADER_DIVIDER, CONVERSATION_CONTEXT_HEADER_FONT,
  CONVERSATION_CONTEXT_HEADER_LINE_HEIGHT, CONVERSATION_CONTEXT_HEADER_SPACER } from './common/UiSurfaceTokens';
import { UI_SPACE_GROUP, UI_TOUCH_TARGET_MIN, uiFontSize, uiLineHeight } from './UiKit';
import { UiIconButton } from './common/UiActions';
import { UI_GLASS_SCOPE } from './common/UiGlassScope';

export function conversationContextSheetOptions(onDisappear: () => void): SheetOptions {
  return {
    detents: [SheetSize.MEDIUM, SheetSize.LARGE],
    dragBar: true,
    showClose: false,
    preferType: SheetType.BOTTOM,
    backgroundColor: $r('app.color.bg_card'),
    maskColor: $r('app.color.overlay'),
    onDisappear,
  };
}

@Component
export struct ConversationContextSheet {
  @Require @Prop title: ResourceStr = '';
  @Prop nested: boolean = false;
  onBack: () => void = (): void => {};
  onClose: () => void = (): void => {};
  @BuilderParam content: () => void;

  build() {
    Column() {
      Row() {
        if (this.nested) {
          UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: getContext(this).resourceManager.getStringByNameSync('vh_back'), onAction: this.onBack })
        } else {
          Row().width(CONVERSATION_CONTEXT_HEADER_SPACER).height(CONVERSATION_CONTEXT_HEADER_SPACER)
        }
        Text(this.title).fontSize(uiFontSize(CONVERSATION_CONTEXT_HEADER_FONT)).lineHeight(uiLineHeight(CONVERSATION_CONTEXT_HEADER_LINE_HEIGHT))
          .fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).textAlign(TextAlign.Center).layoutWeight(1)
        UiIconButton({ glyph: $r('sys.symbol.xmark'), label: getContext(this).resourceManager.getStringByNameSync('v131_close'), onAction: this.onClose })
      }.width('100%').height(UI_TOUCH_TARGET_MIN).padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP })
      Divider().strokeWidth(CONVERSATION_CONTEXT_HEADER_DIVIDER).color($r('app.color.border'))
      this.content()
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_card')).customProperty(UI_GLASS_SCOPE, true)
  }
}
