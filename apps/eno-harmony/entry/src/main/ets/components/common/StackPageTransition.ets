import { accessibility } from '@kit.AccessibilityKit';
import { i18n } from '@kit.LocalizationKit';
import { UI_MOTION_LAYOUT_MS, SURFACE_REDUCED_MOTION_MS, UI_CURVE_MOVE } from './UiSurfaceTokens';

type PageTransitionEnterAttribute = PageTransitionEnterInterface;
type PageTransitionExitAttribute = PageTransitionExitInterface;

@Builder
export function stackPageTransition(pushed: boolean) {
  if (accessibility.isAnimationReduceEnabledSync()) {
    if (pushed) {
      PageTransitionEnter({ type: RouteType.Push, duration: SURFACE_REDUCED_MOTION_MS, curve: UI_CURVE_MOVE }).opacity(0)
    }
    PageTransitionExit({ type: RouteType.Pop, duration: SURFACE_REDUCED_MOTION_MS, curve: UI_CURVE_MOVE }).opacity(0)
    PageTransitionExit({ type: RouteType.Push, duration: SURFACE_REDUCED_MOTION_MS, curve: UI_CURVE_MOVE }).opacity(1)
    PageTransitionEnter({ type: RouteType.Pop, duration: SURFACE_REDUCED_MOTION_MS, curve: UI_CURVE_MOVE }).opacity(1)
  } else {
    if (pushed) {
      PageTransitionEnter({ type: RouteType.Push, duration: UI_MOTION_LAYOUT_MS, curve: UI_CURVE_MOVE })
        .slide(i18n.isRTL(i18n.System.getSystemLocale()) ? SlideEffect.Left : SlideEffect.Right)
    }
    PageTransitionExit({ type: RouteType.Pop, duration: UI_MOTION_LAYOUT_MS, curve: UI_CURVE_MOVE })
      .slide(i18n.isRTL(i18n.System.getSystemLocale()) ? SlideEffect.Left : SlideEffect.Right)
    PageTransitionExit({ type: RouteType.Push, duration: UI_MOTION_LAYOUT_MS, curve: UI_CURVE_MOVE }).opacity(1)
    PageTransitionEnter({ type: RouteType.Pop, duration: UI_MOTION_LAYOUT_MS, curve: UI_CURVE_MOVE }).opacity(1)
  }
}
