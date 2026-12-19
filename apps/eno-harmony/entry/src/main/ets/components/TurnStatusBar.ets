import { LengthMetrics } from '@kit.ArkUI';
import { StatusSurface } from './common/UiSurfaceModifiers';
import { AppServices } from '../core/AppServices';
import { uiAccessibleString } from './common/UiAccessibility';
import {
  sessionActivityDuration,
  sessionActivityMetrics,
  sessionActivityElapsedMs,
} from '../core/messages/SessionActivityPresentation';
import {
  UI_FONT_ACTION_SMALL, UI_FONT_CAPTION, UI_SPACE_TIGHT, UI_SPACE_INLINE,
  UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN, uiAnimateState,
} from './UiKit';

@Component
export struct TurnStatusBar {
  @Prop @Watch('syncActivity') running: boolean = false;
  @Prop @Watch('syncActivity') startedAtMs: number = 0;
  @Prop outputLabel: string = '';
  @Prop rateLabel: string = '';
  @Prop sideTaskRunning: boolean = false;
  @Prop retryPhase: string = '';
  @Prop retryProgress: string = '';
  @State visible: boolean = false;
  @State elapsedMs: number = 0;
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

  private setVisible(visible: boolean): void {
    if (this.visible === visible) return;
    uiAnimateState(this.getUIContext(), (): void => { this.visible = visible; });
  }

  private syncActivity(): void {
    if (!this.running) {
      this.stopClock();
      if (this.visible && this.settle < 0) {
        // Mobile keeps the row alive across the send → streaming handoff.
        this.settle = setTimeout((): void => {
          this.settle = -1;
          this.setVisible(false);
          this.fallbackStartMs = 0;
        }, 600);
      }
      return;
    }
    this.cancelSettle();
    if (this.fallbackStartMs === 0) this.fallbackStartMs = Date.now();
    this.setVisible(true);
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
    if (this.retryPhase === 'retry') return $r('app.string.turn_status_retrying');
    return $r('app.string.turn_status_thinking');
  }

  private durationUnit(unit: Resource, count: number): string {
    try {
      return this.getUIContext().getHostContext()?.resourceManager
        .getIntPluralStringValueSync(unit.id, count, count) ?? String(count);
    } catch (_error) {
      return String(count);
    }
  }

  private elapsedLabel(): string {
    const context = this.getUIContext();
    const time = sessionActivityDuration(this.elapsedMs);
    if (time.days > 0) return uiAccessibleString(context, $r('app.string.turn_status_days',
      this.durationUnit($r('app.plural.turn_duration_day'), time.days),
      this.durationUnit($r('app.plural.turn_duration_hour'), time.hours),
      this.durationUnit($r('app.plural.turn_duration_minute'), time.minutes)));
    if (time.hours > 0) return uiAccessibleString(context, $r('app.string.turn_status_hours',
      this.durationUnit($r('app.plural.turn_duration_hour'), time.hours),
      this.durationUnit($r('app.plural.turn_duration_minute'), time.minutes)));
    const seconds = this.durationUnit($r('app.plural.turn_duration_second'), time.seconds);
    if (time.minutes > 0) return uiAccessibleString(context, $r('app.string.turn_status_minutes',
      this.durationUnit($r('app.plural.turn_duration_minute'), time.minutes), seconds));
    return seconds;
  }

  build() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center,
      space: { main: LengthMetrics.vp(UI_SPACE_INLINE), cross: LengthMetrics.vp(UI_SPACE_TIGHT) } }) {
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
        .constraintSize({ maxWidth: '100%' })
        .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
        .attributeModifier(new StatusSurface('turn'))

        Text(sessionActivityMetrics(this.elapsedLabel(),
          this.outputLabel, this.rateLabel, !this.sideTaskRunning && this.retryPhase.length === 0))
          .fontSize(UI_FONT_CAPTION).fontFamily('monospace')
          .fontColor($r('app.color.text_secondary'))
          .wordBreak(WordBreak.BREAK_WORD)
          .constraintSize({ maxWidth: '100%' })
          .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
          .attributeModifier(new StatusSurface('turn'))
      }
    }
    .width('100%')
    .constraintSize({ minHeight: this.visible ? UI_TOUCH_TARGET_MIN : 0 })
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
    .hitTestBehavior(HitTestMode.None)
  }
}
