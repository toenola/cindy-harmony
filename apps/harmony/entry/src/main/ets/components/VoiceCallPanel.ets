import { common } from '@kit.AbilityKit';
import { AppServices } from '../core/AppServices';
import { VoiceTarget, VoiceState, VoiceRecord, VoiceTurn, VoiceHandoff } from '../core/voice-call/VoiceCallController';
import { uiSheetOptions } from './common/UiOverlay';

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
        Text('语音通话  ' + elapsed(this.record.startedAt, this.record.endedAt)).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
      }
      ForEach(this.record.turns, (turn: VoiceTurn) => {
        Column({ space: 4 }) {
          Text((turn.role === 'user' ? '我' : '助手') + (turn.failed ? ' · 失败' : ''))
            .fontSize(12).fontColor($r('app.color.text_secondary'))
          Text(turn.text).fontSize(15).fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice)
        }.alignItems(HorizontalAlign.Start).width('100%')
      }, (turn: VoiceTurn) => JSON.stringify(turn))
      ForEach(this.record.handoffs, (row: VoiceHandoff) => {
        Text((row.state === 'failed' ? '交接失败' : row.state === 'completed' ? '已完成' :
          row.state === 'accepted' ? '已接收' : '交接中') + ' · ' + row.text)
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
    Button('语音通话').enabled(this.available).onClick(() => {
      void AppServices.instance.voiceCall.start(this.target, this.getUIContext().getHostContext() as common.UIAbilityContext);
    })
  }
}

@Component
export struct VoiceCallPanel {
  @State private snapshot: VoiceState = new VoiceState();
  @State private expanded: boolean = false;
  @State private now: number = 0;
  private timer: number = -1;
  private unsubscribe?: () => void;

  aboutToAppear(): void {
    this.unsubscribe = AppServices.instance.voiceCall.subscribe((state: VoiceState): void => {
      this.snapshot = JSON.parse(JSON.stringify(state)) as VoiceState;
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

  private label(): string {
    if (this.snapshot.error) return this.snapshot.error;
    if (this.snapshot.messageId) return '正在朗读';
    if (this.snapshot.remaining) return this.snapshot.remaining + ' 秒后结束';
    const phase = this.snapshot.phase;
    return (phase === 'starting' ? '正在连接' : phase === 'paused' ? '通话已暂停' :
      phase === 'reconnecting' ? '正在重连' : phase === 'speaking' ? '正在说话' :
      phase === 'thinking' ? '正在思考' : this.snapshot.muted ? '已静音' : '正在听') +
      (this.snapshot.started ? '  ' + elapsed(this.snapshot.started, this.now) : '');
  }

  @Builder
  transcript() {
    Column({ space: 12 }) {
      Text(this.label()).fontColor($r('app.color.text_primary'))
      Text(this.snapshot.target.title + '  ' + this.snapshot.model).fontSize(13).fontColor($r('app.color.text_secondary'))
      Scroll() {
        Column({ space: 10 }) {
          VoiceCallHistoryCard({ record: this.snapshot.record })
          if (this.snapshot.draft) {
            Text(this.snapshot.draft).fontColor($r('app.color.text_secondary')).width('100%')
          }
        }.width('100%')
      }.layoutWeight(1).width('100%')
      if (this.snapshot.remaining) {
        Button('继续通话').onClick(() => AppServices.instance.voiceCall.cancelExit())
      }
      Row({ space: 8 }) {
        if (this.snapshot.phase === 'paused') {
          Button('恢复').onClick(() => {
            void AppServices.instance.voiceCall.start(this.snapshot.target,
              this.getUIContext().getHostContext() as common.UIAbilityContext);
          })
        } else if (!this.snapshot.error && this.snapshot.phase !== 'starting') {
          Button(this.snapshot.muted ? '取消静音' : '静音').enabled(!this.snapshot.changing)
            .onClick(() => { void AppServices.instance.voiceCall.toggleMute(); })
          Button(this.snapshot.phase === 'listening' ? '说完了' : '打断').onClick(() => {
            if (this.snapshot.phase === 'listening') AppServices.instance.voiceCall.finishUtterance();
            else AppServices.instance.voiceCall.interrupt();
          })
        }
        Button('结束').onClick(() => { void AppServices.instance.voiceCall.end(); })
      }
    }.width('100%').height('100%').padding(16)
  }

  build() {
    if (this.snapshot.phase !== 'idle') {
      Row({ space: 10 }) {
        Text(this.label()).layoutWeight(1).maxLines(2).fontColor($r('app.color.text_primary'))
          .onClick(() => { if (!this.snapshot.messageId) this.expanded = true; })
        Button(this.snapshot.error ? '关闭' : this.snapshot.messageId ? '停止' : '结束')
          .onClick(() => { void AppServices.instance.voiceCall.end(); })
      }.width('100%').padding(8).backgroundColor($r('app.color.bg_card'))
      .bindSheet($$this.expanded, this.transcript(), uiSheetOptions('通话记录', (): void => {
        this.expanded = false;
      }, SheetSize.LARGE))
    }
  }
}
