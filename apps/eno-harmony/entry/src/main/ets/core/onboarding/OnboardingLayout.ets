export const ONBOARDING_PAGES = 4;
const SYSTEM_BARS_HEIGHT = 70;
const CONTENT_MAX_WIDTH = 430;
const WIDE_CONTENT_MAX_WIDTH = 860;
const WIDE_MIN_WIDTH = 560;
const WIDE_MAX_HEIGHT = 560;
const COMPACT_HEIGHT = 740;
const WIDE_FOOTER_HEIGHT = 64;
const SWIPE_RATIO = 0.18;

export class OnboardingLayout {
  sideBySide: boolean = false;
  compact: boolean = false;
  contentWidth: number = 0;
  sidePadding: number = 0;
  headerHeight: number = 0;
  mediaWidth: number = 0;
  mediaHeight: number = 0;
  posterWidth: number = 0;
  posterHeight: number = 0;
  glow: number = 0;
}

export function onboardingLayout(width: number, height: number): OnboardingLayout {
  const layout = new OnboardingLayout();
  const windowHeight = height + SYSTEM_BARS_HEIGHT;
  layout.sideBySide = width >= WIDE_MIN_WIDTH && height < WIDE_MAX_HEIGHT;
  layout.compact = windowHeight < COMPACT_HEIGHT;
  layout.contentWidth = Math.min(width, layout.sideBySide ? WIDE_CONTENT_MAX_WIDTH : CONTENT_MAX_WIDTH);
  layout.sidePadding = Math.min(32, Math.max(20, layout.contentWidth * 0.065));
  layout.headerHeight = layout.compact ? 54 : 64;
  const inner = Math.max(0, layout.contentWidth - layout.sidePadding * 2);
  layout.mediaWidth = layout.sideBySide ? inner / 2 : inner;
  layout.mediaHeight = layout.sideBySide ? Math.max(160, height - layout.headerHeight - WIDE_FOOTER_HEIGHT)
    : Math.min(layout.compact ? 285 : 340, Math.max(245, windowHeight * 0.4));
  const unit = Math.min(layout.sideBySide ? layout.mediaWidth : layout.contentWidth, layout.mediaHeight / 0.64);
  layout.posterWidth = unit * 1.28;
  layout.posterHeight = unit * 0.64;
  layout.glow = Math.min(330, unit * 0.82, layout.mediaHeight);
  return layout;
}

export function onboardingSwipeTarget(page: number, distance: number, width: number): number {
  if (Math.abs(distance) <= width * SWIPE_RATIO) return page;
  return Math.max(0, Math.min(ONBOARDING_PAGES - 1, page + (distance < 0 ? 1 : -1)));
}

export function onboardingDragOffset(page: number, distance: number, width: number): number {
  return Math.max(-(ONBOARDING_PAGES - 1) * width, Math.min(0, -page * width + distance));
}
