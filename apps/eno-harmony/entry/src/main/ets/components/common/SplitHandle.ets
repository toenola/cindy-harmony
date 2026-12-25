import { curves } from '@kit.ArkUI';
import { accessibility } from '@kit.AccessibilityKit';
import { vibrator } from '@kit.SensorServiceKit';
import { KeyCode } from '@kit.InputKit';
import { UI_CURVE_ENTER, UI_MOTION_FAST, UI_TOUCH_TARGET_MIN } from '../UiKit';
import {
  SplitHandleHapticGate, SplitHandleStep, SPLIT_HANDLE_CANVAS_HEIGHT, splitHandleAtThreshold,
  splitHandlePath, splitHandlePreviewProgress, splitHandleStep,
} from './SplitHandleInteraction';

export const SPLIT_HANDLE_HIT_WIDTH = 24;
// Critical damping keeps the returning arc on the same side of the divider.
const RETURN_CURVE = curves.springMotion(0.26, 1);

@AnimatableExtend(Path) function splitMorph(progress: number) {
  .commands(splitHandlePath(progress, UI_TOUCH_TARGET_MIN / 2, vp2px(1)))
}

/** Decorative only. The parent owns the fixed drag target and commits actions on release. */
@Component
export struct SplitHandle {
  @Prop @Watch('onOverrunChanged') overrun: number = 0;
  @Prop slimIndicator: boolean = false;
  @State private visualProgress: number = 0;
  private gate: SplitHandleHapticGate = new SplitHandleHapticGate();

  private onOverrunChanged(): void {
    let reduced = false;
    try { reduced = accessibility.isAnimationReduceEnabledSync(); } catch (_) {}
    const next = splitHandlePreviewProgress(this.overrun, reduced);
    if (this.gate.update(this.overrun)) {
      const effect = vibrator.HapticFeedback.EFFECT_SOFT;
      try {
        if (vibrator.isSupportEffectSync(effect)) {
          const preset: vibrator.VibratePreset = { type: 'preset', effectId: effect, count: 1 };
          const attributes: vibrator.VibrateAttribute = { usage: 'touch' };
          void vibrator.startVibration(preset, attributes).catch((): void => {});
        }
      } catch (_) {}
    }
    if (this.overrun === 0) {
      this.getUIContext().animateTo({ curve: RETURN_CURVE }, (): void => { this.visualProgress = 0; });
    } else {
      this.visualProgress = next;
    }
  }

  build() {
    Path()
      .width(UI_TOUCH_TARGET_MIN).height(SPLIT_HANDLE_CANVAS_HEIGHT)
      .fill(Color.Transparent)
      .stroke(splitHandleAtThreshold(this.overrun) ? $r('app.color.accent')
        : this.slimIndicator ? $r('sys.color.icon_tertiary') : $r('app.color.text_tertiary'))
      .strokeWidth(3)
      .strokeLineCap(LineCapStyle.Round)
      .splitMorph(this.visualProgress)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }
}

/**
 * Focusable centre control on the parent-owned drag rail. Pointer clicks do not resize or open
 * a menu. Keyboard and screen-reader actions do not take over drag or pane state.
 */
@Component
export struct UiSplitHandle {
  @Require @Prop label: string = '';
  @Require @Prop narrowLabel: ResourceStr = '';
  @Require @Prop widenLabel: ResourceStr = '';
  @Prop paneStartActionLabel?: ResourceStr;
  @Prop paneEndActionLabel?: ResourceStr;
  @Prop leadingWidthVp: number = 0;
  @Prop minWidthVp: number = 0;
  @Prop maxWidthVp: number = 0;
  @Prop slimIndicator: boolean = false;
  @Prop overrun: number = 0;
  @Prop indicatorShown: boolean = true;
  /** When true the leading pane grows toward the physical left, as in mirrored layouts. */
  @Prop leadingOnRight: boolean = false;
  onWidthChange: (widthVp: number) => void = () => {};
  onPaneStartAction?: () => void;
  onPaneEndAction?: () => void;

  private step(action: SplitHandleStep): void {
    const next = splitHandleStep(this.leadingWidthVp, this.minWidthVp, this.maxWidthVp, action);
    if (Number.isFinite(next) && next !== this.leadingWidthVp) this.onWidthChange(next);
  }

  private handleKey(event: KeyEvent): void {
    if (event.type !== KeyType.Down) return;
    if (event.keyCode === KeyCode.KEYCODE_DPAD_LEFT) this.step(this.leadingOnRight ? 'widen' : 'narrow');
    else if (event.keyCode === KeyCode.KEYCODE_DPAD_RIGHT) this.step(this.leadingOnRight ? 'narrow' : 'widen');
    else if (event.keyCode === KeyCode.KEYCODE_MOVE_HOME) this.step('minimum');
    else if (event.keyCode === KeyCode.KEYCODE_MOVE_END) this.step('maximum');
    else return;
    event.stopPropagation();
  }

  private splitAccessibilityActions(): AccessibilityCustomAction[] {
    const actions: AccessibilityCustomAction[] = [];
    if (this.leadingWidthVp > this.minWidthVp) {
      actions.push({ name: this.narrowLabel, onAction: (): void => this.step('narrow') });
    }
    if (this.leadingWidthVp < this.maxWidthVp) {
      actions.push({ name: this.widenLabel, onAction: (): void => this.step('widen') });
    }
    const startLabel = this.paneStartActionLabel;
    const endLabel = this.paneEndActionLabel;
    if (startLabel !== undefined && this.onPaneStartAction !== undefined) {
      actions.push({ name: startLabel, onAction: (): void => this.onPaneStartAction?.() });
    }
    if (endLabel !== undefined && this.onPaneEndAction !== undefined) {
      actions.push({ name: endLabel, onAction: (): void => this.onPaneEndAction?.() });
    }
    return actions;
  }

  build() {
    Stack() {
      SplitHandle({ overrun: this.overrun, slimIndicator: this.slimIndicator })
        .position({ x: 0, y: (UI_TOUCH_TARGET_MIN - SPLIT_HANDLE_CANVAS_HEIGHT) / 2 })
        .opacity(this.indicatorShown ? 1 : 0)
        .animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_ENTER })
      Button()
        .type(ButtonType.Circle)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .width(UI_TOUCH_TARGET_MIN)
        .height(UI_TOUCH_TARGET_MIN)
        .padding(0)
        .focusable(true)
        .accessibilityLevel('yes')
        .accessibilityText(this.label)
        .accessibilityCustomActions(this.splitAccessibilityActions())
        .bindTips(this.label)
        .onKeyEvent((event: KeyEvent): void => this.handleKey(event))
    }
    .width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN)
    .clip(false)
  }
}
