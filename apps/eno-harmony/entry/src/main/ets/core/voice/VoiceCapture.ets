import { abilityAccessCtrl, common } from '@kit.AbilityKit'
import { audio } from '@kit.AudioKit'
import { VoicePermission } from './VoiceContract'

export class VoiceMicrophonePermission implements VoicePermission {
  private context: common.UIAbilityContext
  constructor(context: common.UIAbilityContext) { this.context = context }
  async request(): Promise<boolean> {
    const response = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(this.context,
      ['ohos.permission.MICROPHONE'])
    return response.authResults.length === 1 && response.authResults[0] === 0
  }
}

export class VoiceCapture {
  private device?: audio.AudioCapturer
  private started: boolean = false
  private closed: boolean = false

  async start(onFrame: (pcm: ArrayBuffer) => void, interrupted?: () => void): Promise<void> {
    const options: audio.AudioCapturerOptions = {
      streamInfo: {
        samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
      },
      capturerInfo: { source: interrupted ? audio.SourceType.SOURCE_TYPE_VOICE_COMMUNICATION : audio.SourceType.SOURCE_TYPE_MIC, capturerFlags: 0 }
    }
    const device = await audio.createAudioCapturer(options)
    if (this.closed) {
      await device.release()
      throw new Error('cancelled')
    }
    this.device = device
    if (interrupted) device.on('audioInterrupt', (event: audio.InterruptEvent): void => {
      if (event.hintType === audio.InterruptHint.INTERRUPT_HINT_PAUSE ||
        event.hintType === audio.InterruptHint.INTERRUPT_HINT_STOP) interrupted()
    })
    device.on('stateChange', (state: audio.AudioState) => { if (state === audio.AudioState.STATE_RELEASED) this.closed = true })
    try {
      const actual = await device.getStreamInfo()
      if (this.closed || actual.samplingRate !== options.streamInfo.samplingRate ||
        actual.channels !== options.streamInfo.channels || actual.sampleFormat !== options.streamInfo.sampleFormat ||
        actual.encodingType !== options.streamInfo.encodingType) throw new Error('capture')
      device.on('readData', (pcm: ArrayBuffer) => {
        if (!this.closed) onFrame(pcm.slice(0))
      })
      await device.start()
      if (this.closed) throw new Error('cancelled')
      this.started = true
    } catch (error) {
      await this.close()
      throw new Error('capture')
    }
  }

  async close(): Promise<void> {
    this.closed = true
    const device = this.device
    this.device = undefined
    if (!device) return
    try {
      if (this.started) await device.stop()
    } finally {
      try { await device.release() } finally { device.off('readData'); device.off('stateChange') }
    }
  }
}
