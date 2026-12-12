import { describe, expect, it } from '@ohos/hypium';
import { ReplySegment } from '../main/ets/core/voice-call/ReplyReadAloud';
import { remoteVoiceExitIntent } from '../main/ets/core/voice-call/VoiceExitIntent';
import { VoiceAudioOwner } from '../main/ets/core/voice-call/VoiceAudioOwner';

export default function voiceCallTests(): void {
  describe('VoiceCall', () => {
    it('reply_waits_for_last_chunk_and_preserves_pcm', 0, () => {
      const segment = new ReplySegment();
      expect(segment.append(0, new Uint8Array([1, 2]), false) === undefined).assertTrue();
      expect(segment.append(1, new Uint8Array([3, 4]), true)?.join(',')).assertEqual('1,2,3,4');
    });
    it('reply_rejects_missing_frame_and_half_sample', 0, () => {
      let count = 0;
      try { new ReplySegment().append(1, new Uint8Array([1, 2]), true); } catch (_) { count++; }
      try { new ReplySegment().append(0, new Uint8Array([1]), true); } catch (_) { count++; }
      expect(count).assertEqual(2);
    });
    it('stale_owner_cannot_release_current_recording', 0, () => {
      const a = new ReplySegment(), b = new ReplySegment();
      expect(VoiceAudioOwner.acquire(a)).assertTrue();
      VoiceAudioOwner.release(b);
      expect(VoiceAudioOwner.acquire(b)).assertFalse();
      VoiceAudioOwner.release(a);
    });
    it('voice_exit_requires_standalone_phrase', 0, () => {
      expect(remoteVoiceExitIntent('挂断。')).assertEqual('command');
      expect(remoteVoiceExitIntent('Good bye!')).assertEqual('farewell');
      expect(remoteVoiceExitIntent('先别挂断') === null).assertTrue();
    });
  });
}
