import { uiFontSize, uiLineHeight } from './UiKit';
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
  @Prop title: ResourceStr = $r('app.string.v165_group_untitled_attachment');
  @Prop nested: boolean = false;
  onBack: () => void = (): void => {};
  onClose: () => void = (): void => {};
  @BuilderParam content: () => void;

  build() {
    Column() {
      Row() {
        if (this.nested) {
          UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: '返回', onAction: this.onBack })
        } else {
          Row().width(36).height(36)
        }
        Text(this.title).fontSize(uiFontSize(17)).lineHeight(uiLineHeight(24))
          .fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).textAlign(TextAlign.Center).layoutWeight(1)
        UiIconButton({ glyph: $r('sys.symbol.xmark'), label: getContext(this).resourceManager.getStringByNameSync('v131_close'), onAction: this.onClose })
      }.width('100%').height(44).padding({ left: 12, right: 12 })
      Divider().strokeWidth(0.5).color($r('app.color.border'))
      this.content()
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_card')).customProperty(UI_GLASS_SCOPE, true)
  }
}
