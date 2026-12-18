export class TaskAuxPaneState {
  content: string;
  expanded: boolean;

  constructor(content: string = '', expanded: boolean = false) {
    this.content = content;
    this.expanded = expanded;
  }

  toggle(content: string): TaskAuxPaneState {
    return new TaskAuxPaneState(this.content === content ? '' : content);
  }

  back(): TaskAuxPaneState {
    return new TaskAuxPaneState(this.expanded ? this.content : '');
  }
}

export interface TaskPanelChoice {
  previous: string;
  available: string[];
  team: string;
  teamRunning: boolean;
  sideRunning: boolean;
  backgroundRunning: boolean;
}

export function rememberTaskPanel(kind: string): boolean {
  return !!kind && kind !== 'features' && kind !== 'composer';
}

export function confirmComposerExit(current: string, next: string, userAction: boolean, hasDraft: boolean): boolean {
  return userAction && current === 'composer' && next !== current && hasDraft;
}

export function defaultTaskPanel(choice: TaskPanelChoice): string {
  const kinds = choice.available;
  if (rememberTaskPanel(choice.previous) && kinds.includes(choice.previous)) return choice.previous;
  if (choice.teamRunning && kinds.includes(choice.team)) return choice.team;
  if (choice.sideRunning && kinds.includes('side')) return 'side';
  if (choice.backgroundRunning) return 'background';
  if (kinds.includes(choice.team)) return choice.team;
  if (kinds.includes('side')) return 'side';
  return kinds.includes('topics') ? 'topics' : 'features';
}

export function panelExtraLabel(count: number): string {
  return count > 1 ? '+' + (count - 1).toString() : '';
}

export const lastTaskPanels: Map<string, string> = new Map();
