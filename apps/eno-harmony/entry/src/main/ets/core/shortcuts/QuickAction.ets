export const QUICK_DESTINATIONS: string[] = ['pending', 'new', 'desktop', 'usage', 'automations', 'home'];
export const QUICK_LABELS: Resource[] = [
  $r('app.string.quick_pending'), $r('app.string.incoming_share_newTask'), $r('app.string.sys_desktop'),
  $r('app.string.usage_tab'), $r('app.string.v160_home_automation'), $r('app.string.quick_home')
];

export class QuickSettings {
  destination: string = 'pending';
  device: string = '';
  buddy: string = '';
}

export class QuickRequest {
  action: string = '';
  formId: string = '';
}

export function quickRequest(value: Object | undefined, form: Object | undefined): QuickRequest | undefined {
  if (typeof value !== 'string' || !['new', 'voice', 'call', 'open', 'configure'].includes(value)) return undefined;
  const request = new QuickRequest();
  request.action = value;
  if (typeof form === 'string' && /^[0-9]{1,20}$/.test(form)) request.formId = form;
  return request;
}

export function quickPriority(phase: string, attention: boolean): number {
  if (phase === 'needs-interaction') return 3;
  if ((phase === 'completed' || phase === 'error') && attention) return 2;
  return phase === 'running' ? 1 : 0;
}

export class QuickActions {
  private static pending?: QuickRequest;
  private static dictate: boolean = false;

  static accept(action: Object | undefined, form: Object | undefined): boolean {
    const request = quickRequest(action, form);
    if (!request) return false;
    QuickActions.pending = request;
    return true;
  }

  static take(): QuickRequest | undefined {
    const request = QuickActions.pending;
    QuickActions.pending = undefined;
    return request;
  }

  static setVoiceDraft(enabled: boolean): void { QuickActions.dictate = enabled; }

  static consumeVoiceDraft(): boolean {
    const enabled = QuickActions.dictate;
    QuickActions.dictate = false;
    return enabled;
  }
}
