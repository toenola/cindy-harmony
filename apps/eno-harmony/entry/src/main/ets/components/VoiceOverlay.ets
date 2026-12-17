import { VoicePhase } from '../core/voice/VoiceContract';
import { VoiceRecordingPill } from './VoiceRecordingPill';
import { VoiceHoldTarget, VoiceHoldFeedback, VoiceTargetBounds } from './VoiceHoldFeedback';
import { UiActionButton, UiActionKind } from './common/UiActions';
import { SheetBase } from './common/UiSurfaceModifiers';
import { UI_FONT_BODY } from './UiKit';

@Component
export struct VoiceOverlay {
  @Prop phase: VoicePhase = VoicePhase.Idle;
  @Prop preview: string = '';
  @Prop elapsedMs: number = 0;
  @Prop level: number = 0;
  @Prop held: boolean = false;
  @Prop target: VoiceHoldTarget = 'insert';
  feedback: VoiceHoldFeedback = new VoiceHoldFeedback();
  choose: (target: VoiceHoldTarget) => void = () => {};

  private bounds(area: Area): VoiceTargetBounds {
    return { left: Number(area.globalPosition.x), top: Number(area.globalPosition.y),
      width: Number(area.width), height: Number(area.height) };
  }

  build() {
    Column({ space: 12 }) {
      VoiceRecordingPill({ phase: this.phase, elapsedMs: this.elapsedMs, level: this.level, onDock: true,
        cancelArmed: this.held && this.target === 'cancel' })
      if (this.preview) {
        Text(this.preview).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
          .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).ellipsisMode(EllipsisMode.MULTILINE_START)
          .width('100%')
      }
      Row({ space: 8 }) {
        UiActionButton({ label: this.held ? $r('app.string.voice_ui_release_cancel') : $r('app.string.voice_ui_cancel'),
          kind: this.held && this.target === 'cancel' ? UiActionKind.Danger : UiActionKind.Secondary,
          onAction: () => this.choose('cancel') })
          .onAreaChange((_old: Area, area: Area) => { this.feedback.cancelBounds = this.bounds(area); })
        UiActionButton({ label: this.held ? $r('app.string.voice_ui_release_insert') : $r('app.string.vh_done'),
          kind: this.held && this.target === 'insert' ? UiActionKind.Primary : UiActionKind.Secondary,
          actionEnabled: this.phase === VoicePhase.Listening, onAction: () => this.choose('insert') })
        UiActionButton({ label: this.held ? $r('app.string.voice_ui_release_send') : $r('app.string.voice_ui_send'),
          kind: !this.held || this.target === 'send' ? UiActionKind.Primary : UiActionKind.Secondary, actionEnabled: this.phase === VoicePhase.Listening, onAction: () => this.choose('send') })
          .onAreaChange((_old: Area, area: Area) => { this.feedback.sendBounds = this.bounds(area); })
      }.width('100%').justifyContent(FlexAlign.SpaceEvenly)
    }.width('100%').padding(16).attributeModifier(new SheetBase())
  }
}
