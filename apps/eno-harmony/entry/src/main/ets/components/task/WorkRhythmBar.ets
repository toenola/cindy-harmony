import { LengthMetrics } from '@kit.ArkUI';
import {
  WORK_RHYTHM_BAR_HEIGHT,
  WORK_RHYTHM_BEAT_WIDTH,
  WorkRhythmBeatView,
  WorkRhythmCountView,
  decodeWorkRhythm,
  workRhythmBeatHeight,
} from '../../core/messages/WorkRhythmEncoding';
import { UI_SPACE_GROUP, UI_SPACE_TIGHT, uiFontSize, uiLineHeight } from '../UiKit';

function beatInk(level: number, error: boolean): ResourceColor {
  if (error) return $r('app.color.danger');
  if (level >= 4) return $r('app.color.text_primary');
  if (level === 3) return $r('app.color.text_secondary');
  return $r('app.color.text_tertiary');
}

@Builder
function workRhythmBeat(level: number, error: boolean) {
  Column()
    .width(WORK_RHYTHM_BEAT_WIDTH)
    .height(workRhythmBeatHeight(level))
    .backgroundColor(beatInk(level, error))
}

@Component
export struct WorkRhythmBar {
  @Prop rhythm: string = '';

  build() {
    Row() {
      ForEach(decodeWorkRhythm(this.rhythm), (beat: WorkRhythmBeatView) => {
        Column()
          .width(WORK_RHYTHM_BEAT_WIDTH)
          .height(workRhythmBeatHeight(beat.level))
          .backgroundColor(beatInk(beat.level, beat.error))
          .margin({ left: beat.gapBefore })
      }, (beat: WorkRhythmBeatView) => beat.key + (beat.error ? 'e' : '') + String(beat.level))
    }
    .height(WORK_RHYTHM_BAR_HEIGHT)
    .alignItems(VerticalAlign.Center)
    .clip(true)
    .flexShrink(100)
    .constraintSize({ minWidth: 0 })
    .hitTestBehavior(HitTestMode.Transparent)
    .accessibilityLevel('no-hide-descendants')
  }
}

@Component
export struct WorkRhythmOverview {
  @Prop total: string = '';
  @Prop counts: WorkRhythmCountView[] = [];

  build() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center,
      space: { main: LengthMetrics.vp(UI_SPACE_GROUP), cross: LengthMetrics.vp(2) } }) {
      Text(this.total)
        .fontSize(uiFontSize(12))
        .lineHeight(uiLineHeight(16))
        .fontColor($r('app.color.text_tertiary'))
      ForEach(this.counts, (count: WorkRhythmCountView) => {
        Row({ space: UI_SPACE_TIGHT }) {
          workRhythmBeat(count.level, count.error)
          Text(count.label)
            .fontSize(uiFontSize(12))
            .lineHeight(uiLineHeight(16))
            .fontColor($r('app.color.text_tertiary'))
        }
        .alignItems(VerticalAlign.Center)
      }, (count: WorkRhythmCountView) => count.key + count.label)
    }
    .width('100%')
    .padding({ bottom: UI_SPACE_TIGHT })
  }
}
