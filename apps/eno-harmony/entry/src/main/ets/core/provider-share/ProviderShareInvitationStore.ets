import { recordOrEmpty, readStr } from '../tasks/TaskModels';
import { ShareInvoke, shareError } from './ProviderShareModels';
import { ShareClock, ShareComputer, RealShareClock } from './ProviderShareStore';

const SHARE_STATUS_INTERVAL = 5000;
const SHARE_STATUS_GRACE = 60000;
const PROVIDER_GROUP_REMOTE_CHANNEL = 'provider-group:remote';

export interface ProviderShareInvitationPorts {
  computers: (current: () => boolean) => Promise<ShareComputer[]>;
  invoke: ShareInvoke;
  refreshCatalog: (device: string) => void;
  changed: () => void;
}

export class ProviderShareInvitationStore {
  kind: string = 'invalid';
  computers: ShareComputer[] = [];
  computer: ShareComputer = new ShareComputer();
  owner: string = '';
  provider: string = '';
  code: string = '';
  link: string = '';
  private ports: ProviderShareInvitationPorts;
  private clock: ShareClock;
  private active: () => boolean = (): boolean => false;
  private generation: number = 0;
  private revoked: Set<string> = new Set();
  private foreground: boolean = false;
  private timer: number = -1;
  private inFlight: boolean = false;
  private requestId: string = '';
  private deadline: number = 0;
  private nextCheck: number = 0;

  constructor(ports: ProviderShareInvitationPorts, clock: ShareClock = new RealShareClock()) {
    this.ports = ports;
    this.clock = clock;
  }

  start(link: string, current: () => boolean): void {
    this.stop();
    this.link = link;
    this.active = current;
    void this.retry();
  }

  stop(): void {
    this.generation++;
    this.active = (): boolean => false;
    this.clearTimer();
    this.revoked.clear();
    this.inFlight = false;
    this.link = '';
    this.requestId = '';
    this.code = '';
    this.owner = '';
    this.provider = '';
    this.computers = [];
    this.computer = new ShareComputer();
    this.kind = 'invalid';
  }

  present(kind: string): void { this.kind = kind; this.ports.changed(); }

  setForeground(foreground: boolean): void {
    this.foreground = foreground;
    if (!foreground) this.clearTimer();
    else if (this.kind === 'pending' && this.timer === -1 && !this.inFlight) this.arm();
  }

  revoke(device: string): void {
    this.revoked.add(device);
    if (!this.active() || this.computer.id !== device) return;
    if (this.kind === 'accepting' || this.kind === 'pending') {
      this.clearTimer();
      this.present('uncertain');
    } else if (this.kind === 'loading' || this.kind === 'preview') this.present('offline');
  }

  async retry(): Promise<void> {
    if (!this.active()) return;
    this.computer = new ShareComputer();
    this.present('loading');
    const generation = ++this.generation;
    try {
      const rows = await this.ports.computers((): boolean => this.current(generation));
      if (!this.current(generation)) return;
      this.computers = rows.filter((row: ShareComputer): boolean => !this.revoked.has(row.id));
      if (this.computers.length === 1) await this.preview(this.computers[0]);
      else this.present(this.computers.length > 0 ? 'choose' : 'offline');
    } catch (_) {
      if (this.current(generation)) this.present('failed');
    }
  }

  select(computer: ShareComputer): void {
    if (this.kind === 'choose' && this.active()) void this.preview(computer);
  }

  accept(): void {
    if (this.kind !== 'preview' || !this.foreground || !this.active()) return;
    this.present('accepting');
    void this.request('accept');
  }

  private async preview(computer: ShareComputer): Promise<void> {
    if (this.revoked.has(computer.id)) { this.present('offline'); return; }
    this.computer = computer;
    this.present('loading');
    await this.request('preview');
  }

  private async request(operation: string): Promise<void> {
    const generation = this.generation, device = this.computer.id;
    const current = (): boolean => this.current(generation) && !this.revoked.has(device);
    const command: Record<string, Object> = { 'action': 'receive-share', 'operation': operation, 'link': this.link };
    try {
      const reply = recordOrEmpty(await this.ports.invoke(device, PROVIDER_GROUP_REMOTE_CHANNEL, [command], current));
      if (!current()) return;
      const status = readStr(reply, 'status');
      if (status === 'member' || (operation === 'accept' && status === 'approved')) this.approved(device);
      else if (status === 'preview' && operation === 'preview' &&
        readStr(reply, 'owner').trim() && readStr(reply, 'provider').trim()) {
        this.owner = readStr(reply, 'owner');
        this.provider = readStr(reply, 'provider');
        this.present('preview');
      } else if (status === 'pending' && operation === 'accept') {
        const code = readStr(reply, 'pairingCode'), requestId = readStr(reply, 'requestId');
        const expiry = Date.parse(readStr(reply, 'expiresAt'));
        if (/^\d{4}$/.test(code) && requestId.length > 0 && requestId.length <= 128 && Number.isFinite(expiry)) {
          this.code = code;
          this.requestId = requestId;
          this.deadline = expiry + SHARE_STATUS_GRACE;
          this.nextCheck = this.clock.now() + SHARE_STATUS_INTERVAL;
          this.present('pending');
          this.arm();
        } else this.present('uncertain');
      } else if (status === 'self') this.present('self');
      else if (['invalid', 'expired', 'rejected', 'withdrawn'].includes(status)) this.present('invalid');
      else this.present(operation === 'accept' ? 'uncertain' : 'failed');
    } catch (error) {
      if (!current()) return;
      const code = shareError(error as Error);
      this.present(operation === 'accept' ? 'uncertain' : code === 'needs_update' ? 'update' : code === 'offline' ? 'offline' : 'failed');
    }
  }

  private arm(): void {
    this.clearTimer();
    if (!this.foreground || this.inFlight || !this.active()) return;
    const delay = Math.max(0, Math.min(this.nextCheck, this.deadline) - this.clock.now());
    this.timer = this.clock.after((): void => {
      this.timer = -1;
      void this.readStatus();
    }, delay);
  }

  private clearTimer(): void {
    this.clock.cancel(this.timer);
    this.timer = -1;
  }

  private async readStatus(): Promise<void> {
    if (!this.foreground || !this.active() || this.kind !== 'pending' || this.inFlight) return;
    if (this.clock.now() >= this.deadline) { this.present('uncertain'); return; }
    const generation = this.generation, device = this.computer.id;
    const current = (): boolean => this.current(generation) && !this.revoked.has(device);
    const command: Record<string, Object> = { 'action': 'receive-share', 'operation': 'status', 'requestId': this.requestId };
    this.inFlight = true;
    try {
      const reply = recordOrEmpty(await this.ports.invoke(device, PROVIDER_GROUP_REMOTE_CHANNEL, [command],
        (): boolean => current() && this.foreground && this.clock.now() < this.deadline));
      if (!current()) return;
      const status = readStr(reply, 'status');
      if (status === 'approved') this.approved(device);
      else if (['rejected', 'withdrawn', 'expired'].includes(status)) this.present('invalid');
      else if (status !== 'pending') this.present('uncertain');
      else this.nextCheck = this.clock.now() + SHARE_STATUS_INTERVAL;
    } catch (_) {
      if (current()) this.nextCheck = this.clock.now() + 3 * SHARE_STATUS_INTERVAL;
    } finally {
      if (this.current(generation)) {
        this.inFlight = false;
        if (this.kind === 'pending') this.arm();
      }
    }
  }

  private approved(device: string): void {
    this.present('approved');
    this.ports.refreshCatalog(device);
  }

  private current(generation: number): boolean { return generation === this.generation && this.active(); }
}
