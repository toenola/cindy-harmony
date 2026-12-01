interface VoiceActivity {
  voiced: boolean
  rms: number
}
export class AdaptiveVoicedDetector {
  observe(chunk: ArrayBuffer): VoiceActivity
}
