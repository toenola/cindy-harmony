import { describe, expect, it } from '@ohos/hypium';
import { glassSurfaceShadow, sheetSurfaceCorners,
  surfaceContentOpacity, surfaceStateLayerOpacity } from '../main/ets/components/common/UiSurfaceModifiers';
import { glassBlurRadius, GlassLevel } from '../main/ets/components/common/UiSurfaceTokens';

export default function uiSurfaceRecipesTests(): void {
  describe('uiSurfaceRecipes', (): void => {
    it('blurs more as the glass grade rises', 0, (): void => {
      expect(glassBlurRadius(GlassLevel.UltraThin)).assertEqual(4);
      expect(glassBlurRadius(GlassLevel.Thin)).assertEqual(8);
      expect(glassBlurRadius(GlassLevel.Regular)).assertEqual(12);
      expect(glassBlurRadius(GlassLevel.Thick)).assertEqual(16);
      expect(glassBlurRadius(GlassLevel.UltraThick)).assertEqual(20);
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
