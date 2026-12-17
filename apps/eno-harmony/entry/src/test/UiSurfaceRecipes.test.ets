import { describe, expect, it } from '@ohos/hypium';
import { glassBackdrop, glassSurfaceShadow, glassSurfaceSheen, sheetSurfaceCorners, statusSurfaceBlur,
  surfaceContentOpacity, surfaceStateLayerOpacity } from '../main/ets/components/common/UiSurfaceModifiers';

export default function uiSurfaceRecipesTests(): void {
  describe('uiSurfaceRecipes', (): void => {
    it('only samples the background when the status surface is not already on the dock', 0, (): void => {
      expect(statusSurfaceBlur('turn', false)).assertEqual(BlurStyle.COMPONENT_REGULAR);
      expect(statusSurfaceBlur('recording', false)).assertEqual(BlurStyle.COMPONENT_REGULAR);
      expect(statusSurfaceBlur('thinking', false)).assertEqual(BlurStyle.COMPONENT_THIN);
      expect(statusSurfaceBlur('recording', true)).assertEqual(BlurStyle.NONE);
      expect(statusSurfaceBlur('thinking', true)).assertEqual(BlurStyle.NONE);
    });

    it('uses one feedback layer and dims only disabled content', 0, (): void => {
      expect(surfaceStateLayerOpacity(true, false, false)).assertEqual(0);
      expect(surfaceStateLayerOpacity(true, false, true)).assertEqual(0.08);
      expect(surfaceStateLayerOpacity(true, true, true)).assertEqual(0.10);
      expect(surfaceStateLayerOpacity(false, true, true)).assertEqual(0);
      expect(surfaceContentOpacity(true)).assertEqual(1);
      expect(surfaceContentOpacity(false)).assertEqual(0.38);
    });

    it('keeps the approved backdrop sampling and the flush bottom edge', 0, (): void => {
      const sheet = glassBackdrop(true);
      const chip = glassBackdrop(false);
      expect(sheet.radius).assertEqual(30);
      expect(sheet.saturation).assertEqual(1.6);
      expect(sheet.color !== undefined).assertTrue();
      expect(chip.radius).assertEqual(sheet.radius);
      expect(chip.saturation).assertEqual(sheet.saturation);
      expect(chip.color === undefined).assertTrue();
      const corners = sheetSurfaceCorners();
      expect(corners.topLeft).assertEqual(32);
      expect(corners.topRight).assertEqual(32);
      expect(corners.bottomLeft).assertEqual(0);
      expect(corners.bottomRight).assertEqual(0);
    });

    it('preserves the individual sheen falloffs and matches shadow geometry across layers', 0, (): void => {
      expect(glassSurfaceSheen(false).colors[1][1]).assertEqual(0.45);
      expect(glassSurfaceSheen(true).colors[1][1]).assertEqual(0.6);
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
