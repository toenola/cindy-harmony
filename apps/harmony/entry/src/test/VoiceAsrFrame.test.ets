import { describe, expect, it } from '@ohos/hypium'
import { encodeVolcengineAudioOnlyRequest } from '../main/ets/core/voice/portable/HostedAsrAdapters'

export default function voiceAsrFrameTests(): void {
  describe('VoiceAsrFrame', (): void => {
    // Tier 1. Mobile final-frame fixture. An empty final packet has no gzip body.
    it('encodes a negative final sequence in network order', 0, async (): Promise<void> => {
      const frame = await encodeVolcengineAudioOnlyRequest(new Uint8Array(0), -2)
      expect(frame.join(',')).assertEqual('17,35,0,0,255,255,255,254,0,0,0,0')
    })
  })
}
