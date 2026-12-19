import { appIconResource } from '../auth/AppIconChoice';
import { UI_FONT_SECONDARY, UI_ICON_SIZE_STANDARD, UI_SPACE_GROUP, UI_SPACE_SECTION } from '../UiKit';
import { UiActionButton, UiActionKind } from './UiActions';
import { UI_CURVE_EXIT, UI_CURVE_MOVE, UI_MOTION_BUSY_CYCLE_MS, UI_MOTION_FEEDBACK_MS, UI_MOTION_LAYOUT_MS, UI_MOTION_REVEAL_MS, UI_SPLASH_ICON_PX } from './UiSurfaceTokens';

export const STARTUP_PHASE = 'cindyColdStartup';
const STARTUP_ICON = 'coldStartupIcon';
const STARTUP_BUSY = 'coldStartupBusy';
const STARTUP_LIMIT_MS = 2000;

export class StartupGate {
  private phase: string = 'idle';
  private deadline: number = -1;
  private busy: number = -1;
  private wait: number = -1;
  private ready: boolean = false;
  private iconResolved: boolean = false;
  private iconUntil: number = 0;
  private login?: () => void;
  private reduced: boolean = false;
  fadeMs: number = UI_MOTION_LAYOUT_MS;
  iconMs: number = UI_MOTION_REVEAL_MS;

  private change(phase: string): void {
    this.phase = phase;
    AppStorage.setOrCreate(STARTUP_PHASE, phase);
  }

  start(reduced: boolean = false): void {
    if (this.phase !== 'idle') return;
    this.reduced = reduced;
    if (reduced) this.fadeMs = this.iconMs = UI_MOTION_FEEDBACK_MS;
    this.change('waiting');
    this.busy = setTimeout(() => AppStorage.setOrCreate(STARTUP_BUSY, true), UI_MOTION_BUSY_CYCLE_MS);
    this.deadline = setTimeout(() => this.fade(), STARTUP_LIMIT_MS);
  }

  iconLoaded(name: string): void {
    if (this.phase !== 'waiting') return;
    this.iconResolved = true;
    if (name) {
      AppStorage.setOrCreate(STARTUP_ICON, name);
      this.iconUntil = Date.now() + this.iconMs + (this.reduced ? 0 : UI_MOTION_LAYOUT_MS);
    }
    if (this.ready) this.scheduleFade();
  }

  release(login?: () => void): void {
    if (this.phase !== 'waiting') {
      login?.();
      return;
    }
    if (this.ready) return;
    this.ready = true;
    this.login = login;
    this.scheduleFade();
  }

  private scheduleFade(): void {
    clearTimeout(this.wait);
    const delay = this.iconResolved ? this.iconUntil - Date.now() : UI_MOTION_BUSY_CYCLE_MS;
    if (delay <= 0) this.fade();
    else this.wait = setTimeout(() => this.fade(), delay);
  }

  private fade(): void {
    if (this.login) {
      const open = this.login;
      this.finish();
      open();
    } else {
      this.cancelTimers();
      this.change('fading');
      this.wait = setTimeout(() => this.finish(), this.fadeMs);
    }
  }

  private cancelTimers(): void {
    clearTimeout(this.wait);
    clearTimeout(this.deadline);
    clearTimeout(this.busy);
  }

  finish(): void {
    this.cancelTimers();
    this.login = undefined;
    this.change('done');
  }
}

export const coldStartup = new StartupGate();

@Component
export struct StartupSplash {
  @StorageProp(STARTUP_ICON) icon: string = '';
  @StorageProp(STARTUP_BUSY) busy: boolean = false;
  @StorageProp(STARTUP_PHASE) phase: string = 'idle';
  @Prop retrying: boolean = false;
  @Prop error: string = '';
  retry: () => void = (): void => {};

  build() {
    Stack() {
      Image($r('app.media.mobile_splash_icon')).width(UI_SPLASH_ICON_PX + 'px').height(UI_SPLASH_ICON_PX + 'px')
        .opacity(this.icon ? 0 : 1).animation({ duration: coldStartup.iconMs, curve: UI_CURVE_MOVE })
      Image(appIconResource(this.icon)).width(UI_SPLASH_ICON_PX + 'px').height(UI_SPLASH_ICON_PX + 'px')
        .borderRadius(this.getUIContext().px2vp(UI_SPLASH_ICON_PX) / 4).opacity(this.icon ? 1 : 0)
        .animation({ duration: coldStartup.iconMs, curve: UI_CURVE_MOVE })
      Column({ space: UI_SPACE_GROUP }) {
        if (this.error) {
          Text(this.error).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary'))
          UiActionButton({ label: $r('app.string.v160_action_retry'), kind: UiActionKind.Primary, onAction: this.retry })
        } else {
          LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD).color($r('app.color.text_secondary'))
            .opacity(this.busy || this.retrying ? 1 : 0).animation({ duration: coldStartup.iconMs, curve: UI_CURVE_MOVE })
        }
      }.position({ x: '50%', y: '50%' }).markAnchor({ x: '50%' }).offset({ y: this.getUIContext().px2vp(UI_SPLASH_ICON_PX) / 2 + UI_SPACE_SECTION })
    }.width('100%').height('100%').backgroundColor($r('app.color.start_window_background'))
      .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      .hitTestBehavior(this.error ? HitTestMode.Default : HitTestMode.Block)
      .opacity(this.phase === 'fading' ? 0 : 1)
      .animation({ duration: coldStartup.fadeMs, curve: UI_CURVE_EXIT })
  }
}
