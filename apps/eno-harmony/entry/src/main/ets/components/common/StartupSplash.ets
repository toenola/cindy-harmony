import { LoginBrandPhase, LoginBrandStage } from '../auth/LoginBrandStage';
import { LoginStageBox, LoginViewport, resolveLoginSurface } from '../auth/LoginStage';
import { UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_PAGE } from '../UiKit';
import { UiActionButton, UiActionKind } from './UiActions';
import { UI_CURVE_EXIT, UI_MOTION_FEEDBACK_MS, UI_MOTION_SPLASH_FADE_MS } from './UiSurfaceTokens';

export const STARTUP_PHASE = 'cindyColdStartup';
const STARTUP_LIMIT_MS = 2000;
const STARTUP_ERROR_WIDTH = 320;
const STARTUP_ERROR_HEIGHT = 120;

export class StartupGate {
  private phase: string = 'idle';
  private deadline: number = -1;
  private wait: number = -1;
  reduced: boolean = false;
  fadeMs: number = UI_MOTION_SPLASH_FADE_MS;

  private change(phase: string): void {
    this.phase = phase;
    AppStorage.setOrCreate(STARTUP_PHASE, phase);
  }

  start(reduced: boolean = false): void {
    if (this.phase !== 'idle') return;
    this.reduced = reduced;
    if (reduced) this.fadeMs = UI_MOTION_FEEDBACK_MS;
    this.change('waiting');
    this.deadline = setTimeout(() => this.fade(), STARTUP_LIMIT_MS);
  }

  release(): void {
    if (this.phase === 'waiting') this.fade();
  }

  handOff(): boolean {
    if (this.phase !== 'waiting') return false;
    this.cancelTimers();
    this.change('handoff');
    return true;
  }

  settle(durationMs: number): void {
    if (this.phase !== 'handoff') return;
    this.cancelTimers();
    this.wait = setTimeout(() => this.finish(), durationMs);
  }

  private fade(): void {
    this.cancelTimers();
    this.change('fading');
    this.wait = setTimeout(() => this.finish(), this.fadeMs);
  }

  private cancelTimers(): void {
    clearTimeout(this.wait);
    clearTimeout(this.deadline);
  }

  finish(): void {
    this.cancelTimers();
    this.change('done');
  }
}

export const coldStartup = new StartupGate();

@Component
export struct StartupSplash {
  @StorageProp(STARTUP_PHASE) phase: string = 'idle';
  @State private viewportWidth: number = LoginViewport.width;
  @State private viewportHeight: number = LoginViewport.height;
  @Prop error: string = '';
  retry: () => void = (): void => {};

  private errorFrame(): LoginStageBox {
    const surface = resolveLoginSurface(this.viewportWidth, this.viewportHeight);
    const spinner = surface.place(surface.spinner);
    const width = Math.min(STARTUP_ERROR_WIDTH, this.viewportWidth - UI_SPACE_PAGE * 2);
    const left = Math.max(UI_SPACE_PAGE, Math.min(this.viewportWidth - UI_SPACE_PAGE - width, spinner.x + (spinner.w - width) / 2));
    return { x: left, y: Math.min(spinner.y, this.viewportHeight - STARTUP_ERROR_HEIGHT), w: width, h: STARTUP_ERROR_HEIGHT };
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column().width('100%').height('100%').backgroundColor($r('app.color.start_window_background'))
        .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      LoginBrandStage({ viewportWidth: this.viewportWidth, viewportHeight: this.viewportHeight, busy: !this.error })
      if (this.error) {
        Column({ space: UI_SPACE_GROUP }) {
          Text(this.error).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).textAlign(TextAlign.Center)
          UiActionButton({ label: $r('app.string.v160_action_retry'), kind: UiActionKind.Primary, onAction: this.retry })
        }
        .width(this.errorFrame().w)
        .position({ x: this.errorFrame().x, y: this.errorFrame().y })
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_old: Area, area: Area) => {
      LoginViewport.update(area);
      this.viewportWidth = LoginViewport.width;
      this.viewportHeight = LoginViewport.height;
    })
    .hitTestBehavior(this.error ? HitTestMode.Default : HitTestMode.Block)
    .opacity(this.phase === 'fading' ? 0 : 1)
    .animation({ duration: coldStartup.fadeMs, curve: UI_CURVE_EXIT })
  }
}
