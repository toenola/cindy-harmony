import { describe, expect, it } from '@ohos/hypium';
import { VoiceHoldFeedback } from '../main/ets/components/VoiceHoldFeedback';

export default function voiceHoldFeedbackTests(): void {
  describe('VoiceHoldFeedback', (): void => {
    // Tier 1. The existing collapsed voice tests only check release outcomes.
    // A 22vp drag used to leave no feedback, while 44 -> 43vp flipped cancellation back immediately.
    it('moves, fades and grows the overlay from rest through half drag to the threshold', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      const onArm = (): void => {};
      const rest = feedback.update(-10, 0, false, onArm);
      const halfway = feedback.update(22, 0, false, onArm);
      const armed = feedback.update(44, 0, false, onArm);
      const past = feedback.update(90, 0, false, onArm);
      expect(rest.offsetY === 0).assertEqual(true);
      expect(halfway.offsetY).assertEqual(-7);
      expect(halfway.meterOpacity).assertClose(0.91, 0.001);
      expect(halfway.targetScale).assertClose(1.07, 0.001);
      expect(halfway.cancelArmed).assertEqual(false);
      expect(armed.offsetY).assertEqual(-14);
      expect(armed.meterOpacity).assertClose(0.82, 0.001);
      expect(armed.targetScale * armed.armedScale).assertClose(1.277, 0.001);
      expect(past.targetScale).assertEqual(armed.targetScale);
    });

    it('holds cancellation near either threshold and restores it inside both return boundaries', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      const onArm = (): void => {};
      expect(feedback.update(43, 0, false, onArm).cancelArmed).assertEqual(false);
      expect(feedback.update(44, 0, false, onArm).cancelArmed).assertEqual(true);
      expect(feedback.update(43, 0, false, onArm).cancelArmed).assertEqual(true);
      expect(feedback.update(35, 0, false, onArm).cancelArmed).assertEqual(false);
      expect(feedback.update(0, -68, false, onArm).cancelArmed).assertEqual(true);
      expect(feedback.update(0, -60, false, onArm).cancelArmed).assertEqual(true);
      expect(feedback.update(0, -59, false, onArm).cancelArmed).assertEqual(false);
    });

    it('fires one haptic per entry, including reentry and a new hold', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      let pulses = 0;
      const onArm = (): void => { pulses += 1; };
      feedback.update(44, 0, false, onArm);
      feedback.update(47, 0, false, onArm);
      feedback.update(43, 0, false, onArm);
      expect(pulses).assertEqual(1);
      feedback.update(35, 0, false, onArm);
      feedback.update(44, 0, false, onArm);
      expect(pulses).assertEqual(2);
      feedback.reset();
      feedback.update(0, 68, false, onArm);
      expect(pulses).assertEqual(3);
    });

    it('switches state and vibrates once without moving the overlay with reduced motion', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      let pulses = 0;
      const onArm = (): void => { pulses += 1; };
      const halfway = feedback.update(22, 0, true, onArm);
      const armed = feedback.update(44, 0, true, onArm);
      expect(halfway.cancelArmed).assertEqual(false);
      expect(armed.cancelArmed).assertEqual(true);
      expect(armed.animateTarget).assertEqual(false);
      expect(halfway.offsetY === 0 && armed.offsetY === 0).assertEqual(true);
      expect(halfway.meterOpacity === 1 && armed.meterOpacity === 1).assertEqual(true);
      expect(armed.targetScale).assertEqual(1);
      expect(armed.armedScale).assertEqual(1);
      feedback.update(45, 0, true, onArm);
      expect(pulses).assertEqual(1);
    });

    it('ignores nonfinite drag axes while honoring movement on a valid axis', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      let pulses = 0;
      const onArm = (): void => { pulses += 1; };
      const invalid = feedback.update(NaN, Infinity, false, onArm);
      expect(invalid.cancelArmed).assertEqual(false);
      expect(invalid.offsetY === 0 && invalid.meterOpacity === 1).assertEqual(true);
      expect(pulses).assertEqual(0);
      expect(feedback.update(44, NaN, false, onArm).cancelArmed).assertEqual(true);
      expect(pulses).assertEqual(1);
    });
  });
}
