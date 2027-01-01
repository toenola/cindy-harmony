import { invokeErrorCode } from '../device-link/InvokeError';
import { parseSession, readNum, readStr, recordOrEmpty, RemoteSession } from './TaskModels';

export const COMPANION_THREAD_LIST = 'local-db:bots:dm-thread:list';
export const COMPANION_THREAD_PREVIEW = 3;
export const COMPANION_THREAD_PAGE = 8;

export class CompanionThread {
  sessionId: string = '';
  rootSessionId: string = '';
  rootClientId: string = '';
  unreadCount: number = 0;
  at: number = 0;
}

export function companionThreadRequest(botId: string, rootSessionId: string): Object[] {
  const root: Record<string, Object> = {};
  root['botId'] = botId;
  root['rootSessionId'] = rootSessionId;
  return [root];
}

export function companionThreads(result: Object | undefined, rootSessionId: string): CompanionThread[] {
  if (!Array.isArray(result)) throw new Error('Invalid topic list');
  const threads: CompanionThread[] = [];
  for (const item of result as Object[]) {
    const raw = recordOrEmpty(item);
    const thread = new CompanionThread();
    thread.sessionId = readStr(raw, 'sessionId');
    thread.rootSessionId = readStr(raw, 'rootSessionId');
    thread.rootClientId = readStr(raw, 'rootClientId');
    thread.unreadCount = readNum(raw, 'unreadCount', 0);
    thread.at = readNum(raw, 'lastReplyAt', readNum(raw, 'createdAt', 0));
    if (thread.rootSessionId !== rootSessionId || !thread.rootClientId || !thread.sessionId
      || thread.sessionId === rootSessionId || readNum(raw, 'replyCount', 0) <= 0) continue;
    threads.push(thread);
  }
  return threads.sort((left: CompanionThread, right: CompanionThread): number => right.at - left.at);
}

export function companionThreadsUnsupported(error: Error): boolean {
  const code = invokeErrorCode(error);
  return code === 'CHANNEL_NOT_ALLOWED' || code === 'DEVICE_LINK_CHANNEL_NOT_ALLOWED'
    || error.message.includes('CHANNEL_NOT_ALLOWED');
}

export function companionThreadSession(result: Object | undefined, sessionId: string): RemoteSession | undefined {
  const session = parseSession(recordOrEmpty(result));
  return session.id === sessionId && session.source === 'bot' && session.status === 'active' ? session : undefined;
}

export function nextCompanionThreadLimit(shown: number, total: number): number {
  return shown < total ? shown + COMPANION_THREAD_PAGE : COMPANION_THREAD_PREVIEW;
}
