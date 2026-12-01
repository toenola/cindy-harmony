import { curves } from '@kit.ArkUI';
import { VoicePhase } from '../core/voice/VoiceContract';
import { VoiceHoldDrag } from './VoiceHoldFeedback';
import { UI_FONT_CAPTION, UI_FONT_SECONDARY, UI_RADIUS_CARD, UI_RADIUS_PILL } from './UiKit';

const CANCEL_TARGET_SPRING = curves.springMotion(0.22, 0.72);

export function voiceRecordingClock(elapsedMs: number): string {
  const seconds = Math.max(0, Math.floor(elapsedMs / 1000));
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
}

@Component
export struct VoiceRecordingWave {
  @Prop level: number = 0;
  @Prop tint: ResourceColor = $r('app.color.danger');
  @Prop compact: boolean = false;
  private readonly bars: number[] = [0.45, 0.75, 0.55, 1, 0.65, 0.85, 0.5];

  build() {
    Row({ space: this.compact ? 2 : 4 }) {
      ForEach(this.bars, (factor: number) => {
        Row()
          .width(this.compact ? 2 : 3)
          .height((this.compact ? 2 : 4) + factor * (this.compact ? 5 : 14)
            * Math.min(1, Math.max(0, this.level)))
          .borderRadius(2)
          .backgroundColor(this.tint)
      }, (factor: number): string => String(factor))
    }
    .height(this.compact ? 7 : 18)
    .accessibilityLevel('no-hide-descendants')
  }
}

@Component
export struct VoiceHoldOverlay {
  @Prop elapsedMs: number = 0;
  @Prop level: number = 0;
  @Prop drag: VoiceHoldDrag | undefined = undefined;

  build() {
    Column({ space: 8 }) {
      Row() {
        Row() {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(16)
            .fontColor([this.drag?.cancelArmed ? $r('app.color.chat_cta_text') : $r('app.color.text_primary')])
        }
        .width(32)
        .height(32)
        .justifyContent(FlexAlign.Center)
        .borderRadius(UI_RADIUS_PILL)
        .backgroundColor(this.drag?.cancelArmed ? $r('app.color.danger') : $r('app.color.bg_chip'))
        .scale({ x: this.drag?.armedScale ?? 1, y: this.drag?.armedScale ?? 1 })
        .animation(this.drag?.animateTarget ? { curve: CANCEL_TARGET_SPRING } : { duration: 0 })
      }
      .scale({ x: this.drag?.targetScale ?? 1, y: this.drag?.targetScale ?? 1 })
      .accessibilityLevel('no-hide-descendants')

      Row({ space: 8 }) {
        VoiceRecordingWave({ level: this.level,
          tint: this.drag?.cancelArmed ? $r('app.color.text_secondary') : $r('app.color.danger') })
        Text(voiceRecordingClock(this.elapsedMs))
          .fontSize(UI_FONT_SECONDARY)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
      }
      .opacity(this.drag?.meterOpacity ?? 1)

      Text(this.drag?.cancelArmed ? $r('app.string.voice_ui_release_cancel') : $r('app.string.voice_ui_hold_hint'))
        .fontSize(UI_FONT_SECONDARY)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)
    }
    .width('90%')
    .constraintSize({ maxWidth: 248 })
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK,
      { colorMode: ThemeColorMode.SYSTEM, adaptiveColor: AdaptiveColor.DEFAULT })
    .backgroundColor($r('app.color.composer_glass_surface'))
    .border({ width: '1px', color: $r('app.color.composer_hairline') })
    .borderRadius(UI_RADIUS_CARD)
    .translate({ y: -44 + (this.drag?.offsetY ?? 0) })
  }
}

@Component
export struct VoiceRecordingPill {
  @Prop phase: VoicePhase = VoicePhase.Idle;
  @Prop elapsedMs: number = 0;
  @Prop level: number = 0;
  @Prop cancelArmed: boolean = false;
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
    .borderRadius(UI_RADIUS_PILL)
    .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR,
      { colorMode: ThemeColorMode.SYSTEM, adaptiveColor: AdaptiveColor.DEFAULT })
    .backgroundColor($r('app.color.composer_dock_capsule'))
  }
}
