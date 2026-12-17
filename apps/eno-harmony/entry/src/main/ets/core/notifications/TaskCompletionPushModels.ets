import { Want } from '@kit.AbilityKit';

export class HostGroupPushRoute {
  kind: string = 'chat';
  deviceId: string = '';
  groupId: string = '';
}

function hostGroupRoute(link: string): HostGroupPushRoute | null {
  const match = link.match(/^\/companions\/groups\/([^/?#]+)\?deviceId=([^&#]+)$/);
  if (!match || link.includes('://')) return null;
  const route = new HostGroupPushRoute();
  try {
    route.groupId = decodeURIComponent(match[1]);
    route.deviceId = decodeURIComponent(match[2].replace(/\+/g, ' '));
  } catch (_) { return null; }
  if (encodeURIComponent(route.groupId) !== match[1] || route.groupId.length > 256 || route.deviceId.length > 256
    || /[\x00-\x1f\x7f]/.test(route.groupId + route.deviceId)) return null;
  return route;
}

export class TaskCompletedPushData {
  group?: HostGroupPushRoute;
  version: number = 1;
  type: string = 'task_completed';
  sessionId: string = '';
  deepLink: string = '';
}

function parseObject(value: Object): TaskCompletedPushData | null {
  const record = value as Record<string, Object>;
  const link = record['deepLink'];
  if (typeof link === 'string' && link.startsWith('/companions/groups/')) {
    const group = hostGroupRoute(link);
    if (!group) return null;
    const push = new TaskCompletedPushData();
    push.group = group;
    return push;
  }
  if (typeof link === 'string' && link.startsWith('/sessions/')) {
    const push = new TaskCompletedPushData();
    push.deepLink = 'cindy://session/' + link.slice('/sessions/'.length);
    return push;
  }
  if (record['version'] !== 1 || record['type'] !== 'task_completed') return null;
  const sessionId = record['sessionId'];
  if (typeof sessionId !== 'string') return null;
  const normalized = sessionId.trim();
  if (normalized.length === 0) return null;
  const data = new TaskCompletedPushData();
  data.sessionId = normalized;
  return data;
}

export function parseTaskCompletedPushData(raw: Object | string | undefined): TaskCompletedPushData | null {
  if (raw === undefined) return null;
  if (typeof raw === 'string') {
    const text = raw.trim();
    if (text.length === 0) return null;
    try {
      const parsed = JSON.parse(text) as Object;
      return parseObject(parsed);
    } catch (_) {
      return null;
    }
  }
  return parseObject(raw);
}

/**
 * Push Kit notification click data can arrive either flattened into Want parameters or
 * nested as a JSON string/object. Accept the documented contract without trusting other fields.
 */
export function taskCompletedPushDataFromWant(want: Want): TaskCompletedPushData | null {
  const parameters = want.parameters;
  if (parameters === undefined) return null;
  const direct = parseTaskCompletedPushData(parameters as Object);
  if (direct !== null) return direct;
  const candidates: string[] = ['data', 'pushData', 'payload'];
  const record = parameters as Record<string, Object>;
  for (let i = 0; i < candidates.length; i++) {
    const value = record[candidates[i]];
    const parsed = parseTaskCompletedPushData(value);
    if (parsed !== null) return parsed;
  }
  return null;
}

export function taskSessionDeepLink(data: TaskCompletedPushData): string {
  if (data.deepLink) return data.deepLink;
  return `cindy://session/${encodeURIComponent(data.sessionId)}`;
}
