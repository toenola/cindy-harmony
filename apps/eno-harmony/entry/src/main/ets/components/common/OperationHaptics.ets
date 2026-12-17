import { vibrator } from '@kit.SensorServiceKit';

export type OperationFeedback = 'selection' | 'commit' | 'read' | 'archive' | 'success';

export function operationHaptic(kind: OperationFeedback): void {
  const effect = kind === 'selection' || kind === 'read' ? vibrator.HapticFeedback.EFFECT_SOFT :
    kind === 'success' ? vibrator.HapticFeedback.EFFECT_NOTICE_SUCCESS :
    kind === 'archive' ? vibrator.HapticFeedback.EFFECT_HARD : vibrator.HapticFeedback.EFFECT_SHARP;
  try {
    if (!vibrator.isSupportEffectSync(effect)) return;
    const preset: vibrator.VibratePreset = { type: 'preset', effectId: effect, count: 1 };
    void vibrator.startVibration(preset, { usage: 'touch' }).catch((): void => {});
  } catch (_) {}
}
