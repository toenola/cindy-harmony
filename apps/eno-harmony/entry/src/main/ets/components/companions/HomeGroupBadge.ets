import { HomeGroupRow } from '../../core/chat/HomeGroupRows';
import { UI_FONT_CAPTION, UI_SPACE_INLINE, UI_SPACE_TIGHT, UI_RADIUS_PILL } from '../UiKit';

@Component
export struct HomeGroupBadge {
  @Prop group: HomeGroupRow = new HomeGroupRow();

  build() {
    if (this.group.deviceId && this.group.unread > 0) {
      Circle().width(UI_SPACE_INLINE).height(UI_SPACE_INLINE).fill($r('app.color.accent'))
        .accessibilityText($r('app.string.v138_unread'))
    } else if (this.group.unread > 0) {
      Text((this.group.mentioned ? '@ ' : '') + this.group.unread)
        .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.chat_cta_text')).backgroundColor($r('app.color.chat_cta'))
        .borderRadius(UI_RADIUS_PILL).padding({ left: UI_SPACE_TIGHT, right: UI_SPACE_TIGHT })
    }
  }
}
