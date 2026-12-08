import { PickerPillPresentation } from './ModelPickerPresentation';

export class ComposerPillChoice {
  group: string = 'effort';
  id: string = '';
  label: string = '';
  selected: boolean = false;
}

export function pillSpeedFromRow(speed: string): string {
  return speed === 'standard' ? 'normal' : speed;
}

export function rowSpeedFromPill(speed: string): string {
  return speed === 'normal' ? 'standard' : speed;
}

export function composerPillChoices(pill: PickerPillPresentation, allowedSpeeds: string[],
  effortLabel: (id: string) => string, speedLabel: (id: string) => string): ComposerPillChoice[] {
  const choices: ComposerPillChoice[] = [];
  if (pill.efforts.length > 1) {
    for (const id of pill.efforts) {
      const choice = new ComposerPillChoice();
      choice.group = 'effort';
      choice.id = id;
      choice.label = effortLabel(id);
      choice.selected = id === pill.effort;
      choices.push(choice);
    }
  }
  const speeds = pill.speeds.filter((id: string): boolean => allowedSpeeds.indexOf(id) >= 0);
  if (speeds.length > 1) {
    for (const id of speeds) {
      const choice = new ComposerPillChoice();
      choice.group = 'speed';
      choice.id = id;
      choice.label = speedLabel(id);
      choice.selected = id === pill.speed;
      choices.push(choice);
    }
  }
  return choices;
}
