import { UI_MOTION_HANDOFF_DELAY_MS, UI_MOTION_HANDOFF_MOVE_MS, UI_MOTION_HANDOFF_SETTLE_MS, UI_MOTION_HANDOFF_SLOGAN_DELAY_MS,
  UI_MOTION_HANDOFF_SLOGAN_MS } from '../common/UiSurfaceTokens';

export interface LoginStageBox {
  x: number;
  y: number;
  w: number;
  h: number;
}

export const LOGIN_MODE_PHONE = 'phone';
export const LOGIN_MODE_PAD_PORTRAIT = 'pad-portrait';
export const LOGIN_MODE_PAD_LANDSCAPE = 'pad-landscape';
export const LOGIN_MODE_COMPACT_WIDE = 'compact-wide';

const STAGE_WIDTH = 750;
const SHORT_HEIGHT = 1334;
const LONG_HEIGHT = 1624;
const GROUP_WIDTH = 680;
const GROUP_HEIGHT = 622;
const GROUP_X = 35;
const SLOGAN_RATIO = 682 / 196;
const WORD_RATIO = 2.93;
const PAD_HERO_RATIO = 579.000061 / 481.430176;
const HEAD_LEFT_CLEAR = 0.385;
const HEAD_TOP_CLEAR = 0.135;
const SLOGAN_EDGE = 16;
const SPINNER_GAP = 44;
const PANEL_GAP = 16;
const SPLASH_HERO_HEIGHT = 902 / LONG_HEIGHT;

function stageBox(x: number, y: number, w: number, h: number): LoginStageBox {
  return { x: x, y: y, w: w, h: h };
}

function lerp(from: number, to: number, t: number): number {
  return from + (to - from) * t;
}

function lerpBox(from: LoginStageBox, to: LoginStageBox, t: number): LoginStageBox {
  return stageBox(lerp(from.x, to.x, t), lerp(from.y, to.y, t), lerp(from.w, to.w, t), lerp(from.h, to.h, t));
}

function shrinkBox(box: LoginStageBox, ratio: number): LoginStageBox {
  return stageBox(STAGE_WIDTH / 2 + (box.x - STAGE_WIDTH / 2) * ratio, box.y * ratio, box.w * ratio, box.h * ratio);
}

function sloganBesideHead(cindy: LoginStageBox, maxWidth: number): LoginStageBox {
  const right = cindy.x + cindy.w * HEAD_LEFT_CLEAR;
  const bottom = cindy.y + cindy.h * HEAD_TOP_CLEAR;
  const width = Math.min(maxWidth, right - SLOGAN_EDGE);
  const height = width / SLOGAN_RATIO;
  return stageBox(right - width, bottom - height, width, height);
}

export class LoginSurface {
  mode: string = LOGIN_MODE_PHONE;
  viewportWidth: number = 0;
  viewportHeight: number = 0;
  scale: number = 1;
  offsetX: number = 0;
  offsetY: number = 0;
  cindy: LoginStageBox = stageBox(0, 0, 0, 0);
  slogan: LoginStageBox = stageBox(0, 0, 0, 0);
  word: LoginStageBox = stageBox(0, 0, 0, 0);
  spinner: LoginStageBox = stageBox(0, 0, 0, 0);
  loginX: number = 0;
  loginY: number = 0;
  loginGroupScale: number = 1;
  splashOffset: number = 0;
  splashZoom: number = 1;
  wordSplashOffset: number = 0;

  place(box: LoginStageBox): LoginStageBox {
    return stageBox(this.offsetX + box.x * this.scale, this.offsetY + box.y * this.scale, box.w * this.scale, box.h * this.scale);
  }

  loginLeft(): number { return this.offsetX + this.loginX * this.scale; }

  loginTop(): number { return this.offsetY + this.loginY * this.scale; }

  loginWidth(): number { return GROUP_WIDTH * this.loginGroupScale * this.scale; }

  brandMoveMs(): number {
    return this.splashOffset === 0 && this.wordSplashOffset === 0 ? 0 : UI_MOTION_HANDOFF_MOVE_MS;
  }

  panelDelayMs(): number { return UI_MOTION_HANDOFF_DELAY_MS + this.brandMoveMs(); }

  sloganDelayMs(): number { return this.panelDelayMs() + UI_MOTION_HANDOFF_SLOGAN_DELAY_MS; }

  handoffMs(): number { return this.sloganDelayMs() + UI_MOTION_HANDOFF_SLOGAN_MS + UI_MOTION_HANDOFF_SETTLE_MS; }
}

function loginMode(width: number, height: number): string {
  if (width > height) {
    if (width >= 1000 && height >= 690) return LOGIN_MODE_PAD_LANDSCAPE;
    if (width >= 560) return LOGIN_MODE_COMPACT_WIDE;
    return LOGIN_MODE_PHONE;
  }
  return width >= 700 ? LOGIN_MODE_PAD_PORTRAIT : LOGIN_MODE_PHONE;
}

function centerStage(surface: LoginSurface, width: number, height: number, scale: number): void {
  surface.scale = scale;
  surface.offsetX = (surface.viewportWidth - width * scale) / 2;
  surface.offsetY = (surface.viewportHeight - height * scale) / 2;
}

function centerWideSplash(surface: LoginSurface): void {
  const word = surface.word;
  const size = surface.spinner.w;
  const top = surface.cindy.y + (surface.cindy.h - word.h - SPINNER_GAP - size) / 2;
  surface.wordSplashOffset = top - word.y;
  surface.splashOffset = (surface.viewportHeight / 2 - surface.offsetY) / surface.scale - surface.cindy.y - surface.cindy.h / 2;
  surface.spinner = stageBox(word.x + (word.w - size) / 2, top + word.h + SPINNER_GAP + surface.splashOffset, size, size);
}

function fillPadPortrait(surface: LoginSurface): void {
  centerStage(surface, 744, 1133, Math.min(surface.viewportWidth / 744, surface.viewportHeight / 1133));
  surface.cindy = stageBox(99, 80, 546, 656.814514);
  surface.slogan = sloganBesideHead(surface.cindy, 247.03);
  surface.word = stageBox(237.6, 514.11, 269.51, 92.05);
  surface.loginX = 105;
  surface.loginY = 621;
  surface.loginGroupScale = 0.794117;
  surface.spinner = stageBox(352, 804, 40, 40);
  surface.splashOffset = 158;
}

function fillPadLandscape(surface: LoginSurface, minScale: number): void {
  centerStage(surface, 1180, 820,
    Math.max(minScale, Math.min(surface.viewportWidth / 1180, surface.viewportHeight / 820)));
  surface.cindy = stageBox(86, 73, 481.430176, 579.000061);
  surface.slogan = stageBox(157.14, 548, 339.16, 97.2);
  surface.word = stageBox(736.73, 192.57, 297.32, 101.55);
  surface.loginX = 662;
  surface.loginY = 328;
  surface.loginGroupScale = 0.655357;
  surface.spinner = stageBox(853, 479, 48, 48);
  centerWideSplash(surface);
}

function fillShortWide(surface: LoginSurface): void {
  const width = surface.viewportWidth;
  const height = surface.viewportHeight;
  const groupScale = Math.min(0.58, (width - 192) / GROUP_WIDTH);
  const groupWidth = GROUP_WIDTH * groupScale;
  const brandWidth = Math.min(200, width - groupWidth - 48, (height - 24) / (PAD_HERO_RATIO + 1 / WORD_RATIO));
  const heroHeight = brandWidth * PAD_HERO_RATIO;
  const brandTop = Math.max(16, (height - heroHeight - 76) / 2);
  const sloganHeight = heroHeight * 0.145;
  const sloganWidth = sloganHeight * SLOGAN_RATIO;
  surface.cindy = stageBox(16, brandTop, brandWidth, heroHeight);
  surface.slogan = stageBox(16 + (brandWidth - sloganWidth) / 2, brandTop + heroHeight * 0.815, sloganWidth, sloganHeight);
  surface.word = stageBox(16, brandTop + heroHeight - 8, brandWidth, brandWidth / WORD_RATIO);
  surface.loginX = width - groupWidth - 16;
  surface.loginY = Math.max(16, (height - GROUP_HEIGHT * groupScale) / 2);
  surface.loginGroupScale = groupScale;
  surface.spinner = stageBox(surface.loginX + groupWidth / 2 - 12, height / 2 - 12, 24, 24);
}

function fillCompactWide(surface: LoginSurface): void {
  const width = surface.viewportWidth;
  const height = surface.viewportHeight;
  if (width < 760 || height < 480) {
    fillShortWide(surface);
    return;
  }
  fillPadLandscape(surface, 0);
  const groupScale = Math.min(0.58, (width / 2 - 24) / GROUP_WIDTH, (height - 120) / GROUP_HEIGHT);
  surface.loginGroupScale = groupScale / surface.scale;
  surface.loginX = (width * 0.75 - GROUP_WIDTH / 2 * groupScale - surface.offsetX) / surface.scale;
  surface.loginY = (Math.max(108, (height - GROUP_HEIGHT * groupScale) / 2) - surface.offsetY) / surface.scale;
  surface.word = stageBox(surface.word.x, (32 - surface.offsetY) / surface.scale, surface.word.w, surface.word.h);
  centerWideSplash(surface);
}

function fillPhone(surface: LoginSurface): void {
  surface.scale = surface.viewportWidth / STAGE_WIDTH;
  const visible = surface.viewportHeight / surface.scale;
  const stage = Math.max(600, Math.min(1800, visible));
  const shortCindy = stageBox(75, 60, 599, 720);
  const shortWord = stageBox(208, 487, 335, 115);
  let sloganWidth = 254.01;
  if (stage < SHORT_HEIGHT) {
    const ratio = Math.max(0.25, (stage - 600) / 734);
    surface.cindy = shrinkBox(shortCindy, ratio);
    surface.word = shrinkBox(shortWord, ratio);
    surface.loginY = Math.min(622, Math.max(surface.word.y + surface.word.h + PANEL_GAP, stage - 640));
    sloganWidth *= ratio;
  } else {
    const t = Math.min(1, (stage - SHORT_HEIGHT) / (LONG_HEIGHT - SHORT_HEIGHT));
    surface.cindy = lerpBox(shortCindy, stageBox(0, 106, 750, 902), t);
    surface.word = lerpBox(shortWord, stageBox(182, 669.17, 387, 132.18), t);
    surface.loginY = lerp(622, 827, t);
    sloganWidth = lerp(sloganWidth, 269.66, t);
  }
  surface.slogan = sloganBesideHead(surface.cindy, sloganWidth);
  surface.loginX = GROUP_X;
  const splashHeight = surface.viewportWidth > surface.viewportHeight ? visible : stage;
  surface.splashOffset = Math.round((splashHeight - surface.cindy.h) / 2 - surface.cindy.y);
  surface.splashZoom = Math.max(1, Math.min(STAGE_WIDTH / surface.cindy.w, SPLASH_HERO_HEIGHT * stage / surface.cindy.h));
  const center = surface.cindy.y + surface.cindy.h / 2;
  const wordBottom = center + (surface.word.y + surface.word.h - center) * surface.splashZoom;
  surface.spinner = stageBox(343, Math.round(wordBottom + surface.splashOffset + SPINNER_GAP), 64, 64);
}

export function resolveLoginSurface(width: number, height: number): LoginSurface {
  const surface = new LoginSurface();
  surface.viewportWidth = width;
  surface.viewportHeight = height;
  if (width <= 0 || height <= 0) {
    surface.scale = 0;
    return surface;
  }
  surface.mode = loginMode(width, height);
  if (surface.mode === LOGIN_MODE_PAD_PORTRAIT) fillPadPortrait(surface);
  else if (surface.mode === LOGIN_MODE_PAD_LANDSCAPE) fillPadLandscape(surface, 0.85);
  else if (surface.mode === LOGIN_MODE_COMPACT_WIDE) fillCompactWide(surface);
  else fillPhone(surface);
  return surface;
}

export class LoginViewport {
  static width: number = 0;
  static height: number = 0;

  static update(area: Area): void {
    LoginViewport.width = Number(area.width);
    LoginViewport.height = Number(area.height);
  }
}
