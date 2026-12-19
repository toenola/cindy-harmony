import { describe, expect, it } from '@ohos/hypium';
import { paneSheetTallExtent, paneSheetScrimScale } from '../main/ets/components/common/PaneSheetExtent';
import { collapsedModelLabelWidth } from '../main/ets/components/ComposerModelPillLayout';
import { modelRowEffortConfigurable, modelRowMemoryAgent, modelRowOffersSpeed, rememberedRowEffort,
  rememberedRowSpeed } from '../main/ets/core/model-routing/ComposerPillChoices';

export default function v143PickerDeviceFixesTests() {
  describe('v143PickerDeviceFixes', () => {
    it('limits the model name to the space left beside the input and adjacent buttons', 0, () => {
      expect(collapsedModelLabelWidth(514, 1, 3, 176)).assertEqual(176);
      expect(collapsedModelLabelWidth(514, 1, 4, 176)).assertEqual(153);
      expect(collapsedModelLabelWidth(400, 1, 3, 176)).assertEqual(87);
    });

    it('uses the icon alone under one touch target of space or at large font scale', 0, () => {
      expect(collapsedModelLabelWidth(400, 1, 4, 176)).assertEqual(0);
      expect(collapsedModelLabelWidth(514, 1.3, 3, 229)).assertEqual(0);
    });

    it('extends the scrim across the same measured keyboard gap as the sheet', 0, () => {
      expect(400 * paneSheetScrimScale(400, 25)).assertEqual(425);
      expect(paneSheetScrimScale(400, 0)).assertEqual(1);
      expect(paneSheetScrimScale(0, 25)).assertEqual(1);
    });

    it('rowEffortPickedThisVisitWinsOverSavedRemotePreference', 0, () => {
      expect(rememberedRowEffort('high', 'low')).assertEqual('high');
      expect(rememberedRowEffort(undefined, 'low')).assertEqual('low');
      expect(rememberedRowEffort(undefined, '')).assertEqual('');
    });

    it('rowSpeedPickedThisVisitWinsOverSavedRemotePreference', 0, () => {
      const turnedOff = rememberedRowSpeed(false, 'ultrafast', 'fast');
      expect(turnedOff.enabled).assertFalse();
      expect(turnedOff.tier).assertEqual('');
      const saved = rememberedRowSpeed(undefined, undefined, 'ultrafast');
      expect(saved.enabled).assertTrue();
      expect(saved.tier).assertEqual('ultrafast');
      const fast = rememberedRowSpeed(true, undefined, 'standard');
      expect(fast.enabled).assertTrue();
      expect(fast.tier).assertEqual('');
      expect(rememberedRowSpeed(undefined, undefined, 'standard').enabled).assertFalse();
    });

    it('otherHarnessRowsKeepTheirOwnEffortMemory', 0, () => {
      expect(modelRowMemoryAgent('codex', 'claude-code')).assertEqual('codex');
      expect(modelRowMemoryAgent('', 'claude-code')).assertEqual('claude-code');
      expect(modelRowEffortConfigurable('codex', 'claude-code', true)).assertTrue();
      expect(modelRowEffortConfigurable('pi', 'claude-code', false)).assertFalse();
      expect(modelRowEffortConfigurable('', 'claude-code', false)).assertTrue();
      expect(modelRowOffersSpeed('codex', 'claude-code')).assertFalse();
      expect(modelRowOffersSpeed('codex', 'codex')).assertTrue();
    });

    it('pickerSheetFitsShortListsAndCapsAtTallDetent', 0, () => {
      expect(paneSheetTallExtent(1000, 300, 40)).assertEqual('34%');
      expect(paneSheetTallExtent(1000, 900, 40)).assertEqual('78%');
      expect(paneSheetTallExtent(0, 300, 40)).assertEqual('78%');
      expect(paneSheetTallExtent(1000, 0, 40)).assertEqual('78%');
    });
  });
}
