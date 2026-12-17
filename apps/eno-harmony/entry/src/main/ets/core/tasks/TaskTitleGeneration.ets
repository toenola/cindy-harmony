import { parseSharedTaskPeerKey } from '../shared-tasks/SharedTaskScope';
import { RemoteSession, readStr, recordOrEmpty } from './TaskModels';

/** Matches Mobile sessionMenuAllowsRename; pending local tasks have no host material yet. */
export function taskAllowsAiRename(session: RemoteSession, deviceId: string): boolean {
  return session.source !== 'bot' && session.orcaRole !== 'worker' && !session.pendingLocalCreation
    && session.status !== 'deleted' && parseSharedTaskPeerKey(deviceId) === null;
}

/** Generation must not overwrite a title or lifecycle action chosen while it was running. */
export function taskTitleGenerationCanApply(session: RemoteSession | undefined, title: string, status: string): boolean {
  return session !== undefined && session.title === title && session.status === status;
}

export async function generateTaskTitle(sessionId: string,
  invoke: (channel: string, args: Object[]) => Promise<Object | undefined>): Promise<string> {
  const request: Record<string, Object> = {}; request['sessionId'] = sessionId;
  const result = await invoke('maker:regenerate-title', [request]);
  const title = readStr(recordOrEmpty(result), 'title').trim().slice(0, 128);
  if (!title) throw new Error('[TITLE_NO_MATERIAL]');
  return title;
}

export function taskTitleFailureKey(error: Object): string {
  const direct = readStr(recordOrEmpty(error), 'code');
  const message = error instanceof Error ? error.message.replace(/^(?:\[IPC_ERROR\]\s*)+/, '') : '';
  const embedded = /^\[([A-Z_]+)\]/.exec(message)?.[1] ?? '';
  const code = (direct && direct !== 'IPC_ERROR' ? direct : embedded).replace(/^DEVICE_LINK_/, '');
  if (code === 'TITLE_NO_MATERIAL') return 'v142_ai_title_no_material';
  if (code === 'TITLE_PROVIDER_UNSUPPORTED') return 'v142_ai_title_provider_unsupported';
  if (['CHANNEL_NOT_ALLOWED', 'VERSION_MISMATCH', 'UNSUPPORTED_CAPABILITY'].includes(code)) return 'v142_ai_title_unsupported';
  if (['DEVICE_OFFLINE', 'LINK_NOT_OPEN', 'NOT_CONNECTED', 'BACKPRESSURE', 'INVOKE_TIMEOUT'].includes(code)) return 'v142_ai_title_offline';
  return 'task_detail_ai_title_failed';
}
