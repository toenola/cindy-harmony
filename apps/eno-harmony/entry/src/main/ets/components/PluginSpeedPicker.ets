import { convergeFastMode } from '../core/messages/portable/taskPresentation';
import { harmonyV12String } from '../core/HarmonyStrings';

@Component
export struct PluginSpeedPicker {
  @Prop speeds: string[] = [];
  @Prop value: boolean | string = false;
  @Prop actionEnabled: boolean = true;
  onPick: (speed: boolean | string) => void = () => {};

  private label(speed: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), 'v133_speed_' + speed);
  }

  private selectedSpeed(): string {
    const fast = convergeFastMode(this.speeds, this.value);
    return fast === 'ultrafast' ? 'ultrafast' : fast ? 'fast' : 'standard';
  }

  build() {
    Select(this.speeds.map((speed: string): SelectOption => ({ value: this.label(speed) })))
      .value(this.label(this.selectedSpeed())).selected(this.speeds.indexOf(this.selectedSpeed()))
      .constraintSize({ minHeight: 44 }).enabled(this.actionEnabled)
      .onSelect((index: number): void => {
        const speed = this.speeds[index];
        this.onPick(speed === 'ultrafast' ? 'ultrafast' : speed === 'fast');
      })
  }
}
