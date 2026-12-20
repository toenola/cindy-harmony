import { describe, expect, it } from '@ohos/hypium';
import { applyVoiceRecordingAction, VoiceHoldFeedback } from '../main/ets/components/VoiceHoldFeedback';

export default function voiceHoldFeedbackTests(): void {
  describe('VoiceHoldFeedback', (): void => {
    it('releases to insert below the upward threshold and keeps a tap recording', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      feedback.begin(400);
      expect(feedback.release(357, true, (): void => {})).assertEqual('insert');
      expect(feedback.release(400, false, (): void => {})).assertEqual('continue');
    });

    it('cancels at 44vp and pulses only on transitions in both directions', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      let pulses = 0;
      const pulse = (): void => { pulses++; };
      feedback.begin(400);
      expect(feedback.update(356, pulse)).assertTrue();
      expect(feedback.release(350, true, pulse)).assertEqual('cancel');
      expect(feedback.update(357, pulse)).assertFalse();
      expect(feedback.release(390, true, pulse)).assertEqual('insert');
      expect(pulses).assertEqual(2);
    });

    it('routes hands-free completion and sending separately and permits cancellation while preparing', 0, (): void => {
      const actions: string[] = [];
      const stop = (send: boolean): void => { actions.push(send ? 'send' : 'insert'); };
      const cancel = (): void => { actions.push('cancel'); };
      applyVoiceRecordingAction('finish', false, stop, cancel);
      applyVoiceRecordingAction('send', false, stop, cancel);
      applyVoiceRecordingAction('finish', true, stop, cancel);
      applyVoiceRecordingAction('send', true, stop, cancel);
      applyVoiceRecordingAction('cancel', false, stop, cancel);
      expect(actions.join(',')).assertEqual('insert,send,cancel');
    });
  });
}
