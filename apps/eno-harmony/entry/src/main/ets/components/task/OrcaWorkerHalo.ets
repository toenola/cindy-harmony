import { accessibility } from '@kit.AccessibilityKit';
import { UI_APP_FOREGROUND_STORAGE_KEY } from '../UiKit';

import { ACTIVITY_HALO_HALF_PERIOD_MS, ACTIVITY_HALO_INNER_STOP, ACTIVITY_HALO_LOW_OPACITY, ACTIVITY_HALO_LOW_SCALE,
  ACTIVITY_HALO_PEAK_OPACITY, ACTIVITY_HALO_PEAK_STOP, ACTIVITY_HALO_RADIUS, UI_CURVE_MOVE } from '../common/UiSurfaceTokens';

@Component
export struct OrcaWorkerHalo {
  @StorageProp(UI_APP_FOREGROUND_STORAGE_KEY) @Watch('syncBreath') private appForeground: boolean = true;
  @State private haloOpacity: number = ACTIVITY_HALO_PEAK_OPACITY;
  @State private haloScale: number = 1;
  private breathing: boolean = false;
  private visible: boolean = false;
  private reducedMotion: boolean = false;

  aboutToAppear(): void {
    try { this.reducedMotion = accessibility.isAnimationReduceEnabledSync(); }
    catch (_error) { this.reducedMotion = false; }
  }

  aboutToDisappear(): void {
    this.visible = false;
    this.syncBreath();
  }

  private syncBreath(): void {
    const active = this.visible && this.appForeground && !this.reducedMotion;
    if (this.breathing === active) return;
    this.breathing = active;
    if (active) {
      this.getUIContext().animateTo({ duration: ACTIVITY_HALO_HALF_PERIOD_MS, curve: UI_CURVE_MOVE, iterations: -1, playMode: PlayMode.Alternate },
        (): void => { this.haloOpacity = ACTIVITY_HALO_LOW_OPACITY; this.haloScale = ACTIVITY_HALO_LOW_SCALE; });
    } else {
      this.getUIContext().animateTo({ duration: 0 }, (): void => { this.haloOpacity = ACTIVITY_HALO_PEAK_OPACITY; this.haloScale = 1; });
    }
  }

  build() {
    Row() {}
      .width(ACTIVITY_HALO_RADIUS * 2)
      .height(ACTIVITY_HALO_RADIUS * 2)
      .radialGradient({
        center: [ACTIVITY_HALO_RADIUS, ACTIVITY_HALO_RADIUS],
        radius: ACTIVITY_HALO_RADIUS,
        colors: [[Color.Transparent, 0], [Color.Transparent, ACTIVITY_HALO_INNER_STOP], [$r('sys.color.brand'), ACTIVITY_HALO_PEAK_STOP], [Color.Transparent, 1]],
      })
      .opacity(this.haloOpacity)
      .scale({ x: this.haloScale, y: this.haloScale })
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
      .onVisibleAreaChange([0, 1], (visible: boolean): void => {
        this.visible = visible;
        this.syncBreath();
      })
  }
}
