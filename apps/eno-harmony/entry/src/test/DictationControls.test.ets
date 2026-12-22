import { describe, expect, it } from '@ohos/hypium';
import { VoicePhase } from '../main/ets/core/voice/VoiceContract';
import { toggleVoiceRecording, VoiceDraftPreview, VoiceDraftRange, VoiceLiveDraft,
  voiceIsProcessing, voiceIsRecording } from '../main/ets/core/voice/VoicePageRun';

export default function dictationControlsTests(): void {
  describe('DictationControls', (): void => {
    it('starts only from idle or terminal stages and stops from preparation or capture', 0, (): void => {
      const events: string[] = [];
      for (const phase of [VoicePhase.Idle, VoicePhase.Preparing, VoicePhase.Listening, VoicePhase.Stopping,
        VoicePhase.Transcribing, VoicePhase.Refining, VoicePhase.Done, VoicePhase.Error, VoicePhase.Cancelled]) {
        toggleVoiceRecording(phase, (): void => { events.push('start'); }, (): void => { events.push('stop'); });
      }
      expect(events.join(',')).assertEqual('start,stop,stop,start,start,start');
      expect(voiceIsRecording(VoicePhase.Preparing)).assertTrue();
      expect(voiceIsProcessing(VoicePhase.Refining)).assertTrue();
    });

    it('previews only the selected range, then persists it once when the owner retires', 0, (): void => {
      let saved = 'left selected right';
      const previews: string[] = [];
      const commits: string[] = [];
      const draft = new VoiceLiveDraft(new VoiceDraftRange(saved, 5, 13), saved, (): string => saved, (): boolean => true,
        (preview: VoiceDraftPreview | undefined): void => { if (preview) previews.push(preview.text); },
        (text: string): void => { saved = text; commits.push(text); });
      draft.update('early');
      draft.update('raw words');
      expect(saved).assertEqual('left selected right');
      expect(previews.join('|')).assertEqual('left early right|left raw words right');
      draft.finish(true);
      draft.finish(true);
      expect(commits.join('|')).assertEqual('left raw words right');
    });

    it('discards a pending preview when the user replaces the visible text', 0, (): void => {
      let saved = 'original';
      const draft = new VoiceLiveDraft(new VoiceDraftRange(saved, 8, 8), saved, (): string => saved,
        (): boolean => true, (): void => {}, (text: string): void => { saved = text; });
      draft.update('words');
      draft.finish(false);
      saved = 'user edit';
      expect(draft.canWrite()).assertFalse();
      expect(saved).assertEqual('user edit');
    });
  });
}
