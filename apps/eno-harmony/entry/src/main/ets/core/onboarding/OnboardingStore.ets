import { SecureStore } from '../storage/SecureStore';

const STORAGE_PREFIX = 'onboarding.v1.';
const ELIGIBLE = 'eligible';
const COMPLETED = 'completed';

export class OnboardingStore {
  private readonly storage: SecureStore;
  private readonly records: Map<string, string> = new Map();

  constructor(storage: SecureStore) { this.storage = storage; }

  private async read(account: string): Promise<string> {
    const cached = this.records.get(account);
    if (cached !== undefined) return cached;
    let record = '';
    try { record = await this.storage.get(STORAGE_PREFIX + account, ''); } catch (_) {}
    this.records.set(account, record);
    return record;
  }

  private async write(account: string, record: string): Promise<void> {
    this.records.set(account, record);
    try { await this.storage.set(STORAGE_PREFIX + account, record); } catch (_) {}
  }

  async eligible(account: string): Promise<boolean> {
    return account.length > 0 && await this.read(account) === ELIGIBLE;
  }

  async markEligible(account: string): Promise<void> {
    if (!account || await this.read(account)) return;
    await this.write(account, ELIGIBLE);
  }

  async complete(account: string): Promise<void> {
    if (account) await this.write(account, COMPLETED);
  }
}
