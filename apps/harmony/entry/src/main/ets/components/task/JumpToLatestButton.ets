import { accessibility } from '@kit.AccessibilityKit';
import { UI_ICON_SIZE_COMPACT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { FloatingGlass, surfaceStateLayerOpacity, surfaceContentOpacity } from '../common/UiSurfaceModifiers';
import { SURFACE_REDUCED_MOTION_MS, UI_CURVE_ENTER, UI_CURVE_EXIT, UI_MOTION_REVEAL_MS,
  UI_RADIUS_PILL } from '../common/UiSurfaceTokens';

@Component
export struct JumpToLatestButton {
  @Prop hasNewMessages: boolean = false;
  @Prop @Watch('resetInteraction') actionEnabled: boolean = true;
  @State private hovered: boolean = false;
  @State private pressed: boolean = false;
  @State private reducedMotion: boolean = false;
  onAction: () => void = () => {};

  aboutToAppear(): void {
    this.reducedMotion = accessibility.isAnimationReduceEnabledSync();
  }

  private resetInteraction(): void {
    this.hovered = false;
    this.pressed = false;
  }

  private label(): string {
    return this.hasNewMessages ? '有新消息，跳到最新' : '跳到最新';
  }

  build() {
    Button() {
      Stack({ alignContent: Alignment.Center }) {
        Row()
          .width('100%').height('100%')
          .borderRadius(UI_RADIUS_PILL)
          .backgroundColor($r('app.color.glass_state_layer'))
          .opacity(surfaceStateLayerOpacity(this.actionEnabled, this.pressed, this.hovered))
          .animation({ duration: SURFACE_REDUCED_MOTION_MS, curve: UI_CURVE_ENTER })
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(UI_ICON_SIZE_COMPACT)
          .fontColor([$r('app.color.text_primary')])
          .opacity(surfaceContentOpacity(this.actionEnabled))
          .accessibilityLevel('no')
        if (this.hasNewMessages) {
          Circle().width(8).height(8).fill($r('app.color.accent'))
            .position({ x: 31, y: 4 })
            .opacity(surfaceContentOpacity(this.actionEnabled))
            .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
        }
      }
      .width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN)
      .hitTestBehavior(HitTestMode.None)
    }
    .type(ButtonType.Circle)
    .buttonStyle(ButtonStyleMode.TEXTUAL)
    .backgroundColor(Color.Transparent)
    .width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN)
    .padding(0)
    .attributeModifier(new FloatingGlass())
    .stateEffect(false)
    .hoverEffect(HoverEffect.None)
    .enabled(this.actionEnabled)
    .accessibilityLevel('yes')
    .accessibilityText(this.label())
    .bindTips(this.label())
    .onHover((hovered: boolean): void => {
      this.hovered = hovered;
      if (!hovered) this.pressed = false;
    })
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down) this.pressed = true;
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.pressed = false;
    })
    .onMouse((event: MouseEvent): void => {
      if (event.button !== MouseButton.Left) return;
      if (event.action === MouseAction.Press) this.pressed = true;
      if (event.action === MouseAction.Release) this.pressed = false;
    })
    .onClick((): void => this.onAction())
    .transition(TransitionEffect.asymmetric(
      TransitionEffect.OPACITY.animation({ duration: this.reducedMotion
        ? SURFACE_REDUCED_MOTION_MS : UI_MOTION_REVEAL_MS, curve: UI_CURVE_ENTER }),
      TransitionEffect.OPACITY.animation({ duration: SURFACE_REDUCED_MOTION_MS, curve: UI_CURVE_EXIT })))
  }
}
