import { stackPageTransition } from '../components/common/StackPageTransition';
import { accessibility } from '@kit.AccessibilityKit';
import { curves, router } from '@kit.ArkUI';
import { LoginViewport } from '../components/auth/LoginStage';
import { coldStartup, STARTUP_PHASE, StartupSplash } from '../components/common/StartupSplash';
import { UiActionButton, UiIconButton, UiSheetPrimaryButton } from '../components/common/UiActions';
import { ONBOARDING_GLOW_OPACITY, ONBOARDING_SPRING_DAMPING, ONBOARDING_SPRING_MASS, ONBOARDING_SPRING_STIFFNESS, UI_MOTION_LAYOUT_MS,
  UI_MOTION_ONBOARDING_DEMO_MS, UI_RADIUS_PILL } from '../components/common/UiSurfaceTokens';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_TITLE_L, UI_FONT_TITLE_M, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_TOUCH_TARGET_MIN,
  uiFontSize } from '../components/UiKit';
import { AppServices } from '../core/AppServices';
import { harmonyV12String } from '../core/HarmonyStrings';
import { ONBOARDING_PAGES, onboardingDragOffset, OnboardingLayout, onboardingLayout, onboardingSwipeTarget } from '../core/onboarding/OnboardingLayout';
import { AppAppearance } from '../core/settings/AppAppearance';

const POSTERS: Resource[] = [
  $r('app.media.onboarding_poster_1'),
  $r('app.media.onboarding_poster_2'),
  $r('app.media.onboarding_poster_3'),
  $r('app.media.onboarding_poster_4'),
];
const PAGE_KEYS: string[] = ['welcome', 'team', 'remote', 'game'];
const CAPTION_MAX_WIDTH = 360;
const DOT_SIZE = 7;
const DOT_ACTIVE_WIDTH = 22;
const DOT_HIT_WIDTH = 28;
const THEME_LIGHT = 1;
const THEME_DARK = 2;

@Entry
@Component
struct OnboardingPage {
  @StorageProp(STARTUP_PHASE) private splashPhase: string = 'done';
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private colorMode: number = -1;
  @State private viewportWidth: number = LoginViewport.width;
  @State private viewportHeight: number = LoginViewport.height;
  @State private stageHeight: number = 0;
  @State private page: number = 0;
  @State private pagesOffset: number = 0;
  @State private demoPlaying: boolean = false;
  private replay: boolean = false;
  private account: string = '';
  private reduced: boolean = false;
  private leaving: boolean = false;
  private demoTimer: number = -1;

  private routeFlag(name: string): boolean {
    const params = router.getParams() as Record<string, Object> | undefined;
    return params?.[name] === true;
  }

  pageTransition() {
    if (this.routeFlag('coldSplash')) {
      PageTransitionEnter({ type: RouteType.Push, duration: 0 }).opacity(1)
    }
    stackPageTransition(this.routeFlag('replay'))
  }

  aboutToAppear(): void {
    this.replay = this.routeFlag('replay');
    this.account = AppServices.instance.auth.activeMembership;
    try { this.reduced = accessibility.isAnimationReduceEnabledSync(); } catch (_) {}
  }

  aboutToDisappear(): void {
    this.stopDemo();
  }

  onBackPress(): boolean {
    if (this.splashPhase === 'done') void this.finish();
    return true;
  }

  private copy(key: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), 'v167_onboarding_' + key);
  }

  private pageTitle(index: number): string {
    return this.copy(PAGE_KEYS[index] + '_title');
  }

  private pageLabel(index: number): string {
    return harmonyV12String(this.getUIContext().getHostContext(), 'v167_onboarding_page', String(index + 1), this.pageTitle(index));
  }

  private lastPage(): boolean {
    return this.page === ONBOARDING_PAGES - 1;
  }

  private frameLayout(): OnboardingLayout {
    return onboardingLayout(this.viewportWidth, this.viewportHeight);
  }

  private stopDemo(): void {
    clearInterval(this.demoTimer);
    this.demoTimer = -1;
    this.demoPlaying = false;
  }

  private startDemo(): void {
    if (this.lastPage()) return;
    this.stopDemo();
    this.demoPlaying = true;
    this.demoTimer = setInterval(() => {
      if (this.lastPage()) this.stopDemo();
      else this.showPage(this.page + 1);
    }, UI_MOTION_ONBOARDING_DEMO_MS);
  }

  private showPage(target: number): void {
    this.page = target;
    const offset = -target * this.viewportWidth;
    if (this.reduced) {
      this.pagesOffset = offset;
      return;
    }
    this.getUIContext().animateTo({
      curve: curves.interpolatingSpring(0, ONBOARDING_SPRING_MASS, ONBOARDING_SPRING_STIFFNESS, ONBOARDING_SPRING_DAMPING),
    }, () => { this.pagesOffset = offset; });
  }

  private turnTo(target: number): void {
    this.stopDemo();
    this.showPage(target);
  }

  private async finish(): Promise<void> {
    if (this.leaving) return;
    this.leaving = true;
    this.stopDemo();
    if (this.replay) {
      router.back();
      return;
    }
    await AppServices.instance.onboarding.complete(this.account);
    await router.replaceUrl({ url: 'pages/TaskListPage' });
  }

  private applyViewport(area: Area): void {
    LoginViewport.update(area);
    this.viewportWidth = LoginViewport.width;
    this.viewportHeight = LoginViewport.height;
    this.pagesOffset = -this.page * this.viewportWidth;
    if (this.viewportHeight > 0) coldStartup.release();
  }

  @Builder
  private header() {
    Row({ space: UI_SPACE_INLINE }) {
      Image($r('app.media.onboarding_wordmark'))
        .width(this.frameLayout().compact ? 70 : 79)
        .height(this.frameLayout().compact ? 22 : 25)
        .objectFit(ImageFit.Contain)
        .accessibilityText('Cindy')
      Blank()
      UiIconButton({
        label: this.copy(this.colorMode === 0 ? 'theme_light' : 'theme_dark'),
        glyph: this.colorMode === 0 ? $r('sys.symbol.sun_max') : $r('sys.symbol.moon'),
        onAction: () => { void AppAppearance.instance.change('theme', this.colorMode === 0 ? THEME_LIGHT : THEME_DARK); },
      })
      UiActionButton({ label: $r('app.string.v167_onboarding_skip'), compact: true, onAction: () => { void this.finish(); } })
    }
    .width('100%')
    .constraintSize({ minHeight: this.frameLayout().headerHeight })
    .padding({ left: this.frameLayout().sidePadding, right: this.frameLayout().sidePadding })
  }

  @Builder
  private pageMedia(index: number) {
    Stack() {
      Circle()
        .width(this.frameLayout().glow)
        .height(this.frameLayout().glow)
        .fill($r('app.color.onboarding_glow'))
        .opacity(ONBOARDING_GLOW_OPACITY)
      Image(POSTERS[index])
        .width(this.frameLayout().posterWidth)
        .height(this.frameLayout().posterHeight)
        .objectFit(ImageFit.Contain)
        .draggable(false)
    }
    .width(this.frameLayout().mediaWidth)
    .height(this.frameLayout().mediaHeight)
    .clip(true)
    .accessibilityLevel('no-hide-descendants')
  }

  @Builder
  private pageCaption(index: number) {
    Column({ space: this.frameLayout().compact ? UI_SPACE_INLINE : UI_SPACE_GROUP }) {
      Text(this.pageTitle(index))
        .fontSize(this.frameLayout().compact ? UI_FONT_TITLE_M : UI_FONT_TITLE_L)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)
      Text(this.copy(PAGE_KEYS[index] + '_text'))
        .fontSize(uiFontSize(15))
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
    }
    .justifyContent(FlexAlign.Center)
    .constraintSize({
      maxWidth: Math.min(CAPTION_MAX_WIDTH, this.frameLayout().mediaWidth),
      minHeight: this.frameLayout().sideBySide ? this.frameLayout().mediaHeight : Math.max(0, this.stageHeight - this.frameLayout().mediaHeight),
    })
    .padding({ top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
  }

  @Builder
  private pageContent(index: number) {
    Scroll() {
      if (this.frameLayout().sideBySide) {
        Row() {
          this.pageMedia(index)
          this.pageCaption(index)
        }
      } else {
        Column() {
          this.pageMedia(index)
          this.pageCaption(index)
        }
      }
    }
    .width(this.viewportWidth)
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .accessibilityLevel(index === this.page ? 'auto' : 'no-hide-descendants')
  }

  @Builder
  private dots() {
    Row() {
      ForEach(PAGE_KEYS, (key: string, index: number) => {
        Row() {
          Row()
            .width(index === this.page ? DOT_ACTIVE_WIDTH : DOT_SIZE)
            .height(DOT_SIZE)
            .borderRadius(UI_RADIUS_PILL)
            .backgroundColor(index === this.page ? $r('app.color.onboarding_dot_active') : $r('app.color.onboarding_dot'))
            .animation({ duration: this.reduced ? 0 : UI_MOTION_LAYOUT_MS })
        }
        .justifyContent(FlexAlign.Center)
        .width(DOT_HIT_WIDTH)
        .height(UI_TOUCH_TARGET_MIN)
        .accessibilityGroup(true)
        .accessibilityText(this.pageLabel(index))
        .accessibilitySelected(index === this.page)
        .onClick(() => this.turnTo(index))
      }, (key: string): string => key)
    }
    .justifyContent(FlexAlign.Center)
    .accessibilityText($r('app.string.v167_onboarding_pages'))
  }

  @Builder
  private nextAction() {
    UiSheetPrimaryButton({
      label: this.lastPage() ? $r('app.string.v167_onboarding_start') : $r('app.string.v167_onboarding_next'),
      trailingGlyph: this.lastPage() ? undefined : $r('sys.symbol.chevron_right'),
      onAction: () => {
        if (this.lastPage()) void this.finish();
        else this.turnTo(this.page + 1);
      },
    })
  }

  @Builder
  private demoAction() {
    UiActionButton({
      label: this.demoPlaying ? $r('app.string.v167_onboarding_stop_demo') : $r('app.string.v167_onboarding_demo'),
      compact: true,
      actionEnabled: this.demoPlaying || !this.lastPage(),
      onAction: () => {
        if (this.demoPlaying) this.stopDemo();
        else this.startDemo();
      },
    })
  }

  @Builder
  private footer() {
    if (this.frameLayout().sideBySide) {
      Row({ space: UI_SPACE_GROUP }) {
        this.dots()
        Blank()
        this.demoAction()
        Row() { this.nextAction() }.width('40%')
      }
      .width('100%')
      .padding({ left: this.frameLayout().sidePadding, right: this.frameLayout().sidePadding, bottom: UI_SPACE_INLINE })
    } else {
      Column() {
        Row() { this.dots() }.height(this.frameLayout().compact ? 47 : 60)
        this.nextAction()
        this.demoAction()
      }
      .width('100%')
      .padding({ left: this.frameLayout().sidePadding, right: this.frameLayout().sidePadding, bottom: UI_SPACE_INLINE })
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column().width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
        .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
      Column() {
        Column() { this.header() }.width(this.frameLayout().contentWidth)
        Stack({ alignContent: Alignment.TopStart }) {
          Row() {
            ForEach(PAGE_KEYS, (key: string, index: number) => {
              this.pageContent(index)
            }, (key: string): string => key)
          }
          .width(this.viewportWidth * ONBOARDING_PAGES)
          .height('100%')
          .translate({ x: this.pagesOffset })
        }
        .width('100%')
        .layoutWeight(1)
        .clip(true)
        .onAreaChange((_old: Area, area: Area) => { this.stageHeight = Number(area.height); })
        .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 8 })
          .onActionStart(() => this.stopDemo())
          .onActionUpdate((event: GestureEvent) => {
            this.pagesOffset = onboardingDragOffset(this.page, event.offsetX, this.viewportWidth);
          })
          .onActionEnd((event: GestureEvent) => this.turnTo(onboardingSwipeTarget(this.page, event.offsetX, this.viewportWidth)))
          .onActionCancel(() => this.turnTo(this.page)))
        Column() { this.footer() }.width(this.frameLayout().contentWidth)
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Center)
      if (this.splashPhase === 'waiting' || this.splashPhase === 'fading') {
        StartupSplash()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_page'))
    .onAreaChange((_old: Area, area: Area) => this.applyViewport(area))
  }
}
