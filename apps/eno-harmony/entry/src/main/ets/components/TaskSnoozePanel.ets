import { harmonyV12String } from '../core/HarmonyStrings';
import { INDEFINITE_SNOOZE_UNTIL, SnoozeOption, taskSnoozeOptions } from '../core/tasks/homeActions';
import { UiActionButton } from './common/UiActions';
import { UiListGroup, UiListRow } from './common/UiList';
import { GlassListDivider } from './common/GlassListDivider';
import { UI_SPACE_PAGE } from './UiKit';

@Component
export struct TaskSnoozePanel {
  confirm: (until: string) => void = () => {};
  @State private custom: boolean = false;
  @State private invalid: boolean = false;
  private opened: Date = new Date();
  private selected: Date = new Date(Date.now() + 3600000);
  private copy(key: string): string { return harmonyV12String(this.getUIContext().getHostContext(), 'v160_action_' + key); }
  private choose(value: Date): void {
    const delta = value.getTime() - Date.now();
    if (!Number.isFinite(delta) || delta <= 0 || delta > 366 * 86400000) { this.invalid = true; return; }
    this.confirm(value.toISOString());
  }
  build() {
    Column({ space: 8 }) {
      if (!this.custom) {
        UiListGroup({ heading: '', headingHidden: true }) {
          ForEach(taskSnoozeOptions(this.opened), (option: SnoozeOption) => {
            UiListRow({ label: this.copy(option.id), detail: option.until.toLocaleString(),
              onRowClick: (): void => this.choose(option.until) })
            GlassListDivider({ start: UI_SPACE_PAGE })
          }, (option: SnoozeOption) => option.id)
          UiListRow({ label: this.copy('forever'), onRowClick: (): void => this.confirm(INDEFINITE_SNOOZE_UNTIL) })
          GlassListDivider({ start: UI_SPACE_PAGE })
          UiListRow({ label: this.copy('custom'), showChevron: true, onRowClick: (): void => { this.custom = true; } })
        }
      } else {
        DatePicker({ start: this.opened, end: new Date(this.opened.getTime() + 366 * 86400000), selected: this.selected })
          .onDateChange((date: Date): void => { this.selected.setFullYear(date.getFullYear(), date.getMonth(), date.getDate()); })
        TimePicker({ selected: this.selected }).useMilitaryTime(true)
          .onChange((time: TimePickerResult): void => { this.selected.setHours(time.hour, time.minute, 0, 0); })
        if (this.invalid) { Text(this.copy('invalid')).fontColor($r('app.color.danger')) }
        UiActionButton({ label: this.copy('snooze'), onAction: (): void => this.choose(this.selected) })
      }
    }.width('100%').padding(16)
  }
}
