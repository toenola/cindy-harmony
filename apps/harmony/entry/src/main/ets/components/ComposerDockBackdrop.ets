import { window } from '@kit.ArkUI';

const DOCK_FADE_HEIGHT = 48;

/** One pane-wide masked backdrop beneath the editor and status line. */
@Component
export struct ComposerDockBackdrop {
  @Prop dockHeight: number = 0;
  @Prop keyboardInset: number = 0;
  @State private systemBottomInset: number = 0;

  aboutToAppear(): void {
    window.getLastWindow(this.getUIContext().getHostContext()).then((win: window.Window): void => {
      const area = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.systemBottomInset = this.getUIContext().px2vp(area.bottomRect.height);
    }).catch((): void => {});
  }

  private bottomExtension(): number {
    return this.keyboardInset > 0 ? 0 : this.systemBottomInset;
  }

  build() {
    Stack() {
      Row()
        .width('100%').height('100%')
        .backdropBlur(16)
      Row()
        .width('100%').height('100%')
        .backgroundColor($r('app.color.bg_page'))
        .opacity(0.48)
      // Fade both the blurred image and the tint, not a tint above a hard blur edge.
      Row()
        .width('100%').height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [[Color.Transparent, 0], [Color.White,
            DOCK_FADE_HEIGHT / (this.dockHeight + this.bottomExtension() + DOCK_FADE_HEIGHT)], [Color.White, 1]],
        })
        .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
    }
    .width('100%')
    .height(this.dockHeight + this.bottomExtension() + DOCK_FADE_HEIGHT)
    // A fixed-height child cannot grow into the navigation area via expandSafeArea alone.
    .position({ left: 0, bottom: -this.bottomExtension() })
    .expandSafeArea([SafeAreaType.SYSTEM], this.keyboardInset <= 0 ? [SafeAreaEdge.BOTTOM] : [])
    .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no-hide-descendants')
  }
}
