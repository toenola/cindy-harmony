import { curves } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { UI_TOUCH_TARGET_MIN } from '../UiKit';
import { SplitHandleStep, splitHandlePreviewProgress, splitHandleStep } from './SplitHandleInteraction';

export const SPLIT_HANDLE_HIT_WIDTH = 24;
const HANDLE_HEIGHT = 32;
const STROKE_VP = 3;
const HALF_SPAN = (HANDLE_HEIGHT - STROKE_VP) / 2;
const MAX_BEND_VP = 9;
const RETURN_CURVE = curves.springMotion(0.26, 0.72);

/** Decorative only. The parent owns the fixed drag target and commits actions on release. */
@Component
export struct SplitHandle {
  @Prop overrun: number = 0;

  private progress(): number {
    return splitHandlePreviewProgress(this.overrun);
  }

  private bend(): number {
    return this.progress() === 0 ? 0 : MAX_BEND_VP * this.progress() * Math.sign(this.overrun);
  }

  private segmentHeight(): number {
    return Math.hypot(HALF_SPAN, this.bend()) + STROKE_VP;
  }

  private segmentAngle(): number {
    return Math.atan2(this.bend(), HALF_SPAN) * 180 / Math.PI;
  }

  // Two round-capped strokes meet at the moving tip. Their outer endpoints stay
  // on the divider. Numeric transforms can spring back without morphing a path string.
  @Builder
  segment(isTop: boolean) {
    Stack() {
      Row().width('100%').height('100%').borderRadius(STROKE_VP / 2)
        .backgroundColor($r('app.color.text_tertiary'))
      Row().width('100%').height('100%').borderRadius(STROKE_VP / 2)
        .backgroundColor($r('app.color.accent')).opacity(this.progress())
    }
    .width(STROKE_VP)
    .height(this.segmentHeight())
    .position({ x: (SPLIT_HANDLE_HIT_WIDTH - STROKE_VP) / 2,
      y: isTop ? 0 : 2 * HALF_SPAN + STROKE_VP - this.segmentHeight() })
    .rotate({ angle: isTop ? -this.segmentAngle() : this.segmentAngle(),
      centerX: STROKE_VP / 2, centerY: isTop ? STROKE_VP / 2 : this.segmentHeight() - STROKE_VP / 2 })
    .animation(this.overrun === 0 ? { duration: 240, curve: RETURN_CURVE } : { duration: 0 })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.progress() > 0) {
        this.segment(true)
        this.segment(false)
      } else {
        Row().width(STROKE_VP).height(HANDLE_HEIGHT).borderRadius(STROKE_VP / 2)
          .backgroundColor($r('app.color.text_tertiary'))
          .position({ x: (SPLIT_HANDLE_HIT_WIDTH - STROKE_VP) / 2, y: 0 })
      }
    }
    .width(SPLIT_HANDLE_HIT_WIDTH).height(2 * HALF_SPAN + STROKE_VP)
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
    Button() {
      if (this.slimIndicator) {
        Row().width(3).height(32).borderRadius(2)
          .backgroundColor(this.overrun === 0 ? $r('sys.color.icon_tertiary') : $r('app.color.accent'))
          .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      } else {
        SplitHandle({ overrun: this.overrun })
      }
    }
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
}
