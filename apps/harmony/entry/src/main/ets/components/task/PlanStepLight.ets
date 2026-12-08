import { accessibility } from '@kit.AccessibilityKit';
import { UI_APP_FOREGROUND_STORAGE_KEY } from '../UiKit';

const PLAN_STEP_RING_SIZE = 16;
const PLAN_STEP_RING_WIDTH = 1.5;
const PLAN_STEP_LIGHT_SIZE = 6;
const PLAN_STEP_HALF_BREATH_MS = 1200;
const PLAN_STEP_MIN_OPACITY = 0.25;
const PLAN_STEP_MIN_SCALE = 0.6;
const PLAN_STEP_FRAME_RATE: ExpectedFrameRateRange = { min: 30, max: 60, expected: 60 };

@Component
export struct PlanStepLight {
  @StorageProp(UI_APP_FOREGROUND_STORAGE_KEY) @Watch('syncBreath') private appForeground: boolean = true;
  @State private lightOpacity: number = 1;
  @State private lightScale: number = 1;
  private breathing: boolean = false;
  private visible: boolean = false;
  private reduceMotion: boolean = false;

  aboutToAppear(): void {
    try {
      this.reduceMotion = accessibility.isAnimationReduceEnabledSync();
    } catch (_err) {
      this.reduceMotion = false;
    }
  }

  aboutToDisappear(): void {
    this.visible = false;
  }

  private syncBreath(): void {
    const next = !this.reduceMotion && this.visible && this.appForeground;
    if (next === this.breathing) return;
    this.breathing = next;
    if (next) {
      this.getUIContext().animateTo({
        duration: PLAN_STEP_HALF_BREATH_MS,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate,
        expectedFrameRateRange: PLAN_STEP_FRAME_RATE,
      }, () => {
        this.lightOpacity = PLAN_STEP_MIN_OPACITY;
        this.lightScale = PLAN_STEP_MIN_SCALE;
      });
      return;
    }
    this.getUIContext().animateTo({ duration: 0 }, () => {
      this.lightOpacity = 1;
      this.lightScale = 1;
    });
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Circle()
        .width(PLAN_STEP_RING_SIZE)
        .height(PLAN_STEP_RING_SIZE)
        .fill(Color.Transparent)
        .stroke($r('app.color.text_primary'))
        .strokeWidth(PLAN_STEP_RING_WIDTH)
      Circle()
        .width(PLAN_STEP_LIGHT_SIZE)
        .height(PLAN_STEP_LIGHT_SIZE)
        .fill($r('app.color.text_primary'))
        .opacity(this.lightOpacity)
        .scale({ x: this.lightScale, y: this.lightScale })
    }
    .width(PLAN_STEP_RING_SIZE)
    .height(PLAN_STEP_RING_SIZE)
    .onVisibleAreaChange([0, 1], (isVisible: boolean): void => {
      this.visible = isVisible;
      this.syncBreath();
    })
  }
}
