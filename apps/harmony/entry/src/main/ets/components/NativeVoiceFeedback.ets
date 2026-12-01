import { common } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { media } from '@kit.MediaKit';
import { vibrator } from '@kit.SensorServiceKit';
import { VoiceFeedbackPort } from './VoiceFeedbackTiming';

const CUE_FILE = 'voice_end_cue.wav';

export class NativeVoiceFeedback implements VoiceFeedbackPort {
  private context: common.Context;
  private generation: number = 0;
  private releaseCue?: () => void;

  constructor(context: common.Context) { this.context = context; }

  invalidate(): void {
    this.generation += 1;
    this.releaseCue?.();
  }

  captureStarted(): void {
    this.invalidate();
    this.vibrate(vibrator.HapticFeedback.EFFECT_SOFT);
  }

  targetEntered(): void {
    this.vibrate(vibrator.HapticFeedback.EFFECT_SHARP);
  }

  private vibrate(effect: vibrator.HapticFeedback): void {
    try {
      if (!vibrator.isSupportEffectSync(effect)) return;
      const preset: vibrator.VibratePreset = { type: 'preset', effectId: effect, count: 1 };
      const attributes: vibrator.VibrateAttribute = { usage: 'touch' };
      void vibrator.startVibration(preset, attributes).catch((): void => {});
    } catch (_) {}
  }

  captureStopped(): void {
    this.invalidate();
    void this.playEndCue(this.generation).catch((): void => {});
  }

  private async playEndCue(generation: number): Promise<void> {
    const volume = audio.getAudioManager().getVolumeManager()
      .getVolumeGroupManagerSync(audio.DEFAULT_VOLUME_GROUP_ID);
    if (volume.getRingerModeSync() !== audio.AudioRingMode.RINGER_MODE_NORMAL) return;
    const renderer: audio.AudioRendererInfo = { usage: audio.StreamUsage.STREAM_USAGE_MUSIC, rendererFlags: 0 };
    const pool = await media.createSoundPool(1, renderer);
    if (generation !== this.generation) {
      await pool.release();
      return;
    }
    let released = false;
    let fileOpen = false;
    let timer = 0;
    const release = (): void => {
      if (released) return;
      released = true;
      this.releaseCue = undefined;
      clearTimeout(timer);
      void pool.release().catch((): void => {});
      if (fileOpen) {
        try { this.context.resourceManager.closeRawFdSync(CUE_FILE); } catch (_) {}
        fileOpen = false;
      }
    };
    this.releaseCue = release;
    timer = setTimeout(release, 3000);
    try {
      pool.on('playFinished', release);
      pool.on('loadComplete', (soundId: number): void => {
        if (released || generation !== this.generation) { release(); return; }
        void pool.play(soundId).catch(release);
      });
      const file = this.context.resourceManager.getRawFdSync(CUE_FILE);
      fileOpen = true;
      await pool.load(file.fd, file.offset, file.length);
    } catch (_) {
      release();
    }
  }
}
