export class SessionDeepLinkIntent {
  sessionId: string = '';
  deviceId: string = '';
  messageClientId: string = '';
  botId: string = '';
  threadRootSessionId: string = '';
  threadRootClientId: string = '';
  directoryRevision: number = -1;
}

export function parseSessionDeepLink(uri: string): SessionDeepLinkIntent | null {
  const match = uri.match(/^cindy:\/\/session\/([^\/?#]+)(?:\?([^#]*))?$/i);
  if (match === null) return null;
  const intent = new SessionDeepLinkIntent();
  intent.sessionId = safeDecode(match[1]);
  if (intent.sessionId.length === 0) return null;
  const query = match[2] ?? '';
  const pairs = query.length > 0 ? query.split('&') : [];
  const resource: Map<string, string> = new Map();
  for (let i = 0; i < pairs.length; i++) {
    const equal = pairs[i].indexOf('=');
    const rawKey = equal >= 0 ? pairs[i].slice(0, equal) : pairs[i];
    const key = safeDecode(rawKey);
    const value = safeDecode(equal >= 0 ? pairs[i].slice(equal + 1) : '');
    if (key === 'message') intent.messageClientId = value;
    if (key === 'deviceId') intent.deviceId = value;
    if (key.startsWith('resource')) resource.set(key, value);
  }
  if (resource.get('resourceCollectionId') === 'teammates' && resource.get('resourceKind') === 'bot') {
    intent.botId = resource.get('resourceId') ?? '';
  }
  const rootSessionId = resource.get('resourceThreadRootSessionId') ?? '';
  const rootClientId = resource.get('resourceThreadRootClientId') ?? '';
  if (intent.botId && rootSessionId && rootClientId) {
    intent.threadRootSessionId = rootSessionId;
    intent.threadRootClientId = rootClientId;
  }
  return intent;
}

function safeDecode(value: string): string {
  try {
    return decodeURIComponent(value.replace(/\+/g, '%20'));
  } catch (e) {
    return '';
  }
}
