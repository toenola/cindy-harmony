import { appIconResource, CURRENT_APP_ICON } from '../auth/AppIconChoice';
import { HELLO_LOGO, UI_CURVE_EXIT, UI_RADIUS_LARGE, UI_SPLASH_FADE_MS } from './UiSurfaceTokens';

export const STARTUP_PHASE = 'cindyColdStartup';
const STARTUP_LIMIT_MS = 2000;

export class StartupGate {
  private phase: string = 'idle';
  private timer: number = -1;

  private change(phase: string): void {
    this.phase = phase;
    AppStorage.setOrCreate(STARTUP_PHASE, phase);
  }

  start(): void {
    if (this.phase !== 'idle') return;
    this.change('waiting');
    this.timer = setTimeout(() => this.release(), STARTUP_LIMIT_MS);
  }

  release(): void {
    if (this.phase !== 'waiting') return;
    clearTimeout(this.timer);
    this.change('fading');
    this.timer = setTimeout(() => this.finish(), UI_SPLASH_FADE_MS);
  }

  finish(): void {
    clearTimeout(this.timer);
    this.change('done');
  }
}

export const coldStartup = new StartupGate();

@Component
export struct StartupSplash {
  @StorageProp(CURRENT_APP_ICON) icon: string = '';
  @StorageProp(STARTUP_PHASE) phase: string = 'idle';

  build() {
    Stack() {
      Image(appIconResource(this.icon)).width(HELLO_LOGO).height(HELLO_LOGO).borderRadius(UI_RADIUS_LARGE)
    }.width('100%').height('100%').backgroundColor($r('app.color.start_window_background'))
      .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      .hitTestBehavior(HitTestMode.Block)
      .opacity(this.phase === 'fading' ? 0 : 1)
      .animation({ duration: UI_SPLASH_FADE_MS, curve: UI_CURVE_EXIT })
  }
}
