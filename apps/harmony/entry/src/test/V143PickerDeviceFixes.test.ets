import { describe, expect, it } from '@ohos/hypium';
import { paneSheetTallExtent } from '../main/ets/components/common/PaneSheetExtent';
import { modelRowEffortConfigurable, modelRowMemoryAgent, modelRowOffersSpeed, rememberedRowEffort,
  rememberedRowSpeed } from '../main/ets/core/model-routing/ComposerPillChoices';

export default function v143PickerDeviceFixesTests() {
  describe('v143PickerDeviceFixes', () => {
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
