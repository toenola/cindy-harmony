import { VoicePhase } from '../main/ets/core/voice/VoiceContract';
import { describe, expect, it } from '@ohos/hypium';
import { applyVoiceRecordingAction, VoiceHoldFeedback, voiceComposerPresentation, VoicePressClick, voicePointerExpired } from '../main/ets/components/VoiceHoldFeedback';

export default function voiceHoldFeedbackTests(): void {
  describe('VoiceHoldFeedback', (): void => {
    it('releases to insert below the upward threshold and keeps a tap recording', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      feedback.begin(400);
      expect(feedback.release(357, true)).assertEqual('insert');
      expect(feedback.release(400, false)).assertEqual('continue');
    });

    it('cancels at 44vp and pulses only on transitions in both directions', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      let pulses = 0;
      const pulse = (): void => { pulses++; };
      feedback.begin(400);
      expect(feedback.update(356, pulse)).assertTrue();
      expect(feedback.release(350, true)).assertEqual('cancel');
      expect(feedback.update(357, pulse)).assertFalse();
      expect(feedback.release(390, true)).assertEqual('insert');
      expect(pulses).assertEqual(2);
    });

    it('uses the final touch position without an extra pulse on release', 0, (): void => {
      const feedback = new VoiceHoldFeedback();
      let pulses = 0;
      const pulse = (): void => { pulses++; };
      feedback.begin(400);
      expect(feedback.release(356, true)).assertEqual('cancel');
      expect(pulses).assertEqual(0);
      feedback.update(356, pulse);
      expect(feedback.release(357, true)).assertEqual('insert');
      expect(pulses).assertEqual(1);
    });

    it('expires orphaned pointers only after the hold interval in a terminal phase', 0, (): void => {
      for (const phase of [VoicePhase.Idle, VoicePhase.Done, VoicePhase.Error, VoicePhase.Cancelled]) {
        expect(voicePointerExpired(phase, 319)).assertFalse();
        expect(voicePointerExpired(phase, 320)).assertTrue();
      }
      for (const phase of [VoicePhase.Preparing, VoicePhase.Listening, VoicePhase.Stopping,
        VoicePhase.Transcribing, VoicePhase.Refining]) {
        expect(voicePointerExpired(phase, 1000)).assertFalse();
      }
    });

    it('consumes the click from an expired hold while preserving keyboard activation and fresh taps', 0, (): void => {
      const click = new VoicePressClick();
      click.handlePress();
      expect(voicePointerExpired(VoicePhase.Error, 1000)).assertTrue();
      expect(click.consume(false)).assertFalse();
      expect(click.consume(true)).assertTrue();
      expect(click.consume(true)).assertFalse();
      click.handlePress();
      click.begin();
      expect(click.consume(true)).assertFalse();
    });

    it('keeps the editor available during refinement in both layouts', 0, (): void => {
      expect(voiceComposerPresentation(true, VoicePhase.Refining, false)).assertEqual('refiningHint');
      expect(voiceComposerPresentation(true, VoicePhase.Refining, true)).assertEqual('refiningHint');
      expect(voiceComposerPresentation(true, VoicePhase.Done, true)).assertEqual('editor');
    });

    it('replaces only the toolbar in full-screen recording and uses the capsule elsewhere', 0, (): void => {
      for (const phase of [VoicePhase.Preparing, VoicePhase.Listening, VoicePhase.Stopping, VoicePhase.Transcribing]) {
        expect(voiceComposerPresentation(true, phase, true)).assertEqual('recordingToolbar');
        expect(voiceComposerPresentation(true, phase, false)).assertEqual('recordingCapsule');
      }
      expect(voiceComposerPresentation(false, VoicePhase.Listening, true)).assertEqual('editor');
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
