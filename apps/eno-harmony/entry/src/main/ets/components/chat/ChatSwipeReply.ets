import { DrawerGesture } from '../common/TaskDrawer';
import { groupReplyDrag, groupReplyDirection } from '../../core/chat/ChatTimelinePresentation';
import { GROUP_QUOTE_TRIGGER, GROUP_SWIPE_START, GROUP_SWIPE_LIMIT, GROUP_SWIPE_BADGE, UI_RADIUS_CAPSULE } from '../common/UiSurfaceTokens';
import { UI_ICON_SIZE_STANDARD, UI_SPACE_TIGHT, uiAnimateFastState } from '../UiKit';

import { DRAWER_RIGHT_KEY } from '../../core/settings/ReadingAppearance';

@Component
export struct ChatSwipeReply {
  @Prop replyEnabled: boolean = true;
  @BuilderParam content: () => void = this.empty;
  onReply: () => void = () => {};
  @StorageProp(DRAWER_RIGHT_KEY) private drawerRight: boolean = false;
  @State private distance: number = 0;
  private rejected: boolean = false;

  @Builder
  empty() {}

  private reset(commit: boolean): void {
    const reply = commit && this.replyEnabled && this.distance >= GROUP_QUOTE_TRIGGER;
    uiAnimateFastState(this.getUIContext(), (): void => { this.distance = 0; });
    if (reply) this.onReply();
  }

  build() {
    Stack({ alignContent: this.drawerRight ? Alignment.Start : Alignment.End }) {
      if (this.distance > 0) {
        Stack() {
          SymbolGlyph($r('sys.symbol.arrowshape_turn_up_left')).fontSize(UI_ICON_SIZE_STANDARD)
            .fontColor([this.distance >= GROUP_QUOTE_TRIGGER ? $r('app.color.chat_cta_text') : $r('app.color.text_secondary')])
        }.width(GROUP_SWIPE_BADGE).height(GROUP_SWIPE_BADGE).borderRadius(UI_RADIUS_CAPSULE)
          .backgroundColor(this.distance >= GROUP_QUOTE_TRIGGER ? $r('app.color.accent') : $r('app.color.bg_chip'))
          .opacity(Math.min(1, this.distance / GROUP_QUOTE_TRIGGER)).margin({ left: this.drawerRight ? UI_SPACE_TIGHT : 0, right: this.drawerRight ? 0 : UI_SPACE_TIGHT })
          .hitTestBehavior(HitTestMode.None).accessibilityLevel('no-hide-descendants')
      }
      Column() { this.content() }.translate({ x: this.drawerRight ? this.distance : -this.distance })
    }.gesture(PanGesture({ direction: this.drawerRight ? PanDirection.Right : PanDirection.Left, distance: GROUP_SWIPE_START })
      .onActionStart((): void => { this.rejected = false; })
      .onActionUpdate((event: GestureEvent): void => {
        if (this.rejected) return;
        if (Math.abs(event.offsetY) > 14 && !groupReplyDirection(event.offsetX, event.offsetY, GROUP_SWIPE_START, this.drawerRight)) {
          this.rejected = true;
          this.distance = 0;
          return;
        }
        this.distance = groupReplyDirection(event.offsetX, event.offsetY, GROUP_SWIPE_START, this.drawerRight) ?
          groupReplyDrag(event.offsetX, GROUP_QUOTE_TRIGGER, GROUP_SWIPE_LIMIT, this.drawerRight) : 0;
      })
      .onActionEnd((): void => this.reset(true)).onActionCancel((): void => this.reset(false)))
      .onGestureJudgeBegin((gesture: GestureInfo, event: BaseGestureEvent): GestureJudgeResult => {
        if (gesture.type !== GestureControl.GestureType.PAN_GESTURE) return GestureJudgeResult.CONTINUE;
        const pan = event as PanGestureEvent;
        return this.replyEnabled && !DrawerGesture.reserved() && groupReplyDirection(pan.offsetX, pan.offsetY, GROUP_SWIPE_START, this.drawerRight) ?
          GestureJudgeResult.CONTINUE : GestureJudgeResult.REJECT;
      })
  }
}
