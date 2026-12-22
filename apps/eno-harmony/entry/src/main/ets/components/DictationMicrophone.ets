import { accessibility } from '@kit.AccessibilityKit';
import { FrameCallback } from '@kit.ArkUI';
import { VoicePhase } from '../core/voice/VoiceContract';
import { UI_ICON_SIZE_COMPACT, UI_TOUCH_TARGET_MIN } from './UiKit';
import { voiceIsRecording, voiceIsProcessing } from '../core/voice/VoicePageRun';

class VoiceCaretFrame extends FrameCallback {
  private readonly settle: () => void;

  constructor(settle: () => void) {
    super();
    this.settle = settle;
  }

  onIdle(_remaining: number): void {
    this.settle();
  }
}

export function followVoiceCaret(context: UIContext, controller: TextAreaController | TextInputController,
  caret: () => number): void {
  context.postFrameCallback(new VoiceCaretFrame((): void => {
    const position = caret();
    if (position < 0) return;
    controller.caretPosition(position);
    controller.scrollToVisible({ start: position, end: position });
  }));
}

@Component
export struct DictationMicrophone {
  @Prop @Watch('updatePulse') phase: VoicePhase = VoicePhase.Idle;
  @Prop actionEnabled: boolean = true;
  onToggle: () => void = () => {};
  @State private bright: boolean = true;
  private pulse: number = -1;

  aboutToAppear(): void { this.updatePulse(); }
  aboutToDisappear(): void { clearInterval(this.pulse); }

  private updatePulse(): void {
    clearInterval(this.pulse);
    this.bright = true;
    if (voiceIsRecording(this.phase) && !accessibility.isAnimationReduceEnabledSync()) {
      this.pulse = setInterval((): void => { this.bright = !this.bright; }, 480);
    }
  }

  build() {
    Button() {
      SymbolGlyph($r('sys.symbol.mic_fill')).fontSize(UI_ICON_SIZE_COMPACT)
        .fontColor([voiceIsRecording(this.phase) ? $r('app.color.danger') : $r('app.color.text_secondary')])
        .opacity(this.bright ? 1 : 0.4)
        .accessibilityLevel('no')
    }
    .type(ButtonType.Normal)
    .buttonStyle(ButtonStyleMode.TEXTUAL)
    .constraintSize({ minWidth: UI_TOUCH_TARGET_MIN, minHeight: UI_TOUCH_TARGET_MIN })
    .padding(0)
    .enabled(this.actionEnabled && !voiceIsProcessing(this.phase))
    .accessibilityText(voiceIsRecording(this.phase) ? $r('app.string.voice_ui_stop')
      : this.phase === VoicePhase.Refining ? $r('app.string.voice_ui_refining')
      : voiceIsProcessing(this.phase) ? $r('app.string.voice_ui_transcribing') : $r('app.string.voice_ui_start'))
    .focusOnTouch(false)
    .onClick(() => this.onToggle())
  }
}
