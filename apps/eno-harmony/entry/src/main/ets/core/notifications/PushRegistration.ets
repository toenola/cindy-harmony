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

export class PushRegistration {
  private relay?: PushRelay;
  private registered: string = '';
  private scope: string = '';
  private pending: Promise<void> = Promise.resolve();
  error: string = '';
  onChanged?: () => void;

  connect(relay: PushRelay): void {
    if (relay.scope !== this.scope) {
      this.registered = '';
      this.error = '';
    }
    this.scope = relay.scope;
    this.relay = relay;
  }

  offline(): void {
    this.relay = undefined;
  }

  async leave(): Promise<void> {
    const operation = this.sync(false, '', '');
    this.offline();
    await operation;
    this.registered = '';
    this.scope = '';
  }

  sync(active: boolean, token: string, publicKey: string): Promise<void> {
    const relay = this.relay;
    if (!relay) return this.pending;
    this.pending = this.pending.then(async (): Promise<void> => {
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
          this.registered = '';
          this.error = '';
        } else {
          const body = registration(relay.command, publicKey, token, relay.networkId, relay.deviceId, relay.variant);
          const result = JSON.parse(await relay.request('PUT', body)) as Record<string, Object>;
          if (!result['notificationKeys']) throw new Error('AGENT_NET_NOTIFICATION_SERVER_UPDATE_REQUIRED');
          this.registered = wanted;
          this.error = result['deliveryConfigured'] === false ? 'NOTIFICATION_PROVIDER_NOT_CONFIGURED' : '';
        }
      } catch (error) {
        const code = (error as Error).message;
        this.error = /^[A-Z][A-Z0-9_]{1,79}$/.test(code) ? code : 'PUSH_REGISTRATION_FAILED';
      }
      this.onChanged?.();
    });
    return this.pending;
  }
}
