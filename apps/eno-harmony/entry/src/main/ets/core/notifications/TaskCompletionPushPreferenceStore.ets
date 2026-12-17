/** 任务完成推送的本机用户 override；系统默认关闭，关闭时不落默认值。 */
import { common } from '@kit.AbilityKit';
import { PushRegistrationStore } from './PushRegistration';
import { SecureStore } from '../storage/SecureStore';

const PENDING_UNREGISTER = 'notifications.taskCompletionPush.pendingUnregister.v1';
const PUBLIC_KEY = 'notifications.taskCompletionPush.bridgePublicKey.v1';
const KEY = 'notifications.taskCompletionPush.enabled.v1';

export function parseTaskCompletionPushEnabled(raw: string): boolean {
  return raw === 'true';
}

export function serializeTaskCompletionPushEnabled(enabled: boolean): string {
  return enabled ? 'true' : '';
}

export class TaskCompletionPushPreferenceStore implements PushRegistrationStore {
  private readonly store: SecureStore = new SecureStore();
  private enabled: boolean = false;

  publicKey: string = '';
  pendingUnregister: boolean = false;

  async setPendingUnregister(value: boolean): Promise<void> {
    if (value) await this.store.set(PENDING_UNREGISTER, 'true');
    else await this.store.remove(PENDING_UNREGISTER);
    this.pendingUnregister = value;
  }

  async setPublicKey(value: string): Promise<void> {
    if (value) await this.store.set(PUBLIC_KEY, value);
    else await this.store.remove(PUBLIC_KEY);
    this.publicKey = value;
  }

  async init(context: common.Context): Promise<void> {
    await this.store.init(context);
    this.pendingUnregister = await this.store.get(PENDING_UNREGISTER, '') === 'true';
    this.publicKey = await this.store.get(PUBLIC_KEY, '');
    this.enabled = parseTaskCompletionPushEnabled(await this.store.get(KEY, ''));
  }

  readEnabled(): boolean {
    return this.enabled;
  }

  async setEnabled(enabled: boolean): Promise<void> {
    if (enabled === this.enabled) return;
    if (enabled) await this.store.set(KEY, serializeTaskCompletionPushEnabled(true));
    else await this.store.remove(KEY);
    this.enabled = enabled;
  }
}
