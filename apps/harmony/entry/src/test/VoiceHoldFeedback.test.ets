import { describe, expect, it } from '@ohos/hypium';
import { VoiceHoldFeedback, VoiceTargetBounds, voiceHoldRowLeft, voiceTargetScale } from '../main/ets/components/VoiceHoldFeedback';

export default function voiceHoldFeedbackTests(): void {
  describe('VoiceHoldFeedback', (): void => {
    // Unit: the rendered row uses this window-to-content conversion. Centering on the
    // whole display used to misplace an identical touch in the right or middle pane.
    it('centers_the_pill_at_touch_and_clamps_the_entire_row_inside_each_pane', 0, (): void => {
      for (const origin of [12, 412, 812]) {
        expect(voiceHoldRowLeft(origin + 220, origin, 440, 4)).assertEqual(74);
        expect(voiceHoldRowLeft(origin + 10, origin, 440, 4)).assertEqual(4);
        expect(voiceHoldRowLeft(origin + 435, origin, 440, 4)).assertEqual(144);
        expect(voiceHoldRowLeft(origin + 40, origin, 240, 4)).assertEqual(4);
      }
    });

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
      const moved: VoiceTargetBounds = { left: 400, top: 90, width: 32, height: 32 };
      feedback.sendBounds = moved;
      expect(feedback.update(275, 100, enter)).assertEqual('insert');
      expect(feedback.update(390, 100, enter)).assertEqual('send');
      expect(feedback.update(384, 100, enter)).assertEqual('send');
      expect(feedback.update(383, 100, enter)).assertEqual('insert');
      feedback.reset();
      expect(feedback.targetAt(260, 90)).assertEqual('insert');
    });

    it('keeps the armed circle at its resting size with reduced motion', 0, (): void => {
      expect(voiceTargetScale(true, true)).assertEqual(1);
      expect(voiceTargetScale(true, false) > voiceTargetScale(false, false)).assertTrue();
    });
  });
}
