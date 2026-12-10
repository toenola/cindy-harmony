import { DlError } from '../device-link/DlProtocol';
import { invokeErrorCode } from '../device-link/InvokeError';
import { ProfilePanel, ProfileValues } from './CompanionProfile';

export function companionSettingsInput(panel: ProfilePanel, values: ProfileValues, modelSelection: boolean = false): ProfileValues {
  const input: ProfileValues = {};
  for (const field of panel.action?.fields ?? []) {
    const value = values[field.id] ?? '';
    if (panel.id === 'delete' || (panel.id === 'models' && modelSelection && ['modelChain', 'followsDefault'].includes(field.id))
      || value !== (panel.values[field.id] ?? '')) input[field.id] = value;
  }
  return input;
}

export function companionActionConfirmed(panel: ProfilePanel, values: ProfileValues, name: string): boolean {
  return panel.id !== 'delete' || values['confirmName'] === name;
}

export function companionSettingsConflict(dirty: boolean, previous: string, next: string): boolean {
  return dirty && previous !== next;
}

export function companionActionFailure(error: Object, deleting: boolean): string {
  const code = error instanceof Error ? invokeErrorCode(error) : '';
  if (deleting && ((error instanceof DlError && error.inFlight) || code === 'REMOTE_RESULT_UNKNOWN')) return 'unconfirmed';
  if (deleting) return 'delete-failed';
  if (code === 'PRECONDITION_FAILED') return 'conflict';
  if (code === 'ALREADY_EXISTS') return 'name-taken';
  return 'failed';
}
