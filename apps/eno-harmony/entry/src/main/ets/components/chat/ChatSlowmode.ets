import { common } from '@kit.AbilityKit';
import { GroupChoice, GroupChoiceRow } from './settings/GroupSettingsRows';
import { BOT_GROUP_SLOWMODE_PRESET_SECONDS } from '../../core/chat/groupCards';
import { harmonyV12String } from '../../core/HarmonyStrings';

export function slowDuration(context: common.Context, seconds: number): string {
  if (seconds === 0) return harmonyV12String(context, 'link162_slowmodeOff');
  const unit = seconds % 3600 === 0 ? 3600 : seconds % 60 === 0 ? 60 : 1;
  return harmonyV12String(context, unit === 3600 ? 'link162_slowmodeHours' :
    unit === 60 ? 'link162_slowmodeMinutes' : 'link162_slowmodeSeconds', String(seconds / unit));
}

@Component
export struct ChatSlowmode {
  @Prop seconds: number = 0;
  @Prop label: Resource = $r('app.string.link162_messageSlowmode');
  @Prop detail?: ResourceStr;
  @Prop busy: boolean = false;
  change: (seconds: number) => void = (): void => {};

  private choices(): GroupChoice[] {
    const values = BOT_GROUP_SLOWMODE_PRESET_SECONDS.slice();
    if (!values.includes(this.seconds)) values.push(this.seconds);
    return values.sort((a: number, b: number): number => a - b)
      .map((seconds: number): GroupChoice => ({ id: String(seconds), label: slowDuration(getContext(this), seconds) }));
  }

  build() {
    GroupChoiceRow({ label: this.label, detail: this.detail, current: String(this.seconds), options: this.choices(),
      rowEnabled: !this.busy, onChoose: (id: string): void => this.change(Number(id)) })
  }
}
