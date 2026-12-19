import { invokeErrorCode } from '../device-link/InvokeError';
import { readStr, readNum, recordOrEmpty } from '../tasks/TaskModels';
import { DlError } from '../device-link/DlProtocol';

export const SHARE_LINK_TTL = 24 * 60 * 60_000;
export const SHARE_WATCH_WINDOW = 7 * 60_000;
export class ShareManagementError extends Error {
  code: string;
  constructor(code: string) { super(code); this.code = code; }
}
export function shareError(error: Error): string {
  if (error instanceof ShareManagementError) return error.code;
  const message = error.message.replace(/^(?:\[IPC_ERROR\]\s*)+/, '');
  const effective = invokeErrorCode(error);
  if (['CHANNEL_NOT_ALLOWED', 'UNSUPPORTED_CAPABILITY'].includes(effective)
    || message === 'unknown provider group action' || /^\[INVALID_PARAMS\] Unknown command/.test(message)) return 'needs_update';
  if (effective === 'NOT_FOUND') return 'gone';
  if (['UNAVAILABLE', 'DEVICE_LINK_NOT_CONNECTED'].includes(effective)) return 'not_ready';
  if (['DEVICE_OFFLINE', 'NOT_CONNECTED', 'LINK_NOT_OPEN', 'INVOKE_TIMEOUT', 'DEVICE_UNRESPONSIVE'].includes(effective)) return 'offline';
  return 'failed';
}
/** Transport marks unconfirmed dispatched requests with inFlight; never report those as a confirmed failure. */
export function shareWriteNotice(error: Error): string {
  const code = shareError(error);
  return (error as DlError).inFlight === true || code === 'offline' ? 'uncertain' : code;
}
function validText(value: Object | undefined, max: number): string {
  return typeof value === 'string' && value.trim().length > 0 && value.length <= max
    && !/[\u0000-\u001f\u007f]/.test(value) ? value : '';
}
export class ShareMember {
  id: string = '';
  name: string = '';
  note: string = '';
  status: string = '';
  running: number = 0;
}
export class ShareRequest {
  id: string = '';
  name: string = '';
  linkId: string = '';
  pairingCode: string = '';
  createdAt: number = 0;
}
export class UnusedShareLink {
  id: string = '';
  createdAt: number = 0;
  expiresAt: number = 0;
}
export class OwnedProviderShare {
  links?: UnusedShareLink[];
  id: string = '';
  providerId: string = '';
  label: string = '';
  members: ShareMember[] = [];
  requests: ShareRequest[] = [];
}
/** An incomplete roster must never look like a complete approval list. Mirrors Mobile's whole-reply validation. */
export function parseOwnedShares(value: Object | undefined): OwnedProviderShare[] {
  const raw = recordOrEmpty(value);
  if (typeof raw['ready'] !== 'boolean' || !Array.isArray(raw['shares']) || (raw['shares'] as Object[]).length > 10_000) throw new ShareManagementError('failed');
  if (raw['ready'] !== true) throw new ShareManagementError('not_ready');
  const shares: OwnedProviderShare[] = [];
  for (const item of raw['shares'] as Object[]) {
    const row = recordOrEmpty(item), share = new OwnedProviderShare();
    share.id = validText(row['shareId'], 128); share.providerId = validText(row['providerId'], 256); share.label = validText(row['providerLabel'], 256);
    if (!share.id || !share.providerId || !share.label || !Array.isArray(row['members']) || !Array.isArray(row['requests'])
      || (row['members'] as Object[]).length > 10_000 || (row['requests'] as Object[]).length > 10_000) throw new ShareManagementError('failed');
    if (row['links'] !== undefined) {
      if (!Array.isArray(row['links']) || (row['links'] as Object[]).length > 10_000) throw new ShareManagementError('failed');
      const links: UnusedShareLink[] = [];
      for (const item of row['links'] as Object[]) {
        const rawLink = recordOrEmpty(item), link = new UnusedShareLink();
        link.id = readStr(rawLink, 'linkId');
        link.createdAt = Date.parse(readStr(rawLink, 'createdAt'));
        link.expiresAt = Date.parse(readStr(rawLink, 'expiresAt'));
        if (!/^[a-f0-9]{64}$/.test(link.id) || !Number.isFinite(link.createdAt) || !Number.isFinite(link.expiresAt)) {
          throw new ShareManagementError('failed');
        }
        links.push(link);
      }
      share.links = links.sort((a: UnusedShareLink, b: UnusedShareLink): number => b.createdAt - a.createdAt);
    }
    for (const item of row['members'] as Object[]) {
      const rawMember = recordOrEmpty(item), member = new ShareMember();
      member.id = validText(rawMember['memberId'], 128); member.name = validText(rawMember['displayName'], 128);
      member.status = readStr(rawMember, 'status'); member.note = validText(rawMember['note'], 160);
      member.running = Math.max(0, Math.min(100_000, Math.floor(readNum(rawMember, 'runningTasks', 0))));
      if (!member.id || !member.name || !['active', 'paused'].includes(member.status)) throw new ShareManagementError('failed');
      share.members.push(member);
    }
    for (const item of row['requests'] as Object[]) {
      const rawRequest = recordOrEmpty(item), request = new ShareRequest();
      request.id = validText(rawRequest['requestId'], 128); request.name = validText(rawRequest['displayName'], 128);
      request.linkId = readStr(rawRequest, 'linkId'); request.pairingCode = readStr(rawRequest, 'pairingCode');
      request.createdAt = Date.parse(readStr(rawRequest, 'createdAt'));
      if (!request.id || !request.name || !/^[0-9]{4}$/.test(request.pairingCode) || !Number.isFinite(request.createdAt)
        || (rawRequest['linkId'] !== undefined && !/^[a-f0-9]{64}$/.test(request.linkId))) throw new ShareManagementError('failed');
      share.requests.push(request);
    }
    share.requests.sort((a: ShareRequest, b: ShareRequest): number => a.createdAt - b.createdAt);
    shares.push(share);
  }
  return shares;
}
export class ShareProvider {
  id: string = '';
  name: string = '';
  connected: boolean = false;
  suspended: boolean = false;
  removed: boolean = false;
  remoteAllowed: boolean = false;
  poolAlias: boolean = false;
  claudeEmail: boolean = false;
  grouped: boolean = false;
}
export function phoneManageableProvider(id: string): boolean { return !id.startsWith('acp-plugin:'); }
export function parseShareProviders(payload: Object | undefined): ShareProvider[] {
  const raw = recordOrEmpty(payload);
  if (!Array.isArray(raw['providers'])) throw new ShareManagementError('failed');
  const providers: ShareProvider[] = [];
  for (const item of raw['providers'] as Object[]) {
    const row = recordOrEmpty(item), provider = new ShareProvider();
    provider.id = readStr(row, 'id'); provider.name = readStr(row, 'name');
    if (!provider.id || !phoneManageableProvider(provider.id)) continue;
    provider.connected = row['connected'] === true; provider.suspended = row['suspended'] === true;
    provider.removed = row['removed'] === true; provider.remoteAllowed = row['remoteInvocationEnabled'] === true;
    provider.poolAlias = row['subscriptionPoolAlias'] === true;
    const auth = recordOrEmpty(row['auth']);
    provider.claudeEmail = auth['method'] === 'oauth' && (auth['native'] === 'claude' || (row['source'] === 'builtin' && provider.id === 'anthropic'));
    const members = recordOrEmpty(row['group'])['members'];
    provider.grouped = Array.isArray(members) && members.length > 0;
    providers.push(provider);
  }
  return providers;
}
export function shareProviderGate(provider: ShareProvider | undefined, ready: boolean): string {
  if (!ready) return 'checking';
  if (provider === undefined || provider.removed) return 'missing';
  if (!provider.connected || provider.suspended) return 'disconnected';
  return provider.remoteAllowed ? 'ready' : 'invocation_off';
}
export class ShareLink {
  text: string = '';
  id: string = '';
  expiresAt: number = 0;
}
export function parseShareLink(reply: Object | undefined, receivedAt: number): ShareLink {
  const raw = recordOrEmpty(reply), result = recordOrEmpty(raw['result']);
  if (result['linkId'] === undefined) throw new ShareManagementError('needs_update');
  const link = new ShareLink(); link.text = readStr(result, 'link'); link.id = readStr(result, 'linkId');
  const expires = Date.parse(readStr(result, 'expiresAt')), respondedAt = readNum(raw, 'respondedAt', NaN);
  if (!link.text || link.text.length > 4096 || /\s/.test(link.text) || !/^[a-f0-9]{64}$/.test(link.id)
    || !Number.isFinite(expires) || !Number.isFinite(respondedAt)) throw new ShareManagementError('failed');
  link.expiresAt = receivedAt + Math.max(0, Math.min(SHARE_LINK_TTL, expires - respondedAt));
  return link;
}
export class ShareGroupMember {
  key: string = '';
  kind: string = '';
  label: string = '';
  ownerName: string = '';
  providerName: string = '';
  state: string = '';
  reason: string = '';
  running: number = 0;
  quotaExhausted: boolean = false;
  resetAt: number = 0;
  quotaDevice: string = '';
  quotaProvider: string = '';
}
export class ShareGroup {
  grouped: boolean = false;
  members: ShareGroupMember[] = [];
}
export function parseShareGroup(value: Object | undefined, host: string): ShareGroup {
  const raw = recordOrEmpty(value), group = new ShareGroup();
  if (!Array.isArray(raw['members']) || (raw['members'] as Object[]).length > 512) throw new ShareManagementError('failed');
  if (raw['config'] === null) return group;
  const config = recordOrEmpty(raw['config']);
  if (!Array.isArray(config['members']) || (config['members'] as Object[]).length > 512) throw new ShareManagementError('failed');
  group.grouped = true;
  const targets = new Map<string, ShareGroupMember>();
  for (const item of config['members'] as Object[]) {
    const row = recordOrEmpty(item), target = new ShareGroupMember();
    target.key = validText(row['key'], 512); target.kind = readStr(row, 'kind'); target.quotaProvider = validText(row['providerId'], 256);
    if (!target.key || !target.quotaProvider || !['local', 'device', 'share'].includes(target.kind)) throw new ShareManagementError('failed');
    target.quotaDevice = target.kind === 'local' ? host : target.kind === 'device' ? validText(row['agentDeviceId'], 128) : '';
    if (target.kind === 'device' && !target.quotaDevice) throw new ShareManagementError('failed');
    targets.set(target.key, target);
  }
  for (const item of raw['members'] as Object[]) {
    const row = recordOrEmpty(item), key = validText(row['key'], 512), member = targets.get(key);
    if (!key || !['local', 'device', 'share'].includes(readStr(row, 'kind'))
      || !['available', 'full', 'paused', 'cooling', 'offline', 'unavailable'].includes(readStr(row, 'state'))
      || (!validText(row['label'], 256) && !(row['kind'] === 'share' && row['label'] === ''))) throw new ShareManagementError('failed');
    if (member === undefined) continue;
    member.kind = readStr(row, 'kind'); member.label = readStr(row, 'label'); member.ownerName = validText(row['ownerName'], 128);
    member.providerName = validText(row['providerName'], 256); member.state = readStr(row, 'state'); member.reason = readStr(row, 'reason');
    member.running = Math.max(0, readNum(row, 'running', 0));
    member.quotaExhausted = typeof row['usageLimit'] === 'object' && row['usageLimit'] !== null && !Array.isArray(row['usageLimit']);
    member.resetAt = readNum(recordOrEmpty(row['usageLimit']), 'resetAtMs', 0);
    group.members.push(member);
  }
  return group;
}
export class ShareQuotaWindow {
  kind: string = '';
  label: string = '';
  remaining: number = 0;
  resetsAt: number = 0;
}
export class ShareQuotaAccount {
  state: string = '';
  windows: ShareQuotaWindow[] = [];
  balance: number | null = null;
  currency: string = '';
}
export function parseShareQuotas(value: Object | undefined): ShareQuotaAccount[] {
  const raw = recordOrEmpty(value);
  const entries = Array.isArray(raw['accounts']) && (raw['accounts'] as Object[]).length > 0 ? (raw['accounts'] as Object[]).slice(0, 32) : [raw];
  const accounts: ShareQuotaAccount[] = [];
  for (const item of entries) {
    const row = recordOrEmpty(item), account = new ShareQuotaAccount(); account.state = readStr(row, 'state');
    if (!['ready', 'unsupported', 'unavailable', 'offline', 'needs-update', 'unlimited'].includes(account.state) || !Array.isArray(row['windows'])) throw new ShareManagementError('failed');
    for (const entry of (row['windows'] as Object[]).slice(0, 32)) {
      const window = recordOrEmpty(entry), remaining = readNum(window, 'remainingPercent', NaN);
      const kind = readStr(window, 'kind');
      if (!['session', 'week', 'scoped'].includes(kind) || !Number.isFinite(remaining)) continue;
      const parsed = new ShareQuotaWindow(); parsed.kind = kind; parsed.label = validText(window['label'], 128);
      parsed.remaining = Math.min(100, Math.max(0, remaining)); parsed.resetsAt = readNum(window, 'resetsAt', 0); account.windows.push(parsed);
    }
    const balance = recordOrEmpty(row['balance']), remaining = readNum(balance, 'remaining', NaN), currency = readStr(balance, 'currency');
    if (Number.isFinite(remaining) && ['CNY', 'USD'].includes(currency)) { account.balance = remaining; account.currency = currency; }
    accounts.push(account);
  }
  return accounts;
}
export type ShareInvoke = (device: string, channel: string, args: Object[], current?: () => boolean) => Promise<Object | undefined>;
export function shareCommand(action: string | Record<string, Object>, provider: string = '', request: string = ''): Record<string, Object> {
  const command: Record<string, Object> = typeof action === 'string' ? { 'action': action } : action;
  if (provider) command['providerId'] = provider;
  if (request) command[action === 'revoke-link' ? 'linkId' : 'requestId'] = request;
  if (action === 'owned') { command['range'] = '7d'; command['includeUsage'] = false; }
  const envelope: Record<string, Object> = {}; envelope['action'] = 'manage-share'; envelope['command'] = command;
  return envelope;
}
export async function manageShare(invoke: ShareInvoke, device: string, action: string | Record<string, Object>, provider: string = '', request: string = '', current?: () => boolean): Promise<Object> {
  const reply = await invoke(device, 'provider-group:remote', [shareCommand(action, provider, request)], current);
  const raw = recordOrEmpty(reply);
  if (raw['result'] === undefined || !Number.isFinite(readNum(raw, 'respondedAt', NaN))) throw new ShareManagementError('failed');
  return reply as Object;
}
