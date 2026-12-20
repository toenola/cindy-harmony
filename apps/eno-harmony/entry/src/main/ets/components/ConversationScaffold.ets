import { ConversationNavigation } from './ConversationNavigation';
import { JumpToLatestButton } from './task/JumpToLatestButton';
import { CONVERSATION_NAVIGATION_BLUR_END, CHAT_SINGLE_PANE_MAX_WIDTH } from './common/UiSurfaceTokens';
import { UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE } from './UiKit';

@Component
export struct ConversationScaffold {
  @Prop embedded: boolean = false;
  @Prop surface: ResourceColor = $r('app.color.task_detail_surface');
  @Prop blurEnd: number = CONVERSATION_NAVIGATION_BLUR_END;
  @Prop showBottom: boolean = false;
  @Prop dockInFlow: boolean = false;
  @Prop dockVisible: boolean = true;
  @Prop fullScreenInput: boolean = false;
  @Prop keyboardInset: number = 0;
  @Prop showJump: boolean = false;
  scroller: Scroller = new Scroller();
  onViewportHeight: (height: number) => void = (): void => {};
  onDockHeight: (height: number) => void = (): void => {};
  onJump: () => void = (): void => {};
  @BuilderParam header: () => void;
  @BuilderParam messages: () => void;
  @BuilderParam composer: () => void;
  @BuilderParam backdrop: () => void = this.empty;
  @BuilderParam bottomContent: () => void = this.empty;
  @BuilderParam cover: () => void = this.empty;
  @BuilderParam accessories: () => void = this.empty;

  @Builder
  private empty() {}

  @Builder
  private floatingDock() {
    Column({ space: UI_SPACE_INLINE }) {
      this.accessories()
      this.composer()
    }
    .width('100%')
    .constraintSize({ maxWidth: CHAT_SINGLE_PANE_MAX_WIDTH })
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
    .onSizeChange((_old: SizeOptions, size: SizeOptions) => this.onDockHeight(Number(size.height)))
  }

  @Builder
  private content() {
    Stack({ alignContent: this.dockInFlow ? Alignment.Center : Alignment.Bottom }) {
      this.backdrop()
      if (this.fullScreenInput) {
        Column() {
          this.accessories()
          Column() { this.composer() }.layoutWeight(1).width('100%')
        }.width('100%').height('100%')
      } else if (this.dockInFlow) {
        Column() {
          this.messages()
          if (this.dockVisible) {
            Column() { this.accessories(); this.composer() }.width('100%').clip(false).zIndex(3)
          }
          this.cover()
        }.width('100%').height('100%')
          .onAreaChange((_old: Area, area: Area) => this.onViewportHeight(Number(area.height)))
      } else {
        Column() { this.messages() }
          .width('100%').height('100%').constraintSize({ maxWidth: CHAT_SINGLE_PANE_MAX_WIDTH })
          .clip(false)
        Column() {
          if (this.showJump) {
            JumpToLatestButton({ onAction: this.onJump }).alignSelf(ItemAlign.End)
              .margin({ right: UI_SPACE_PAGE, bottom: UI_SPACE_GROUP })
          }
          this.floatingDock()
        }
        .width('100%').constraintSize({ maxWidth: CHAT_SINGLE_PANE_MAX_WIDTH })
        .hitTestBehavior(HitTestMode.Transparent).zIndex(3)
        this.cover()
      }
    }.width('100%').height('100%').backgroundColor(this.surface)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      ConversationNavigation({
        embedded: this.embedded, surface: this.surface, blurEnd: this.blurEnd,
        scroller: this.scroller, showBottom: this.showBottom,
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
