import { window } from '@kit.ArkUI';
import { VoicePhase } from '../core/voice/VoiceContract';
import { VoiceRecordingPill } from './VoiceRecordingPill';
import { VoiceHoldTarget, VoiceHoldFeedback, VoiceTargetBounds } from './VoiceHoldFeedback';
import { UiActionKind, UiSheetBarButton } from './common/UiActions';
import { SheetBase, surfaceSelectionFill } from './common/UiSurfaceModifiers';
import { UI_FONT_BODY, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE } from './UiKit';

@Component
export struct VoiceOverlay {
  @Prop phase: VoicePhase = VoicePhase.Idle;
  @Prop preview: string = '';
  @Prop elapsedMs: number = 0;
  @Prop level: number = 0;
  @Prop held: boolean = false;
  @Prop tintHeldInput: boolean = false;
  @Prop target: VoiceHoldTarget = 'insert';
  @Prop bottomInset: number = 0;
  @Prop coveredHeight: number = 0;
  @State private systemBottomInset: number = 0;
  feedback: VoiceHoldFeedback = new VoiceHoldFeedback();
  choose: (target: VoiceHoldTarget) => void = () => {};

  aboutToAppear(): void {
    window.getLastWindow(this.getUIContext().getHostContext()).then((win: window.Window): void => {
      const area = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.systemBottomInset = this.getUIContext().px2vp(area.bottomRect.height);
    }).catch((): void => {});
  }

  private bounds(area: Area): VoiceTargetBounds {
    return { left: Number(area.globalPosition.x), top: Number(area.globalPosition.y),
      width: Number(area.width), height: Number(area.height) };
  }

  build() {
    Column({ space: UI_SPACE_PAGE }) {
      VoiceRecordingPill({ phase: this.phase, elapsedMs: this.elapsedMs, level: this.level, onSheet: true,
        cancelArmed: this.held && this.target === 'cancel' })
      if (this.preview) {
        Text(this.preview).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
          .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis }).ellipsisMode(EllipsisMode.MULTILINE_START)
          .width('100%').padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
      }
      Row({ space: UI_SPACE_GROUP }) {
        UiSheetBarButton({ label: this.held ? $r('app.string.voice_ui_release_cancel') : $r('app.string.voice_ui_cancel'),
          kind: this.held && this.target === 'cancel' ? UiActionKind.Danger : UiActionKind.Secondary,
          onAction: () => this.choose('cancel') })
          .layoutWeight(1)
          .onAreaChange((_old: Area, area: Area) => { this.feedback.cancelBounds = this.bounds(area); })
        if (!this.held) {
          UiSheetBarButton({ label: $r('app.string.vh_done'), kind: UiActionKind.Secondary,
            actionEnabled: this.phase === VoicePhase.Listening, onAction: () => this.choose('insert') })
            .layoutWeight(1)
        }
        UiSheetBarButton({ label: this.held ? $r('app.string.voice_ui_release_send') : $r('app.string.voice_ui_send'),
          kind: !this.held || this.target === 'send' ? UiActionKind.Primary : UiActionKind.Secondary,
          actionEnabled: this.phase === VoicePhase.Listening, onAction: () => this.choose('send') })
          .layoutWeight(1)
          .onAreaChange((_old: Area, area: Area) => { this.feedback.sendBounds = this.bounds(area); })
      }.width('100%')
      if (this.held) {
        Column() {
          Text($r('app.string.voice_ui_release_insert')).fontSize(UI_FONT_BODY)
            .fontColor(this.target === 'insert' ? $r('app.color.text_primary') : $r('app.color.text_placeholder'))
        }.width('100%').height(this.coveredHeight).justifyContent(FlexAlign.Center)
          .backgroundColor(surfaceSelectionFill(this.tintHeldInput))
          .padding({ bottom: this.bottomInset })
      }
    }.width('100%')
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_PAGE,
        bottom: (this.held ? 0 : Math.max(UI_SPACE_PAGE, this.bottomInset)) + this.systemBottomInset })
      .margin({ bottom: -this.systemBottomInset })
      .attributeModifier(new SheetBase())
  }
}
