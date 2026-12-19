import { describe, expect, it } from '@ohos/hypium';
import { glassBlurStyle, glassSurfaceShadow, sheetSurfaceCorners,
  surfaceContentOpacity, surfaceStateLayerOpacity } from '../main/ets/components/common/UiSurfaceModifiers';
import { GlassLevel } from '../main/ets/components/common/UiSurfaceTokens';

export default function uiSurfaceRecipesTests(): void {
  describe('uiSurfaceRecipes', (): void => {
    it('maps the five grades to ArkUI and clears sampling when a surface has no grade', 0, (): void => {
      expect(glassBlurStyle(GlassLevel.UltraThin)).assertEqual(BlurStyle.COMPONENT_ULTRA_THIN);
      expect(glassBlurStyle(GlassLevel.Thin)).assertEqual(BlurStyle.COMPONENT_THIN);
      expect(glassBlurStyle(GlassLevel.Regular)).assertEqual(BlurStyle.COMPONENT_REGULAR);
      expect(glassBlurStyle(GlassLevel.Thick)).assertEqual(BlurStyle.COMPONENT_THICK);
      expect(glassBlurStyle(GlassLevel.UltraThick)).assertEqual(BlurStyle.COMPONENT_ULTRA_THICK);
      expect(glassBlurStyle()).assertEqual(BlurStyle.NONE);
    });

    it('uses one feedback layer and dims only disabled content', 0, (): void => {
      expect(surfaceStateLayerOpacity(true, false, false)).assertEqual(0);
      expect(surfaceStateLayerOpacity(true, false, true)).assertEqual(0.08);
      expect(surfaceStateLayerOpacity(true, true, true)).assertEqual(0.10);
      expect(surfaceStateLayerOpacity(false, true, true)).assertEqual(0);
      expect(surfaceContentOpacity(true)).assertEqual(1);
      expect(surfaceContentOpacity(false)).assertEqual(0.38);
    });

    it('keeps the sheet bottom edge flush', 0, (): void => {
      const corners = sheetSurfaceCorners();
      expect(corners.topLeft).assertEqual(32);
      expect(corners.topRight).assertEqual(32);
      expect(corners.bottomLeft).assertEqual(0);
      expect(corners.bottomRight).assertEqual(0);
    });

    it('matches shadow geometry across layers', 0, (): void => {
      const sheet = glassSurfaceShadow(false);
      const chip = glassSurfaceShadow(true);
      expect(sheet.radius).assertEqual(24);
      expect(sheet.offsetX).assertEqual(0);
      expect(sheet.offsetY).assertEqual(6);
      expect(chip.radius).assertEqual(sheet.radius);
      expect(chip.offsetY).assertEqual(sheet.offsetY);
    });
  });
}
