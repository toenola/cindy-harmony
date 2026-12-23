import { PaneSheetScrollConnection, paneSheetScroll } from './common/PaneSheetScroll';
import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from './common/UiWindowPaneSheet';
import { UiActionButton, UiActionKind } from './common/UiActions';
import { uiAccessibleString } from './common/UiAccessibility';
import { common } from '@kit.AbilityKit';
import { AppServices } from '../core/AppServices';
import { VoiceTarget, VoiceState, VoiceRecord, VoiceTurn, VoiceHandoff } from '../core/voice-call/VoiceCallController';

function elapsed(start: number, end: number): string {
  const seconds = Math.max(0, Math.floor((end - start) / 1000));
  return Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0');
}

@Component
export struct VoiceCallHistoryCard {
  @Prop record: VoiceRecord = new VoiceRecord();
  build() {
    Column({ space: 10 }) {
      if (this.record.endedAt) {
        Text(uiAccessibleString(this.getUIContext(), $r('app.string.sys_call')) + '  ' + elapsed(this.record.startedAt, this.record.endedAt)).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
      }
      ForEach(this.record.turns, (turn: VoiceTurn) => {
        Column({ space: 4 }) {
          Text((turn.role === 'user' ? uiAccessibleString(this.getUIContext(), $r('app.string.sys_me')) : uiAccessibleString(this.getUIContext(), $r('app.string.sys_assistant'))) + (turn.failed ? ' · ' + uiAccessibleString(this.getUIContext(), $r('app.string.sys_failed')) : ''))
            .fontSize(12).fontColor($r('app.color.text_secondary'))
          Text(turn.text).fontSize(15).fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice)
        }.alignItems(HorizontalAlign.Start).width('100%')
      }, (turn: VoiceTurn) => JSON.stringify(turn))
      ForEach(this.record.handoffs, (row: VoiceHandoff) => {
        Text((row.state === 'failed' ? uiAccessibleString(this.getUIContext(), $r('app.string.sys_handoff_failed')) : row.state === 'completed' ? uiAccessibleString(this.getUIContext(), $r('app.string.sys_completed')) :
          row.state === 'accepted' ? uiAccessibleString(this.getUIContext(), $r('app.string.sys_accepted')) : uiAccessibleString(this.getUIContext(), $r('app.string.sys_handoff'))) + ' · ' + row.text)
          .fontSize(13).fontColor($r('app.color.text_secondary'))
      }, (row: VoiceHandoff) => JSON.stringify(row))
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct VoiceCallEntry {
  @Prop target: VoiceTarget = new VoiceTarget();
  @Prop available: boolean = false;
  build() {
    UiActionButton({ label: $r('app.string.sys_call'), kind: UiActionKind.Primary, actionEnabled: this.available, onAction: () => {
      void AppServices.instance.voiceCall.start(this.target, this.getUIContext().getHostContext() as common.UIAbilityContext);
    } })
  }
}

@Component
export struct VoiceCallPanel {
  private readonly transcriptScroller: Scroller = new Scroller();
  @State private snapshot: VoiceState = new VoiceState();
  @State private expanded: boolean = false;
  @State private now: number = 0;
  private timer: number = -1;
  private unsubscribe?: () => void;

  aboutToAppear(): void {
    this.unsubscribe = AppServices.instance.voiceCall.subscribe((state: VoiceState): void => {
      const snapshot = new VoiceState();
      snapshot.target = state.target;
      snapshot.phase = state.phase;
      snapshot.messageId = state.messageId;
      snapshot.draft = state.draft;
      snapshot.muted = state.muted;
      snapshot.changing = state.changing;
      snapshot.remaining = state.remaining;
      snapshot.error = state.error;
      snapshot.model = state.model;
      snapshot.started = state.started;
      snapshot.record.callId = state.record.callId;
      snapshot.record.startedAt = state.record.startedAt;
      snapshot.record.endedAt = state.record.endedAt;
      snapshot.record.turns = state.record.turns.slice();
      snapshot.record.handoffs = state.record.handoffs.slice();
      this.snapshot = snapshot;
      if (state.phase === 'idle') this.expanded = false;
      if (state.phase === 'idle' || state.phase === 'paused' || state.phase === 'error') {
        clearInterval(this.timer); this.timer = -1;
      } else if (this.timer === -1 && !state.messageId) {
        this.now = Date.now();
        this.timer = setInterval(() => { this.now = Date.now(); }, 1000);
      }
    });
  }

  aboutToDisappear(): void { this.unsubscribe?.(); clearInterval(this.timer); }

  private label(): ResourceStr {
    if (this.snapshot.error) return this.snapshot.error;
    if (this.snapshot.messageId) return $r('app.string.sys_reading');
    if (this.snapshot.remaining) return $r('app.string.sys_remaining', this.snapshot.remaining);
    const phase = this.snapshot.phase;
    return (phase === 'starting' ? uiAccessibleString(this.getUIContext(), $r('app.string.sys_connecting')) : phase === 'paused' ? uiAccessibleString(this.getUIContext(), $r('app.string.sys_paused')) :
      phase === 'reconnecting' ? uiAccessibleString(this.getUIContext(), $r('app.string.sys_reconnecting')) : phase === 'speaking' ? uiAccessibleString(this.getUIContext(), $r('app.string.sys_speaking')) :
      phase === 'thinking' ? uiAccessibleString(this.getUIContext(), $r('app.string.sys_thinking')) : this.snapshot.muted ? uiAccessibleString(this.getUIContext(), $r('app.string.sys_muted')) : uiAccessibleString(this.getUIContext(), $r('app.string.sys_listening'))) +
      (this.snapshot.started ? '  ' + elapsed(this.snapshot.started, this.now) : '');
  }

  @Builder
  private transcriptOverlay() {
    UiWindowPaneSheet({ heading: $r('app.string.sys_transcript'), scrollBody: false, onRequestClose: (): void => { this.expanded = false; },
      nestedContent: (scroll: PaneSheetScrollConnection): void => { this.transcript(scroll); } })
  }

  @Builder
  transcript(scroll: PaneSheetScrollConnection) {
    Column({ space: 12 }) {
      Text(this.label()).fontColor($r('app.color.text_primary'))
      Text(this.snapshot.target.title + '  ' + this.snapshot.model).fontSize(13).fontColor($r('app.color.text_secondary'))
      Scroll(this.transcriptScroller) {
        Column({ space: 10 }) {
          VoiceCallHistoryCard({ record: this.snapshot.record })
          if (this.snapshot.draft) {
            Text(this.snapshot.draft).fontColor($r('app.color.text_secondary')).width('100%')
          }
        }.width('100%').onSizeChange(() => scroll.measure())
      }.layoutWeight(1).width('100%')
        .attributeModifier(paneSheetScroll(scroll, this.transcriptScroller))
      if (this.snapshot.remaining) {
        UiActionButton({ label: $r('app.string.sys_continue'), onAction: () => AppServices.instance.voiceCall.cancelExit() })
      }
      Row({ space: 8 }) {
        if (this.snapshot.phase === 'paused') {
          UiActionButton({ label: $r('app.string.sys_resume'), onAction: () => {
            void AppServices.instance.voiceCall.start(this.snapshot.target,
              this.getUIContext().getHostContext() as common.UIAbilityContext);
          } })
        } else if (!this.snapshot.error && this.snapshot.phase !== 'starting') {
          UiActionButton({ label: this.snapshot.muted ? $r('app.string.sys_unmute') : $r('app.string.sys_mute'), actionEnabled: !this.snapshot.changing, onAction: () => { void AppServices.instance.voiceCall.toggleMute(); } })
          UiActionButton({ label: this.snapshot.phase === 'listening' ? $r('app.string.sys_finished') : $r('app.string.sys_interrupt'), onAction: () => {
            if (this.snapshot.phase === 'listening') AppServices.instance.voiceCall.finishUtterance();
            else AppServices.instance.voiceCall.interrupt();
          } })
        }
        UiActionButton({ label: $r('app.string.sys_end'), kind: UiActionKind.Danger, onAction: () => { void AppServices.instance.voiceCall.end(); } })
      }
    }.width('100%').height('100%').padding(16).alignItems(HorizontalAlign.Start)
  }

  build() {
    if (this.snapshot.phase !== 'idle') {
      Row({ space: 10 }) {
        Text(this.label()).layoutWeight(1).maxLines(2).fontColor($r('app.color.text_primary'))
          .onClick(() => { if (!this.snapshot.messageId) this.expanded = true; })
        UiActionButton({ label: this.snapshot.error ? $r('app.string.sys_close') : this.snapshot.messageId ? $r('app.string.sys_stop') : $r('app.string.sys_end'), kind: UiActionKind.Danger, onAction: () => { void AppServices.instance.voiceCall.end(); } })
      }.width('100%').padding(8).backgroundColor($r('app.color.bg_card'))
      .bindContentCover($$this.expanded, this.transcriptOverlay(), uiWindowPaneSheetOptions((): void => { this.expanded = false; }))
    }
  }
}
