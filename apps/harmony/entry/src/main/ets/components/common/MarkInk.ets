import { common } from '@kit.AbilityKit';
import { drawing } from '@kit.ArkGraphics2D';

export function markInkFilter(context: common.Context | undefined, color: Resource): drawing.ColorFilter {
  const value = context?.resourceManager.getColorSync(color.id) ?? 0;
  return drawing.ColorFilter.createBlendModeColorFilter({
    alpha: (value >>> 24) & 255, red: (value >>> 16) & 255, green: (value >>> 8) & 255, blue: value & 255,
  }, drawing.BlendMode.SRC_IN);
}
