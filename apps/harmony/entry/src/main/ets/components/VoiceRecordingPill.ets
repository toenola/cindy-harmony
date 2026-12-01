import { VoicePhase } from '../core/voice/VoiceContract';
import { VoiceHoldTarget, VoiceTargetBounds, VOICE_HOLD_MAX_WIDTH, voiceTargetScale } from './VoiceHoldFeedback';
import { UI_FONT_CAPTION, UI_FONT_SECONDARY, UI_RADIUS_PILL } from './UiKit';

export function voiceRecordingClock(elapsedMs: number): string {
  const seconds = Math.max(0, Math.floor(elapsedMs / 1000));
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
}

@Component
export struct VoiceRecordingWave {
  @Prop level: number = 0;
  @Prop tint: ResourceColor = $r('app.color.danger');
  private readonly bars: number[] = [0.45, 0.75, 0.55, 1, 0.65, 0.85, 0.5];

  build() {
    Row({ space: 4 }) {
      ForEach(this.bars, (factor: number) => {
        Row()
          .width(3)
          .height(4 + factor * 14
            * Math.min(1, Math.max(0, this.level)))
          .borderRadius(2)
          .backgroundColor(this.tint)
      }, (factor: number): string => String(factor))
    }
    .height(18)
    .accessibilityLevel('no-hide-descendants')
  }
}

@Component
struct VoiceHoldAction {
  @Prop isSend: boolean = false;
  @Prop armed: boolean = false;
  @Prop reduceMotion: boolean = false;
  onBounds: (bounds: VoiceTargetBounds) => void = () => {};

  private label(): Resource {
    if (this.isSend) return this.armed ? $r('app.string.voice_ui_release_send') : $r('app.string.voice_ui_send');
    return this.armed ? $r('app.string.voice_ui_release_cancel') : $r('app.string.voice_ui_cancel');
  }

  build() {
    Column({ space: 3 }) {
      Text(this.label()).fontSize(UI_FONT_CAPTION).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).maxLines(1)
      Stack() {
        Row() {
          SymbolGlyph(this.isSend ? $r('sys.symbol.checkmark') : $r('sys.symbol.xmark'))
            .fontSize(16).fontWeight(FontWeight.Medium)
            .fontColor([this.armed ? $r('app.color.chat_cta_text') : $r('app.color.text_primary')])
        }
        .width(32).height(32).justifyContent(FlexAlign.Center)
        .backgroundBlurStyle(this.armed ? BlurStyle.NONE : BlurStyle.COMPONENT_REGULAR)
        .backgroundColor(this.armed ? (this.isSend ? $r('app.color.accent') : $r('app.color.danger')) :
          $r('app.color.composer_glass_surface'))
        .border({ width: '1px', color: $r('app.color.composer_hairline') }).borderRadius(UI_RADIUS_PILL)
        .scale({ x: voiceTargetScale(this.armed, this.reduceMotion), y: voiceTargetScale(this.armed, this.reduceMotion) })
        .animation({ duration: this.reduceMotion ? 0 : 100 })
      }
      .onAreaChange((_old: Area, area: Area): void => {
        const bounds: VoiceTargetBounds = { left: Number(area.globalPosition.x), top: Number(area.globalPosition.y),
          width: Number(area.width), height: Number(area.height) };
        this.onBounds(bounds);
      })
    }
    .layoutWeight(1)
  }
}

@Component
export struct VoiceHoldRow {
  @Prop elapsedMs: number = 0;
  @Prop level: number = 0;
  @Prop target: VoiceHoldTarget = 'insert';
  @Prop reduceMotion: boolean = false;
  onCancelBounds: (bounds: VoiceTargetBounds) => void = () => {};
  onSendBounds: (bounds: VoiceTargetBounds) => void = () => {};

  build() {
    Row() {
      VoiceHoldAction({ isSend: false, armed: this.target === 'cancel', reduceMotion: this.reduceMotion,
        onBounds: this.onCancelBounds })
      Row({ space: 8 }) {
        VoiceRecordingWave({ level: this.level })
        Text(voiceRecordingClock(this.elapsedMs)).fontSize(UI_FONT_SECONDARY)
          .fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).maxLines(1)
      }
      .padding({ left: 14, right: 14 }).height(32)
      .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
      .backgroundColor($r('app.color.composer_glass_surface'))
      .border({ width: '1px', color: $r('app.color.composer_hairline') }).borderRadius(UI_RADIUS_PILL)
      VoiceHoldAction({ isSend: true, armed: this.target === 'send', reduceMotion: this.reduceMotion,
        onBounds: this.onSendBounds })
    }
    .alignItems(VerticalAlign.Bottom).width('100%').constraintSize({ maxWidth: VOICE_HOLD_MAX_WIDTH })
    .padding({ bottom: 5 }).hitTestBehavior(HitTestMode.None)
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
