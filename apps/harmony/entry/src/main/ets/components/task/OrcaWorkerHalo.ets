import { accessibility } from '@kit.AccessibilityKit';
import { UI_APP_FOREGROUND_STORAGE_KEY } from '../UiKit';

@Component
export struct OrcaWorkerHalo {
  @StorageProp(UI_APP_FOREGROUND_STORAGE_KEY) @Watch('syncBreath') private appForeground: boolean = true;
  @State private haloOpacity: number = 0.46;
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
      this.getUIContext().animateTo({ duration: 1400, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate },
        (): void => { this.haloOpacity = 0.18; this.haloScale = 0.94; });
    } else {
      this.getUIContext().animateTo({ duration: 0 }, (): void => { this.haloOpacity = 0.46; this.haloScale = 1; });
    }
  }

  build() {
    Circle()
      .width(40)
      .height(40)
      .fill(Color.Transparent)
      .stroke($r('sys.color.brand'))
      .strokeWidth(2)
      .blur(4)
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
