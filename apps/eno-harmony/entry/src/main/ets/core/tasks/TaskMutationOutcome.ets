import { DlError, Envelope } from '../device-link/DlProtocol';
import { readStr, recordOrEmpty } from './TaskModels';

export interface TaskMutationOutcome { state: 'confirmed' | 'rejected' | 'unknown'; code: string; reason: string; }

export function taskMutationReceipt(result: Object | undefined, id: string, status: string): boolean {
  const row = recordOrEmpty(result);
  return row['id'] === id && row['status'] === status;
}

export function taskMutationError(error: Object, archive: boolean): TaskMutationOutcome {
  const message = error instanceof Error ? error.message.replace(/^\[IPC_ERROR\]\s+/, '') : '';
  const code = error instanceof DlError ? error.code : (/^\[([A-Z_]+)\]/.exec(message)?.[1] ?? '');
  const inFlight = error instanceof DlError ? error.inFlight : undefined;
  const running = code === 'PRECONDITION_FAILED' && archive
    && message.replace(/^\[PRECONDITION_FAILED\] /, '') === 'Task is still running or preparing to run and cannot be archived.';
  const business = message === '[NOT_FOUND] Session 不存在'
    || /^\[PRECONDITION_FAILED\] HOST_PROFILE_IN_USE_BY_DESKTOP(?:_AT_START)?(?::|$)/.test(message)
    || message === '[PRECONDITION_FAILED] Bot task lifecycle is managed by teammate recovery and history controls'
    || ['This follow-up is now an independent task. Reopen it from the task list to delete it.',
      'Finish closing the follow-up before deleting it.',
      'Follow-up collaboration is being linked. Try again after it appears.',
      'The session is no longer a follow-up', 'The follow-up is still attached to its parent task']
      .includes(message.replace(/^\[PRECONDITION_FAILED\] /, ''));
  const refused = inFlight !== true && !mutationAccessLost(code) && (running || business || [
    'CHANNEL_NOT_ALLOWED', 'VERSION_MISMATCH', 'INVALID_PARAMS', 'DEVICE_OFFLINE', 'DEVICE_UNRESPONSIVE',
    'DEVICE_LINK_CONTROL_DISABLED', 'NOT_CONNECTED', 'DEVICE_LINK_NOT_CONNECTED', 'LINK_NOT_OPEN',
  ].includes(code) || (code === 'BACKPRESSURE' && inFlight === false));
  return { state: refused ? 'rejected' : 'unknown', code: running && refused ? 'ARCHIVE_RUNNING' : code,
    reason: running && refused ? 'archive-running' : '' };
}

export function mutationAccessLost(code: string): boolean {
  return /^(DEVICE_LINK_)?(ACCESS_REVOKED|REMOTE_DISABLED|PERMISSION_DENIED)$/.test(code);
}

export function unwrapTaskMutation(env: Envelope): Object | undefined {
  const payload = recordOrEmpty(env.payload);
  if (payload['ok'] === true) return payload['result'];
  const error = recordOrEmpty(payload['error']);
  const code = readStr(error, 'code'), message = readStr(error, 'message');
  if (code === 'IPC_ERROR') throw new Error(message);
  throw new DlError(code, message);
}
