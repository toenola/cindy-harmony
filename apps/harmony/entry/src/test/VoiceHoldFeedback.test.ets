import { describe, expect, it } from '@ohos/hypium';
import { VoiceHoldFeedback, VoiceTargetBounds, voiceTargetScale } from '../main/ets/components/VoiceHoldFeedback';

export default function voiceHoldFeedbackTests(): void {
  describe('VoiceHoldFeedback', (): void => {
    // Tier 1. Previous distance tests could cancel between targets and missed edge jitter.
    it('uses measured bounds, padding, and a wider exit boundary for each target', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      const left: VoiceTargetBounds = { left: 60, top: 90, width: 32, height: 32 };
      const right: VoiceTargetBounds = { left: 260, top: 90, width: 32, height: 32 };
      feedback.cancelBounds = left;
      feedback.sendBounds = right;
      let pulses = 0;
      const enter = (): void => { pulses++; };
      expect(feedback.update(50, 79, enter)).assertEqual('insert');
      expect(feedback.update(50, 80, enter)).assertEqual('cancel');
      expect(feedback.update(44, 74, enter)).assertEqual('cancel');
      expect(feedback.update(43, 74, enter)).assertEqual('insert');
      expect(feedback.update(51, 81, enter)).assertEqual('cancel');
      expect(feedback.update(302, 132, enter)).assertEqual('send');
      expect(feedback.update(307, 137, enter)).assertEqual('send');
      expect(feedback.targetAt(309, 137)).assertEqual('insert');
      expect(pulses).assertEqual(3);
      feedback.reset();
      expect(feedback.targetAt(260, 90)).assertEqual('insert');
    });

    it('keeps the armed circle at its resting size with reduced motion', 0, (): void => {
      expect(voiceTargetScale(true, true)).assertEqual(1);
      expect(voiceTargetScale(true, false) > voiceTargetScale(false, false)).assertTrue();
    });
  });
}
