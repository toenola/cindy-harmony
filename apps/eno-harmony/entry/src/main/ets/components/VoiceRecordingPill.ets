import { glassTint, StatusSurface } from './common/UiSurfaceModifiers';
import { VoicePhase } from '../core/voice/VoiceContract';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_CAPTION } from './UiKit';
import { SHEET_GLASS_LEVEL } from './common/UiSurfaceTokens';

export function voiceRecordingClock(elapsedMs: number): string {
  const seconds = Math.max(0, Math.floor(elapsedMs / 1000));
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
}

@Component
export struct VoiceRecordingPill {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop phase: VoicePhase = VoicePhase.Idle;
  @Prop elapsedMs: number = 0;
  @Prop level: number = 0;
  @Prop cancelArmed: boolean = false;
  @Prop onSheet: boolean = false;
  private readonly bars: number[] = [0.55, 0.8, 1, 0.75, 0.45];

  private label(): ResourceStr {
    if (this.cancelArmed) return $r('app.string.voice_ui_release_cancel');
    if (this.phase === VoicePhase.Preparing) return $r('app.string.voice_ui_preparing');
    if (this.phase === VoicePhase.Refining) return $r('app.string.voice_ui_refining');
    if (this.phase === VoicePhase.Stopping || this.phase === VoicePhase.Transcribing) {
      return $r('app.string.voice_ui_transcribing');
    }
    return voiceRecordingClock(this.elapsedMs);
  }

  build() {
    Row({ space: 7 }) {
      if (this.phase === VoicePhase.Listening) {
        Row({ space: 2 }) {
          ForEach(this.bars, (factor: number) => {
            Row()
              .width(2)
              .height(3 + 12 * factor * Math.min(1, Math.max(0, this.level)))
              .borderRadius(1)
              .backgroundColor($r('app.color.danger'))
          }, (factor: number): string => String(factor))
        }
        .height(18)
        .accessibilityLevel('no')
      } else {
        LoadingProgress().width(14).height(14)
          .color($r('app.color.text_secondary')).accessibilityLevel('no')
      }
      Text(this.label()).fontSize(UI_FONT_CAPTION).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor(this.cancelArmed ? $r('app.color.danger') : $r('app.color.text_primary'))
    }
    .height(36)
    .padding({ left: 9, right: 9 })
    .attributeModifier(new StatusSurface('voiceRecording', this.onSheet ? glassTint(SHEET_GLASS_LEVEL, this.glassColorMode) : undefined))
  }
}
