import { ConversationNavigation } from './ConversationNavigation';
import { JumpToLatestButton } from './task/JumpToLatestButton';
import { CONVERSATION_NAVIGATION_BLUR_END, CHAT_SINGLE_PANE_MAX_WIDTH, CONVERSATION_JUMP_RIGHT_INSET } from './common/UiSurfaceTokens';
import { isWideSingleTaskPane } from '../pages/TaskSplitLayout';
import { UI_SPACE_GROUP, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from './UiKit';

@Component
export struct ConversationScaffold {
  @Prop embedded: boolean = false;
  @Prop surface: ResourceColor = $r('app.color.task_detail_surface');
  @Prop blurEnd: number = CONVERSATION_NAVIGATION_BLUR_END;
  @Prop showBottom: boolean = false;
  @Prop dockVisible: boolean = true;
  @Prop fullScreenInput: boolean = false;
  @Prop keyboardInset: number = 0;
  @Prop showJump: boolean = false;
  @Prop hasNewMessages: boolean = false;
  @Prop jumpEnabled: boolean = true;
  @Prop atLatest: boolean = false;
  @Prop split: boolean = false;
  @State private messageWidth: number = 0;
  @Prop messageFrameMaxWidth: number = CHAT_SINGLE_PANE_MAX_WIDTH;
  scroller: Scroller = new Scroller();
  questionReadingScroller?: Scroller;
  onViewportHeight: (height: number) => void = (): void => {};
  onMessageAreaChange: (oldArea: Area, area: Area) => boolean | undefined = (): undefined => undefined;
  onFollowLatest?: () => void;
  onJump: () => void = (): void => {};
  @BuilderParam header: () => void;
  @BuilderParam messages: () => void;
  @BuilderParam beforeMessages: () => void = this.empty;
  @BuilderParam afterMessages: () => void = this.empty;
  @BuilderParam composer: () => void;
  @BuilderParam backdrop: () => void = this.empty;
  @BuilderParam bottomContent: () => void = this.empty;
  @BuilderParam cover: () => void = this.empty;
  @BuilderParam accessories: () => void = this.empty;

  @Builder
  private empty() {}

  private messageAreaChanged(oldArea: Area, area: Area): void {
    this.messageWidth = Number(area.width);
    const follow = this.onMessageAreaChange(oldArea, area) ?? (this.atLatest && !this.fullScreenInput &&
      Number(oldArea.height) > 0 && Number(area.height) > 0 && (oldArea.height !== area.height || oldArea.width !== area.width));
    if (!follow) return;
    if (this.onFollowLatest) this.onFollowLatest();
    else this.scroller.scrollEdge(Edge.Bottom);
  }

  @Builder
  private messageArea() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      this.messages()
      if (this.showJump) {
        JumpToLatestButton({ hasNewMessages: this.hasNewMessages, actionEnabled: this.jumpEnabled, onAction: this.onJump })
          .width(UI_TOUCH_TARGET_MIN)
          .margin({ right: isWideSingleTaskPane(this.messageWidth, this.split) ? UI_SPACE_PAGE : CONVERSATION_JUMP_RIGHT_INSET, bottom: UI_SPACE_GROUP })
      }
    }.width('100%').constraintSize({ maxWidth: this.messageFrameMaxWidth }).alignSelf(ItemAlign.Center)
      .layoutWeight(1).onAreaChange((oldArea: Area, area: Area) => this.messageAreaChanged(oldArea, area))
  }

  @Builder
  private content() {
    Stack() {
      this.backdrop()
      Column() {
        if (this.fullScreenInput) {
          this.accessories()
          Column() { this.composer() }.layoutWeight(1).width('100%')
        } else {
          this.beforeMessages()
          this.messageArea()
          this.afterMessages()
          if (this.dockVisible) {
            Column() {
              this.accessories()
              this.composer()
            }.width('100%').clip(false).zIndex(3)
          }
          this.cover()
        }
      }.width('100%').height('100%')
        .onAreaChange((_old: Area, area: Area) => this.onViewportHeight(Number(area.height)))
    }.width('100%').height('100%').backgroundColor(this.surface)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      ConversationNavigation({
        embedded: this.embedded, surface: this.surface, blurEnd: this.blurEnd,
        scroller: this.scroller, questionReadingScroller: this.questionReadingScroller, showBottom: this.showBottom,
        bottomContent: (): void => this.bottomContent(), header: (): void => this.header(),
        content: (): void => this.content(),
      })
    }
    .width('100%').height('100%')
    .backgroundColor(this.embedded ? Color.Transparent : this.surface)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
    .padding({ bottom: this.keyboardInset })
  }
}
