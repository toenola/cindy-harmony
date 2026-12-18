import { UI_TOUCH_TARGET_MIN } from './UiKit';

export const COMPOSER_COLLAPSED_ROW_GAP = 4;
export const COMPOSER_COLLAPSED_ROW_INSET = 10;
export const COMPOSER_MODEL_ICON_WIDTH = 16;
export const COMPOSER_MODEL_CHEVRON_WIDTH = 11;
export const COMPOSER_MODEL_PILL_GAP = 4;
export const COMPOSER_MODEL_LEFT_PADDING = 12;
export const COMPOSER_MODEL_SPLIT_RIGHT_PADDING = 8;
export const COMPOSER_EFFORT_LEFT_PADDING = 8;
export const COMPOSER_EFFORT_RIGHT_PADDING = 10;
export const COMPOSER_MODEL_SINGLE_RIGHT_PADDING = 10;
export const COMPOSER_MODEL_DIVIDER_WIDTH = 1;
export const COMPOSER_MODEL_ICON_ONLY_FONT_SCALE = 1.3;

export function collapsedModelLabelWidth(width: number, fontScale: number, adjacentButtons: number,
  split: boolean, effortMaxWidth: number, modelMaxWidth: number): number {
  if (fontScale >= COMPOSER_MODEL_ICON_ONLY_FONT_SCALE) return 0;
  const modelLeading = COMPOSER_MODEL_LEFT_PADDING + COMPOSER_MODEL_ICON_WIDTH + COMPOSER_MODEL_PILL_GAP;
  const trailing = split ? COMPOSER_MODEL_SPLIT_RIGHT_PADDING + COMPOSER_MODEL_DIVIDER_WIDTH + COMPOSER_EFFORT_LEFT_PADDING
    + effortMaxWidth + COMPOSER_MODEL_PILL_GAP + COMPOSER_MODEL_CHEVRON_WIDTH + COMPOSER_EFFORT_RIGHT_PADDING
    : COMPOSER_MODEL_PILL_GAP + COMPOSER_MODEL_CHEVRON_WIDTH + COMPOSER_MODEL_SINGLE_RIGHT_PADDING;
  const controls = adjacentButtons * UI_TOUCH_TARGET_MIN + (adjacentButtons + 1) * COMPOSER_COLLAPSED_ROW_GAP;
  const editor = UI_TOUCH_TARGET_MIN * 2;
  const label = width - COMPOSER_COLLAPSED_ROW_INSET * 2 - controls - editor - modelLeading - trailing;
  return label >= UI_TOUCH_TARGET_MIN ? Math.min(label, modelMaxWidth) : 0;
}

export function collapsedFullScreenVisible(width: number, buttons: number): boolean {
  return width - COMPOSER_COLLAPSED_ROW_INSET * 2 - buttons * (UI_TOUCH_TARGET_MIN + COMPOSER_COLLAPSED_ROW_GAP)
    >= UI_TOUCH_TARGET_MIN * 2;
}
