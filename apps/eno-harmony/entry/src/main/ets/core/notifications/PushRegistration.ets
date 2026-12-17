import { registration } from './registration';

export class PushRelay {
  scope: string = '';
  networkId: string = '';
  deviceId: string = '';
  variant: string = '';
  command: (input: string) => string;
  request: (method: string, body: string) => Promise<string>;

  constructor(command: (input: string) => string, request: (method: string, body: string) => Promise<string>) {
    this.command = command;
    this.request = request;
  }
}

export interface PushRegistrationStore {
  publicKey: string;
  pendingUnregister: boolean;
  setPendingUnregister(value: boolean): Promise<void>;
  setPublicKey(value: string): Promise<void>;
}

export class PushRegistration {
  private store: PushRegistrationStore;
  private deleteToken: () => Promise<void>;
  private deleting?: Promise<boolean>;
  private leaving: boolean = false;
  private generation: number = 0;
  private relay?: PushRelay;
  private registered: string = '';
  private scope: string = '';
  private pending: Promise<void> = Promise.resolve();
  error: string = '';
  onChanged?: () => void;

  constructor(store: PushRegistrationStore, deleteToken: () => Promise<void>) {
    this.store = store;
    this.deleteToken = deleteToken;
  }

  async connect(relay: PushRelay): Promise<boolean> {
    if (relay.scope !== this.scope) {
      this.registered = '';
      this.error = '';
    }
    this.scope = relay.scope;
    this.relay = relay;
    if (this.leaving) return false;
    return await this.recover() && this.relay === relay && !this.leaving;
  }

  offline(): void {
    this.relay = undefined;
  }

  async recover(): Promise<boolean> {
    if (this.deleting) return this.deleting;
    if (!this.store.pendingUnregister) return true;
    this.deleting = this.revokeToken();
    try { return await this.deleting; }
    finally { this.deleting = undefined; }
  }

  private async revokeToken(): Promise<boolean> {
    try {
      await this.deleteToken();
      await this.store.setPendingUnregister(false);
      this.error = '';
      return true;
    } catch (error) {
      this.error = 'PUSH_TOKEN_DELETE_FAILED';
      return false;
    } finally { this.onChanged?.(); }
  }

  private async removeRegistration(): Promise<boolean> {
    const relay = this.relay;
    if (!relay) return false;
    let timer = -1;
    const timeout = new Promise<boolean>((resolve) => {
      timer = setTimeout((): void => resolve(false), 5000);
    });
    const remove = this.pending.then(async (): Promise<boolean> => {
      if (timer === -1) return false;
      await relay.request('DELETE', '');
      return true;
    });
    try { return await Promise.race([remove, timeout]); }
    catch (error) { return false; }
    finally { clearTimeout(timer); timer = -1; }
  }

  async leave(clearKey: boolean = false): Promise<void> {
    this.leaving = true;
    this.generation++;
    try {
      if (!this.store.publicKey) return;
      await this.store.setPendingUnregister(true);
      if (clearKey) await this.store.setPublicKey('');
      if (await this.removeRegistration()) {
        await this.store.setPendingUnregister(false);
        this.error = '';
      } else if (clearKey) await this.recover();
      else void this.recover();
    } finally {
      this.pending = Promise.resolve();
      this.registered = '';
      if (!clearKey) {
        this.offline();
        this.scope = '';
      }
      this.leaving = false;
    }
  }

  sync(active: boolean, token: string, publicKey: string): Promise<void> {
    const relay = this.relay;
    if (this.leaving || this.store.pendingUnregister || !relay) return Promise.resolve();
    const generation = this.generation;
    this.pending = this.pending.then(async (): Promise<void> => {
      if (generation !== this.generation) return;
      const wanted = active && token && publicKey ? JSON.stringify([token, publicKey]) : '';
      if (wanted === this.registered) {
        if (!wanted && this.error) {
          this.error = '';
          this.onChanged?.();
        }
        return;
      }
      try {
        if (!wanted) {
          await relay.request('DELETE', '');
          if (generation !== this.generation) return;
          this.registered = '';
          this.error = '';
        } else {
          const body = registration(relay.command, publicKey, token, relay.networkId, relay.deviceId, relay.variant);
          const result = JSON.parse(await relay.request('PUT', body)) as Record<string, Object>;
          if (generation !== this.generation) return;
          if (!result['notificationKeys']) throw new Error('AGENT_NET_NOTIFICATION_SERVER_UPDATE_REQUIRED');
          this.registered = wanted;
          this.error = result['deliveryConfigured'] === false ? 'NOTIFICATION_PROVIDER_NOT_CONFIGURED' : '';
        }
      } catch (error) {
        if (generation !== this.generation) return;
        const code = (error as Error).message;
        this.error = /^[A-Z][A-Z0-9_]{1,79}$/.test(code) ? code : 'PUSH_REGISTRATION_FAILED';
      }
      this.onChanged?.();
    });
    return this.pending;
  }
}
