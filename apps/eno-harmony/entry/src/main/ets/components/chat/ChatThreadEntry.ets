import { TeammateAvatar } from '../TeammateAvatar';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { GROUP_THREAD_AVATAR, GROUP_THREAD_AVATAR_BORDER, GROUP_THREAD_AVATAR_OVERLAP, GROUP_THREAD_ENTRY_HEIGHT,
  GROUP_HEADER_NOTIFICATION_DOT, UI_RADIUS_CAPSULE } from '../common/UiSurfaceTokens';
import { UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT, UI_LIST_CLICK_EFFECT, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
export struct ChatThreadEntry {
  @Prop avatars: TeammateRosterEntry[] = [];
  @Prop count: number = 0;
  @Prop unread: boolean = false;
  onOpen: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: UI_SPACE_TIGHT }) {
        if (this.avatars.length) {
          Row() {
            ForEach(this.avatars.slice(0, 3), (avatar: TeammateRosterEntry, index: number) => {
              Stack() { TeammateAvatar({ teammate: avatar, diameter: GROUP_THREAD_AVATAR }) }
                .padding(GROUP_THREAD_AVATAR_BORDER).borderRadius(UI_RADIUS_CAPSULE)
                .backgroundColor($r('app.color.task_detail_surface')).zIndex(3 - index)
                .margin({ left: index ? -GROUP_THREAD_AVATAR_OVERLAP : 0 })
            }, (avatar: TeammateRosterEntry): string => avatar.id)
          }.accessibilityLevel('no-hide-descendants')
        }
        Text($r('app.plural.g1_thread_replies', this.count, this.count)).fontSize(UI_FONT_SECONDARY)
          .fontWeight(FontWeight.Medium).maxLines(1).fontColor($r('app.color.text_primary'))
        if (this.unread) {
          Circle().width(GROUP_HEADER_NOTIFICATION_DOT).height(GROUP_HEADER_NOTIFICATION_DOT).fill($r('app.color.accent'))
        }
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_tertiary')])
      }.constraintSize({ minHeight: GROUP_THREAD_ENTRY_HEIGHT })
    }.buttonStyle(ButtonStyleMode.TEXTUAL).backgroundColor(Color.Transparent).padding(0)
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).clickEffect(UI_LIST_CLICK_EFFECT).onClick(this.onOpen)
  }
}
