import { accessibility } from '@kit.AccessibilityKit';
import { UI_APP_FOREGROUND_STORAGE_KEY } from '../UiKit';

const HALO_RADIUS = 30;
const HALO_PEAK_OPACITY = 0.66;
const HALO_LOW_OPACITY = 0.24;
const HALO_LOW_SCALE = 0.87;

@Component
export struct OrcaWorkerHalo {
  @StorageProp(UI_APP_FOREGROUND_STORAGE_KEY) @Watch('syncBreath') private appForeground: boolean = true;
  @State private haloOpacity: number = HALO_PEAK_OPACITY;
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
      this.getUIContext().animateTo({ duration: 1050, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate },
        (): void => { this.haloOpacity = HALO_LOW_OPACITY; this.haloScale = HALO_LOW_SCALE; });
    } else {
      this.getUIContext().animateTo({ duration: 0 }, (): void => { this.haloOpacity = HALO_PEAK_OPACITY; this.haloScale = 1; });
    }
  }

  build() {
    Row() {}
      .width(HALO_RADIUS * 2)
      .height(HALO_RADIUS * 2)
      .radialGradient({
        center: [HALO_RADIUS, HALO_RADIUS],
        radius: HALO_RADIUS,
        colors: [[Color.Transparent, 0], [Color.Transparent, 0.77], [$r('sys.color.brand'), 0.84], [Color.Transparent, 1]],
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
