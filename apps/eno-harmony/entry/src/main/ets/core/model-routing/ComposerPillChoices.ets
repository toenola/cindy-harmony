import { orderEffortsForDisplay } from '../ComposerCatalog';
import { PickerPillPresentation } from './ModelPickerPresentation';
import { MODEL_SPEED_ULTRAFAST } from '../tasks/ModelSpeed';

export class ComposerPillChoice {
  group: string = 'effort';
  id: string = '';
  label: string = '';
  description: string = '';
  selected: boolean = false;
}

export function pillSpeedFromRow(speed: string): string {
  return speed === 'standard' ? 'normal' : speed;
}

export function rowSpeedFromPill(speed: string): string {
  return speed === 'normal' ? 'standard' : speed;
}

export function composerPillChoices(pill: PickerPillPresentation, allowedSpeeds: string[],
  effortLabel: (id: string) => string, speedLabel: (id: string) => string,
  describe?: (id: string) => string): ComposerPillChoice[] {
  const choices: ComposerPillChoice[] = [];
  if (pill.efforts.length > 1) {
    for (const id of orderEffortsForDisplay(pill.efforts)) {
      const choice = new ComposerPillChoice();
      choice.group = 'effort';
      choice.id = id;
      choice.label = effortLabel(id);
      choice.description = describe?.(id) ?? '';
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

export class RememberedRowSpeed {
  enabled: boolean = false;
  tier: string = '';
}

export function modelRowMemoryAgent(rowHarness: string, browsingAgent: string): string {
  return rowHarness || browsingAgent;
}

export function modelRowEffortConfigurable(rowHarness: string, browsingAgent: string, canSwitchAgent: boolean): boolean {
  return !rowHarness || rowHarness === browsingAgent || canSwitchAgent;
}

export function modelRowOffersSpeed(rowHarness: string, browsingAgent: string): boolean {
  return !rowHarness || rowHarness === browsingAgent;
}

export function rememberedRowEffort(sessionChoice: string | undefined, savedChoice: string): string {
  return sessionChoice !== undefined ? sessionChoice : savedChoice;
}

export function rememberedRowSpeed(sessionEnabled: boolean | undefined, sessionTier: string | undefined,
  savedSpeed: string): RememberedRowSpeed {
  const speed = new RememberedRowSpeed();
  if (sessionEnabled !== undefined) {
    speed.enabled = sessionEnabled;
    speed.tier = sessionEnabled ? sessionTier ?? '' : '';
    return speed;
  }
  speed.enabled = savedSpeed.length > 0 && savedSpeed !== 'standard';
  speed.tier = savedSpeed === MODEL_SPEED_ULTRAFAST ? MODEL_SPEED_ULTRAFAST : '';
  return speed;
}
