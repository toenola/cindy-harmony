import { curves } from '@kit.ArkUI';
import { HANDOFF_BRAND_CURVE, HANDOFF_SLOGAN_CURVE, UI_MOTION_BUSY_CYCLE_MS, UI_MOTION_FEEDBACK_MS, UI_MOTION_HANDOFF_DELAY_MS,
  UI_MOTION_HANDOFF_SLOGAN_MS, UI_MOTION_HANDOFF_SPINNER_MS } from '../common/UiSurfaceTokens';
import { LOGIN_MODE_PAD_PORTRAIT, LOGIN_MODE_PHONE, LoginStageBox, LoginSurface, resolveLoginSurface } from './LoginStage';

export enum LoginBrandPhase {
  Splash,
  Handoff,
  Final,
}

export function handoffCurve(points: number[]): curves.ICurve {
  return curves.cubicBezierCurve(points[0], points[1], points[2], points[3]);
}

@Component
struct StartupSpinner {
  @Prop diameter: number = 0;
  @State private turned: number = 0;

  aboutToAppear(): void {
    this.turned = Date.now() % UI_MOTION_BUSY_CYCLE_MS * 360 / UI_MOTION_BUSY_CYCLE_MS;
  }

  build() {
    Progress({ value: 25, total: 100, type: ProgressType.Ring })
      .width(this.diameter)
      .height(this.diameter)
      .style({ strokeWidth: this.diameter * 6 / 64, enableSmoothEffect: false })
      .color($r('app.color.startup_spinner'))
      .backgroundColor($r('app.color.startup_spinner_track'))
      .rotate({ angle: this.turned })
      .onAppear(() => {
        this.getUIContext().animateTo({ duration: UI_MOTION_BUSY_CYCLE_MS, curve: Curve.Linear, iterations: -1 }, () => {
          this.turned += 360;
        });
      })
  }
}

@Extend(Image)
function stagePicture(box: LoginStageBox) {
  .syncLoad(true)
  .draggable(false)
  .objectFit(ImageFit.Contain)
  .width(box.w)
  .height(box.h)
  .position({ x: box.x, y: box.y })
}

@Component
export struct LoginBrandStage {
  @Prop viewportWidth: number = 0;
  @Prop viewportHeight: number = 0;
  @Prop busy: boolean = true;
  phase: LoginBrandPhase = LoginBrandPhase.Splash;
  reduced: boolean = false;
  @State private lift: number = 1;
  @State private brandOpacity: number = 1;
  @State private sloganOpacity: number = 0;
  @State private spinnerOpacity: number = 1;
  @State private spinning: boolean = true;

  aboutToAppear(): void {
    if (this.phase !== LoginBrandPhase.Final) return;
    this.lift = 0;
    this.sloganOpacity = 1;
    this.spinning = false;
  }

  private surface(): LoginSurface {
    return resolveLoginSurface(this.viewportWidth, this.viewportHeight);
  }

  private hero(): Resource {
    const mode = this.surface().mode;
    if (mode === LOGIN_MODE_PHONE) return $r('app.media.mobile_login_hero_3x');
    return mode === LOGIN_MODE_PAD_PORTRAIT ? $r('app.media.mobile_login_hero_pad_portrait_2x')
      : $r('app.media.mobile_login_hero_pad_landscape_2x');
  }

  private zoom(): number {
    return 1 + this.lift * (this.surface().splashZoom - 1);
  }

  private zoomCenter(): LoginStageBox {
    const hero = this.surface().place(this.surface().cindy);
    return { x: hero.x + hero.w / 2, y: hero.y + hero.h / 2, w: 0, h: 0 };
  }

  private play(): void {
    if (this.phase !== LoginBrandPhase.Handoff) return;
    const context = this.getUIContext();
    if (this.reduced) {
      context.animateTo({ duration: UI_MOTION_FEEDBACK_MS, onFinish: () => {
        this.lift = 0;
        this.spinning = false;
        context.animateTo({ duration: UI_MOTION_FEEDBACK_MS }, () => {
          this.brandOpacity = 1;
          this.sloganOpacity = 1;
        });
      } }, () => {
        this.brandOpacity = 0;
        this.spinnerOpacity = 0;
      });
      return;
    }
    const surface = this.surface();
    context.animateTo({ duration: UI_MOTION_HANDOFF_SPINNER_MS, onFinish: () => { this.spinning = false; } },
      () => { this.spinnerOpacity = 0; });
    context.animateTo({ duration: surface.brandMoveMs(), delay: UI_MOTION_HANDOFF_DELAY_MS,
      curve: handoffCurve(HANDOFF_BRAND_CURVE) }, () => { this.lift = 0; });
    context.animateTo({ duration: UI_MOTION_HANDOFF_SLOGAN_MS, delay: surface.sloganDelayMs(),
      curve: handoffCurve(HANDOFF_SLOGAN_CURVE) }, () => { this.sloganOpacity = 1; });
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.viewportWidth > 0 && this.viewportHeight > 0) {
        Stack({ alignContent: Alignment.TopStart }) {
          Stack({ alignContent: Alignment.TopStart }) {
            Image(this.hero()).stagePicture(this.surface().place(this.surface().cindy))
            Image($r('app.media.login_wordmark')).stagePicture(this.surface().place(this.surface().word))
              .translate({ y: this.lift * this.surface().wordSplashOffset * this.surface().scale })
          }
          .width('100%')
          .height('100%')
          .scale({ x: this.zoom(), y: this.zoom(), centerX: this.zoomCenter().x, centerY: this.zoomCenter().y })
        }
        .width('100%')
        .height('100%')
        .opacity(this.brandOpacity)
        .translate({ y: this.lift * this.surface().splashOffset * this.surface().scale })
        Stack({ alignContent: Alignment.TopStart }) {
          Image($r('app.media.login_slogan')).stagePicture(this.surface().place(this.surface().slogan))
        }
        .width('100%')
        .height('100%')
        .opacity(this.sloganOpacity)
        if (this.busy && this.spinning) {
          StartupSpinner({ diameter: this.surface().place(this.surface().spinner).w })
            .position({ x: this.surface().place(this.surface().spinner).x, y: this.surface().place(this.surface().spinner).y })
            .opacity(this.spinnerOpacity)
        }
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no-hide-descendants')
    .onAppear(() => this.play())
  }
}
