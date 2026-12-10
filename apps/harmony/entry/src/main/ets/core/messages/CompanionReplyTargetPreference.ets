import { common } from '@kit.AbilityKit';
import { SecureStore } from '../storage/SecureStore';

const KEY = 'harmony.companion-reply-target.v1';

export class CompanionReplyTargetPreference {
  enabled: boolean = false;
  private readonly store: SecureStore = new SecureStore();
  private readonly listeners: Set<() => void> = new Set();
  private writes: Promise<void> = Promise.resolve();
  private changed: boolean = false;

  onChanged(listener: () => void): () => void {
    this.listeners.add(listener);
    return (): void => { this.listeners.delete(listener); };
  }

  async init(context: common.Context): Promise<void> {
    try {
      await this.store.init(context);
      const enabled = (await this.store.get(KEY, '')) === 'true';
      if (!this.changed) this.publish(enabled);
    } catch (_error) {}
  }

  save(enabled: boolean): void {
    this.changed = true;
    this.publish(enabled);
    this.writes = this.writes.then((): Promise<void> =>
      enabled ? this.store.set(KEY, 'true') : this.store.remove(KEY)).catch((): void => {});
  }

  private publish(enabled: boolean): void {
    if (enabled === this.enabled) return;
    this.enabled = enabled;
    this.listeners.forEach((listener): void => listener());
  }
}
