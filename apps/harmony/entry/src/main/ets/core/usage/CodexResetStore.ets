import { readNum, readObj, readStr, recordOrEmpty } from '../tasks/TaskModels';
import { invokeErrorCode } from '../device-link/InvokeError';

export function canControlCodexReset(agent: string, model: string, provider: string, remoteHostId: string,
  runsElsewhere: boolean, directSubscription: boolean): boolean {
  const wire = model.trim();
  return agent === 'codex' && !runsElsewhere && !remoteHostId.trim() && !provider.startsWith('sroute:')
    && (!provider || provider === 'openai' || directSubscription)
    && !/^(openai-codex|codex)\/.+/i.test(wire) && !wire.startsWith('chatgpt/') && !wire.startsWith('xai/');
}

export function resetPatch(settings: Record<string, Object>, key: string, value: boolean | number): Record<string, Object> {
  const patch: Record<string, Object> = {};
  patch[key] = value;
  if (key === 'enabled' && value && !settings['lowQuota'] && !settings['expiring']) patch['lowQuota'] = true;
  if (value === false && ((key === 'lowQuota' && !settings['expiring']) || (key === 'expiring' && !settings['lowQuota']))) {
    patch['enabled'] = false;
  }
  return patch;
}

export class CodexResetSnapshot {
  count: number = 0;
  counted: boolean = false;
  account: string = '';
  accountKey: string = '';
  key: string = '';
  expires: number = 0;
  auto: boolean = false;
  customized: boolean = false;
  settings: Record<string, Object> = {};
  constructor(raw: Record<string, Object>) {
    const account = readObj(raw, 'account'), auto = readObj(raw, 'autoUse');
    this.account = ['email', 'accountId', 'planType'].map((key: string): string => readStr(account, key))
      .filter((part: string): boolean => !!part).join(' · ');
    this.auto = !!raw['autoUse']; this.settings = readObj(auto, 'settings');
    this.accountKey = readStr(auto, 'accountKey'); this.customized = auto['customized'] === true;
    const offer = readObj(raw, 'resetOffer'), credits = readObj(raw, 'rateLimitResetCredits');
    this.counted = !!raw['rateLimitResetCredits'];
    this.count = Math.max(0, Math.floor(readNum(credits, 'availableCount', 0)));
    if (this.count > 0) this.key = readStr(offer, 'idempotencyKey');
    this.expires = readNum(offer, 'expiresAt', 0);
    if (!this.expires && Array.isArray(credits['credits'])) {
      for (const item of credits['credits'] as Object[]) {
        const row = recordOrEmpty(item), time = readNum(row, 'expiresAt', 0);
        if (row['status'] === 'available' && time > 0 && (!this.expires || time < this.expires)) this.expires = time;
      }
    }
  }
}

export type ResetInvoke = (channel: string, args: Object[]) => Promise<Object | undefined>;

export class CodexResetStore {
  snapshot: CodexResetSnapshot | null = null;
  busy: boolean = false;
  private retryKey: string = '';
  private provider: string;
  private invoke: ResetInvoke;
  private changed: (raw: Record<string, Object>) => void;
  constructor(provider: string, invoke: ResetInvoke, changed: (raw: Record<string, Object>) => void) {
    this.provider = provider || 'openai'; this.invoke = invoke; this.changed = changed;
  }
  private accept(raw: Record<string, Object>, accountKey: string = ''): void {
    const next = new CodexResetSnapshot(raw);
    if (((this.provider !== 'openai' || accountKey || raw['providerId']) && raw['providerId'] !== this.provider)
      || (accountKey && next.accountKey !== accountKey)) throw new Error('PRECONDITION_FAILED');
    this.snapshot = next; this.changed(raw);
  }
  async load(): Promise<void> {
    const args: Object[] = this.provider === 'openai' ? [] : [this.provider];
    this.accept(recordOrEmpty(await this.invoke('maker:usage:codex-rate-limits', args)));
  }
  async save(patch: Record<string, Object> | null): Promise<void> {
    const account = this.snapshot?.accountKey;
    if (!account || this.busy) return;
    this.busy = true;
    try {
      const args = JSON.parse(JSON.stringify([patch, account, this.provider])) as Object[];
      this.accept(recordOrEmpty(await this.invoke('maker:usage:codex-reset-auto-use', args)), account);
    } finally { this.busy = false; }
  }
  async reset(confirmedKey: string): Promise<string> {
    if (this.busy || !confirmedKey) return '';
    this.busy = true;
    try {
      if (this.snapshot?.key !== confirmedKey || (this.retryKey && this.retryKey !== confirmedKey)) {
        this.retryKey = ''; await this.load(); return 'reconfirm';
      }
      this.retryKey = confirmedKey;
      const args = this.provider === 'openai' ? [confirmedKey] : [confirmedKey, this.provider];
      const reply = recordOrEmpty(await this.invoke('maker:usage:codex-rate-limit-reset', args));
      if ((this.provider !== 'openai' || reply['providerId']) && reply['providerId'] !== this.provider) {
        throw new Error('PRECONDITION_FAILED');
      }
      this.retryKey = '';
      if (reply['rateLimits']) this.accept(readObj(reply, 'rateLimits'));
      else await this.load();
      return readStr(reply, 'outcome');
    } catch (err) {
      const error = err as Error;
      if (invokeErrorCode(error) !== 'PRECONDITION_FAILED' && !error.message.includes('PRECONDITION_FAILED')) throw error;
      this.retryKey = '';
      if (this.snapshot) this.snapshot.key = '';
      await this.load(); return 'reconfirm';
    } finally { this.busy = false; }
  }
}
