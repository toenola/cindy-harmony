import { UI_TOUCH_TARGET_MIN } from './UiKit';

export const COMPOSER_COLLAPSED_ROW_GAP = 4;
export const COMPOSER_COLLAPSED_ROW_INSET = 10;
export const COMPOSER_MODEL_ICON_WIDTH = 16;
export const COMPOSER_MODEL_CHEVRON_WIDTH = 11;
export const COMPOSER_MODEL_PILL_GAP = 4;
export const COMPOSER_MODEL_LEFT_PADDING = 12;
export const COMPOSER_MODEL_SINGLE_RIGHT_PADDING = 10;
export const COMPOSER_MODEL_ICON_ONLY_FONT_SCALE = 1.3;

export function collapsedModelLabelWidth(width: number, fontScale: number, adjacentButtons: number,
  modelMaxWidth: number): number {
  if (fontScale >= COMPOSER_MODEL_ICON_ONLY_FONT_SCALE) return 0;
  const modelLeading = COMPOSER_MODEL_LEFT_PADDING + COMPOSER_MODEL_ICON_WIDTH + COMPOSER_MODEL_PILL_GAP;
  const trailing = COMPOSER_MODEL_PILL_GAP + COMPOSER_MODEL_CHEVRON_WIDTH + COMPOSER_MODEL_SINGLE_RIGHT_PADDING;
  const controls = adjacentButtons * UI_TOUCH_TARGET_MIN + (adjacentButtons + 1) * COMPOSER_COLLAPSED_ROW_GAP;
  const editor = UI_TOUCH_TARGET_MIN * 2;
  const label = width - COMPOSER_COLLAPSED_ROW_INSET * 2 - controls - editor - modelLeading - trailing;
  return label >= UI_TOUCH_TARGET_MIN ? Math.min(label, modelMaxWidth) : 0;
}

export function collapsedFullScreenVisible(width: number, buttons: number): boolean {
  return width - COMPOSER_COLLAPSED_ROW_INSET * 2 - buttons * (UI_TOUCH_TARGET_MIN + COMPOSER_COLLAPSED_ROW_GAP)
    >= UI_TOUCH_TARGET_MIN * 2;
}

export const COMPOSER_TEAM_ICON_WIDTH = 16;
export const COMPOSER_TEAM_PILL_PADDING = 10;
export const COMPOSER_EXPANDED_ROW_GAP = 6;

export enum ComposerTeamPill {
  Hidden,
  Compact,
  Full,
}

const MODEL_LABEL_EXTRA = COMPOSER_MODEL_LEFT_PADDING + COMPOSER_MODEL_ICON_WIDTH + COMPOSER_MODEL_PILL_GAP
  + COMPOSER_MODEL_PILL_GAP + COMPOSER_MODEL_CHEVRON_WIDTH + COMPOSER_MODEL_SINGLE_RIGHT_PADDING;

export function teamPillWidth(mode: ComposerTeamPill, fullText: number, countText: number): number {
  if (mode === ComposerTeamPill.Hidden) return 0;
  const content = mode === ComposerTeamPill.Full ? fullText
    : COMPOSER_TEAM_ICON_WIDTH + (countText > 0 ? COMPOSER_MODEL_PILL_GAP + countText : 0);
  return Math.max(UI_TOUCH_TARGET_MIN, content + COMPOSER_TEAM_PILL_PADDING * 2);
}

export class ComposerCollapsedSpace {
  width: number = 0;
  fontScale: number = 1;
  buttons: number = 0;
  fullScreen: boolean = false;
  model: boolean = false;
  modelText: number = 0;
  modelMax: number = 0;
  team: boolean = false;
  teamText: number = 0;
  teamCount: number = 0;
}

export class ComposerCollapsedLayout {
  team: ComposerTeamPill = ComposerTeamPill.Hidden;
  modelLabel: number = 0;
  fullScreen: boolean = false;
}

export function collapsedComposerLayout(space: ComposerCollapsedSpace): ComposerCollapsedLayout {
  const rest = (team: ComposerTeamPill): number => team === ComposerTeamPill.Hidden ? space.width
    : space.width - COMPOSER_COLLAPSED_ROW_GAP - teamPillWidth(team, space.teamText, space.teamCount);
  const label = (team: ComposerTeamPill, fullScreen: boolean): number => space.model
    ? collapsedModelLabelWidth(rest(team), space.fontScale, space.buttons + Number(fullScreen), space.modelMax) : 0;
  const roomy = (team: ComposerTeamPill, fullScreen: boolean): boolean =>
    collapsedFullScreenVisible(rest(team), space.buttons + Number(space.model) + Number(fullScreen));
  const result = new ComposerCollapsedLayout();
  const use = (team: ComposerTeamPill, fullScreen: boolean): ComposerCollapsedLayout => {
    result.team = team;
    result.fullScreen = fullScreen && roomy(team, true);
    result.modelLabel = label(team, fullScreen);
    return result;
  };
  if (!space.team) return use(ComposerTeamPill.Hidden, space.fullScreen);
  const iconOnly = !space.model || space.fontScale >= COMPOSER_MODEL_ICON_ONLY_FONT_SCALE;
  const wanted = Math.min(Math.max(space.modelText, UI_TOUCH_TARGET_MIN), space.modelMax);
  const fits = (team: ComposerTeamPill, fullScreen: boolean): boolean =>
    iconOnly ? roomy(team, fullScreen) : label(team, fullScreen) >= wanted;
  if (fits(ComposerTeamPill.Full, space.fullScreen)) return use(ComposerTeamPill.Full, space.fullScreen);
  if (fits(ComposerTeamPill.Compact, space.fullScreen)) return use(ComposerTeamPill.Compact, space.fullScreen);
  if (label(ComposerTeamPill.Compact, false) > 0) return use(ComposerTeamPill.Compact, false);
  const free = rest(ComposerTeamPill.Compact) - COMPOSER_COLLAPSED_ROW_INSET * 2 - UI_TOUCH_TARGET_MIN
    - (space.buttons + Number(space.model)) * (UI_TOUCH_TARGET_MIN + COMPOSER_COLLAPSED_ROW_GAP);
  return use(free >= 0 ? ComposerTeamPill.Compact : ComposerTeamPill.Hidden, space.fullScreen);
}

export function expandedTeamPill(width: number, buttons: number, modelText: number, fullText: number,
  countText: number): ComposerTeamPill {
  const free = width - COMPOSER_COLLAPSED_ROW_INSET * 2 - buttons * (UI_TOUCH_TARGET_MIN + COMPOSER_EXPANDED_ROW_GAP)
    - (modelText > 0 ? modelText + MODEL_LABEL_EXTRA : UI_TOUCH_TARGET_MIN) - COMPOSER_EXPANDED_ROW_GAP;
  return free >= teamPillWidth(ComposerTeamPill.Full, fullText, countText) ? ComposerTeamPill.Full : ComposerTeamPill.Compact;
}
