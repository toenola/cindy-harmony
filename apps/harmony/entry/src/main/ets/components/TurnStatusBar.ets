import { uiMaterial } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import {
  sessionActivityDuration,
  sessionActivityElapsedMs,
} from '../core/messages/SessionActivityPresentation';
import {
  UI_FONT_ACTION_SMALL, UI_FONT_CAPTION, UI_RADIUS_CAPSULE, UI_SPACE_TIGHT, UI_SPACE_INLINE,
  UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN,
} from './UiKit';

@Component
export struct TurnStatusBar {
  @Prop @Watch('syncActivity') running: boolean = false;
  @Prop @Watch('syncActivity') startedAtMs: number = 0;
  @Prop outputLabel: string = '';
  @Prop rateLabel: string = '';
  @Prop backdropNeeded: boolean = false;
  @Prop sideTaskRunning: boolean = false;
  @Prop retryPhase: string = '';
  @Prop retryProgress: string = '';
  @State visible: boolean = false;
  @State elapsedMs: number = 0;
  private readonly glassSupported: boolean = uiMaterial.isImmersiveMaterialSupported();
  private readonly thinGlass: uiMaterial.ImmersiveMaterial =
    new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.THIN });
  private fallbackStartMs: number = 0;
  private clock: number = -1;
  private settle: number = -1;
  private offLifecycle?: () => void;

  aboutToAppear(): void {
    this.offLifecycle = AppServices.instance.onModulePush(
      (_device: string, channel: string, _payload: Object | undefined): void => {
        if (channel === 'app-foreground') this.syncActivity();
      });
    this.syncActivity();
  }

  aboutToDisappear(): void {
    this.offLifecycle?.();
    this.offLifecycle = undefined;
    this.stopClock();
    this.cancelSettle();
  }

  private cancelSettle(): void {
    if (this.settle < 0) return;
    clearTimeout(this.settle);
    this.settle = -1;
  }

  private stopClock(): void {
    if (this.clock < 0) return;
    clearInterval(this.clock);
    this.clock = -1;
  }

  private updateElapsed(): void {
    const start = this.startedAtMs > 0 ? this.startedAtMs : this.fallbackStartMs;
    const elapsed = Math.floor(sessionActivityElapsedMs(Date.now(), start) / 1000) * 1000;
    if (elapsed !== this.elapsedMs) this.elapsedMs = elapsed;
  }

  private syncActivity(): void {
    if (!this.running) {
      this.stopClock();
      if (this.visible && this.settle < 0) {
        // Mobile keeps the row alive across the send → streaming handoff.
        this.settle = setTimeout((): void => {
          this.settle = -1;
          this.visible = false;
          this.fallbackStartMs = 0;
        }, 600);
      }
      return;
    }
    this.cancelSettle();
    if (this.fallbackStartMs === 0) this.fallbackStartMs = Date.now();
    this.visible = true;
    if (!AppServices.instance.appInForeground) {
      this.stopClock();
      return;
    }
    this.updateElapsed();
    if (this.clock < 0) this.clock = setInterval((): void => this.updateElapsed(), 1000);
  }

  private phaseLabel(): Resource {
    if (this.retryPhase === 'reconnect') return $r('app.string.turn_status_reconnect');
    if (this.retryPhase === 'overload') return $r('app.string.turn_status_overload');
    if (this.retryPhase === 'rate_limit') return $r('app.string.turn_status_rate_limit');
    return $r('app.string.turn_status_thinking');
  }

  private elapsedLabel(): Resource {
    const time = sessionActivityDuration(this.elapsedMs);
    if (time.days > 0) return $r('app.string.turn_status_days', time.days, time.hours, time.minutes);
    if (time.hours > 0) return $r('app.string.turn_status_hours', time.hours, time.minutes);
    if (time.minutes > 0) return $r('app.string.turn_status_minutes', time.minutes, time.seconds);
    return $r('app.string.turn_status_seconds', time.seconds);
  }

  @Builder
  capsuleBackdrop() {
    if (this.backdropNeeded) {
      if (this.glassSupported) {
        Row()
          .width('100%').height('100%')
          .borderRadius(UI_RADIUS_CAPSULE)
          .systemMaterial(this.thinGlass)
          .transition(TransitionEffect.OPACITY)
      } else {
        Row()
          .width('100%').height('100%')
          .borderRadius(UI_RADIUS_CAPSULE)
          .backgroundColor($r('sys.color.comp_background_primary'))
          .opacity(0.82)
          .transition(TransitionEffect.OPACITY)
      }
    }
  }

  build() {
    Row({ space: UI_SPACE_INLINE }) {
      if (this.visible) {
        Row({ space: UI_SPACE_TIGHT }) {
          Text('✧')
            .fontSize(UI_FONT_ACTION_SMALL)
            .fontColor($r('app.color.text_secondary'))
            .accessibilityLevel('no')
          Text(this.phaseLabel())
            .fontSize(UI_FONT_CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (this.retryProgress.length > 0) {
            Text(this.retryProgress)
              .fontSize(UI_FONT_CAPTION).fontFamily('monospace')
              .fontColor($r('app.color.text_secondary')).flexShrink(1)
          }
        }
        .flexShrink(1)
        .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
        .background(this.capsuleBackdrop)

        Row().layoutWeight(1)

        Row({ space: UI_SPACE_TIGHT }) {
          Text(this.elapsedLabel())
            .fontSize(UI_FONT_CAPTION).fontFamily('monospace')
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
          if (!this.sideTaskRunning && this.retryPhase.length === 0 && this.outputLabel.length > 0) {
            Text('·').fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).accessibilityLevel('no')
            Text(this.outputLabel).fontSize(UI_FONT_CAPTION).fontFamily('monospace')
              .fontColor($r('app.color.text_secondary')).maxLines(1)
          }
          if (!this.sideTaskRunning && this.retryPhase.length === 0
            && this.outputLabel.length > 0 && this.rateLabel.length > 0) {
            Text('·')
              .fontSize(UI_FONT_CAPTION)
              .fontColor($r('app.color.text_secondary'))
              .accessibilityLevel('no')
            Text(this.rateLabel)
              .fontSize(UI_FONT_CAPTION).fontFamily('monospace')
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
          }
        }
        .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
        .background(this.capsuleBackdrop)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
    .hitTestBehavior(HitTestMode.None)
  }
}
