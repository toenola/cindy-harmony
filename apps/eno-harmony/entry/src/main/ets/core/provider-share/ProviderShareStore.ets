import { PresenceSnapshot } from '../device-link/DlProtocol';
import { recordOrEmpty, readStr } from '../tasks/TaskModels';
import { ShareMember, UnusedShareLink, ShareInvoke, ShareProvider, ShareLink, ShareGroup, ShareQuotaAccount, ShareGroupMember, ShareRequest, OwnedProviderShare,
  ShareManagementError, SHARE_WATCH_WINDOW, manageShare, parseOwnedShares, parseShareProviders,
  parseShareLink, parseShareGroup, parseShareQuotas, shareProviderGate, shareError, shareWriteNotice, phoneManageableProvider } from './ProviderShareModels';

export interface ShareClock {
  now(): number;
  after(callback: () => void, delay: number): number;
  cancel(timer: number): void;
}
class RealShareClock implements ShareClock {
  now(): number { return Date.now(); }
  after(callback: () => void, delay: number): number { return setTimeout(callback, delay); }
  cancel(timer: number): void { clearTimeout(timer); }
}
export class ShareComputer {
  memberRevision: number = 0;
  id: string = '';
  name: string = '';
  online: boolean = false;
  loading: boolean = false;
  error: string = '';
  shares: OwnedProviderShare[] = [];
}
export class ShareQuotaReading {
  key: string = '';
  loading: boolean = true;
  error: string = '';
  accounts: ShareQuotaAccount[] = [];
}
/** Mobile sharing management lifecycle; secrets live only in this page-owned store. */
export class ProviderShareStore {
  computers: ShareComputer[] = [];
  device: string = '';
  providerId: string = '';
  label: string = '';
  providers: ShareProvider[] = [];
  catalogReady: boolean = false;
  catalogLoading: boolean = false;
  catalogError: string = '';
  share: OwnedProviderShare | null = null;
  sharesError: string = '';
  sharesLoaded: boolean = false;
  group: ShareGroup | null = null;
  groupError: string = '';
  quotas: ShareQuotaReading[] = [];
  link: ShareLink | null = null;
  private linkSeen: boolean = false;
  private memberRevision: number = 0;
  memberNotice: string = '';
  memberName: string = '';
  updatingMember: string = '';
  private revoked: Set<string> = new Set<string>();
  writing: boolean = false;
  notice: string = '';
  now: number = 0;
  private invoke: ShareInvoke;
  private changed: () => void;
  private clock: ShareClock;
  private scope: string = '';
  private signature: string = '';
  private visible: boolean = false;
  private ownerEpoch: number = 0;
  private selectionEpoch: number = 0;
  private detailFromPicker: boolean = false;
  private listInFlight: Map<string, Promise<void>> = new Map();
  private groupBusy: boolean = false;
  private quotaBusy: boolean = false;
  private tickBusy: boolean = false;
  private tickAgain: boolean = false;
  private lastGroup: number = -Infinity;
  private lastQuota: number = -Infinity;
  private watchUntil: number = 0;
  private timer: number = -1;
  private countdown: number = -1;
  private settled: Set<string> = new Set();
  constructor(invoke: ShareInvoke, changed: () => void, clock: ShareClock = new RealShareClock()) {
    this.invoke = invoke; this.changed = changed; this.clock = clock; this.now = clock.now();
  }
  configure(scope: string, visible: boolean, devices: PresenceSnapshot[]): void {
    const signature = JSON.stringify([scope, visible, devices.map((row: PresenceSnapshot): string =>
      JSON.stringify([row.deviceId, row.deviceName, row.selfName, row.online, row.remoteControlEnabled, row.platform]))]);
    if (signature === this.signature) return;
    this.signature = signature;
    if (scope !== this.scope) {
      this.ownerEpoch++; this.scope = scope; this.computers = []; this.listInFlight.clear(); this.close();
    }
    const previous = this.computers, activating = visible && !this.visible;
    this.visible = visible;
    this.computers = (scope ? devices : []).filter((row: PresenceSnapshot): boolean => row.remoteControlEnabled
      && !['ios', 'android', 'harmony', 'harmonyos'].includes(row.platform)).map((row: PresenceSnapshot): ShareComputer => {
      const computer = previous.find((entry: ShareComputer): boolean => entry.id === row.deviceId) ?? new ShareComputer();
      computer.id = row.deviceId; computer.name = row.deviceName || row.selfName || row.deviceId; computer.online = row.online;
      return computer;
    });
    if (this.device && !this.computers.some((row: ShareComputer): boolean => row.id === this.device)) this.close();
    this.now = this.clock.now(); this.changed();
    if (!visible) { this.stopTimers(); return; }
    if (!this.device && (activating || previous.length !== this.computers.length || this.computers.some((row: ShareComputer): boolean => row.shares.length === 0 && !row.error))) void this.refreshOverview();
    if (this.device && activating) {
      void this.loadCatalog(); this.lastGroup = -Infinity; this.lastQuota = -Infinity;
      if (this.providerId) { void this.tick(); this.startCountdown(); }
    }
  }
  async refreshOverview(): Promise<void> {
    const owner = this.ownerEpoch, selection = this.selectionEpoch;
    const queue = this.computers.filter((row: ShareComputer): boolean => row.online).map((row: ShareComputer): string => row.id);
    const worker = async (): Promise<void> => {
      while (this.visible && owner === this.ownerEpoch && selection === this.selectionEpoch) {
        const device = queue.shift(); if (device === undefined) return;
        await this.loadComputer(device);
      }
    };
    const workers: Promise<void>[] = [];
    const count = Math.min(4, queue.length);
    for (let index = 0; index < count; index++) workers.push(worker());
    await Promise.all(workers);
  }
  async loadComputer(device: string): Promise<void> {
    const existing = this.listInFlight.get(device);
    if (existing !== undefined) return existing;
    const computer = this.computers.find((row: ShareComputer): boolean => row.id === device);
    if (!this.visible || !this.scope || !computer?.online) return;
    const owner = this.ownerEpoch;
    computer.loading = true; computer.error = ''; this.changed();
    const revision = computer.memberRevision;
    const operation = (async (): Promise<void> => {
      try {
        const reply = recordOrEmpty(await manageShare(this.invoke, device, 'owned'));
        if (owner !== this.ownerEpoch || revision !== computer.memberRevision) return;
        computer.shares = parseOwnedShares(reply['result']);
      } catch (error) { if (owner === this.ownerEpoch) computer.error = shareError(error as Error); }
      finally {
        if (owner === this.ownerEpoch) { computer.loading = false; this.listInFlight.delete(device); this.changed(); }
      }
    })();
    this.listInFlight.set(device, operation); return operation;
  }
  rows(computer: ShareComputer): OwnedProviderShare[] {
    return computer.shares.filter((share: OwnedProviderShare): boolean => phoneManageableProvider(share.providerId)
      && (share.requests.length > 0 || share.members.length > 0 || (share.links?.length ?? 0) > 0)).sort((a: OwnedProviderShare, b: OwnedProviderShare): number =>
        Number(b.requests.length > 0) - Number(a.requests.length > 0) || a.label.localeCompare(b.label));
  }
  pick(device: string): void {
    this.close(); this.device = device; this.changed(); void this.loadCatalog();
  }
  open(device: string, provider: string, label: string): void {
    const fromPicker = this.device === device && !this.providerId;
    const providers = this.providers, ready = fromPicker && this.catalogReady;
    this.close(); this.device = device; this.providerId = provider; this.label = label; this.detailFromPicker = fromPicker;
    if (ready) { this.providers = providers; this.catalogReady = true; }
    this.changed(); if (!ready) void this.loadCatalog(); void this.tick();
  }
  close(): void {
    this.selectionEpoch++; this.detailFromPicker = false; this.stopTimers(); this.device = ''; this.providerId = ''; this.label = '';
    this.providers = []; this.catalogReady = false; this.catalogLoading = false; this.catalogError = '';
    this.share = null; this.sharesError = ''; this.sharesLoaded = false; this.group = null; this.groupError = ''; this.quotas = [];
    this.memberNotice = ''; this.updatingMember = ''; this.memberName = '';
    this.link = null; this.writing = false; this.notice = ''; this.watchUntil = 0;
    this.lastGroup = -Infinity; this.lastQuota = -Infinity;
    this.groupBusy = false; this.quotaBusy = false; this.tickBusy = false; this.tickAgain = false; this.revoked.clear(); this.settled.clear(); this.changed();
  }
  back(): void {
    if (this.providerId && this.detailFromPicker) {
      const device = this.device, providers = this.providers, ready = this.catalogReady;
      this.close(); this.device = device; this.providers = providers; this.catalogReady = ready; this.changed();
      if (!ready) void this.loadCatalog();
    } else { this.close(); if (this.visible) void this.refreshOverview(); }
  }
  dispose(): void { this.ownerEpoch++; this.visible = false; this.close(); this.computers = []; this.listInFlight.clear(); }
  provider(): ShareProvider | undefined { return this.providers.find((row: ShareProvider): boolean => row.id === this.providerId); }
  available(): boolean { return this.visible && this.computers.some((row: ShareComputer): boolean => row.id === this.device && row.online); }
  gate(): string { return this.available() ? shareProviderGate(this.provider(), this.catalogReady) : 'offline'; }
  shareable(): ShareProvider[] { return this.providers.filter((row: ShareProvider): boolean => !row.poolAlias && shareProviderGate(row, this.catalogReady) === 'ready'); }
  async loadCatalog(): Promise<void> {
    if (!this.visible || !this.device || this.catalogLoading) return;
    const owner = this.ownerEpoch, selection = this.selectionEpoch, device = this.device;
    this.catalogLoading = true; this.catalogReady = false; this.catalogError = ''; this.changed();
    try {
      const options: Record<string, Object> = {}; options['capabilities'] = ['provider-logo-kinds-v2', 'provider-picker-v1'];
      const reply = await this.invoke(device, 'maker:provider:list', [options]);
      if (!this.current(owner, selection)) return;
      this.providers = parseShareProviders(reply); this.catalogReady = true;
    } catch (error) { if (this.current(owner, selection)) this.catalogError = shareError(error as Error); }
    finally { if (this.current(owner, selection)) { this.catalogLoading = false; this.changed(); } }
  }
  async refreshDetail(): Promise<void> {
    this.lastGroup = -Infinity; this.lastQuota = -Infinity;
    await this.loadCatalog(); await this.tick();
  }
  private async loadOwned(): Promise<void> {
    if (!this.visible || !this.providerId) return;
    const owner = this.ownerEpoch, selection = this.selectionEpoch, device = this.device, provider = this.providerId;
    const revision = this.memberRevision;
    try {
      const reply = recordOrEmpty(await manageShare(this.invoke, device, 'owned'));
      if (!this.current(owner, selection) || revision !== this.memberRevision) return;
      const shares = parseOwnedShares(reply['result']);
      const found = shares.find((row: OwnedProviderShare): boolean => row.providerId === provider) ?? null;
      if (found?.links !== undefined) {
        found.links = found.links.filter((row: UnusedShareLink): boolean => !this.revoked.has(row.id));
      }
      const link = this.link;
      if (link !== null) {
        const present = found?.links?.some((row: UnusedShareLink): boolean => row.id === link.id);
        if (present) this.linkSeen = true;
        if (found?.requests.some((row: ShareRequest): boolean => row.linkId === link.id)
          || (this.linkSeen && present === false)) this.clearLink();
      }
      if (found !== null) found.requests = found.requests.filter((row: ShareRequest): boolean => !this.settled.has(row.id));
      this.share = found; this.sharesError = ''; this.sharesLoaded = true;
    } catch (error) { if (this.current(owner, selection) && revision === this.memberRevision) this.sharesError = shareError(error as Error); }
    finally { if (this.current(owner, selection)) { this.changed(); } }
  }
  private async loadGroup(): Promise<void> {
    if (this.groupBusy || !this.visible || !this.providerId) return;
    const owner = this.ownerEpoch, selection = this.selectionEpoch, device = this.device, provider = this.providerId;
    this.groupBusy = true;
    try {
      const request: Record<string, Object> = {}; request['action'] = 'view'; request['providerId'] = provider;
      const reply = await this.invoke(device, 'provider-group:remote', [request]);
      if (!this.current(owner, selection)) return;
      this.group = parseShareGroup(reply, device); this.groupError = ''; this.changed(); this.quotasIfDue();
    } catch (error) { if (this.current(owner, selection)) { this.groupError = shareError(error as Error); this.changed(); } }
    finally { if (this.current(owner, selection)) this.groupBusy = false; }
  }
  private quotasIfDue(): void {
    if (!this.visible || this.group === null || this.quotaBusy || this.clock.now() - this.lastQuota < 60_000) return;
    this.lastQuota = this.clock.now(); void this.loadQuotas(this.group);
  }
  private async loadQuotas(group: ShareGroup): Promise<void> {
    const owner = this.ownerEpoch, selection = this.selectionEpoch;
    const targets: ShareGroupMember[] = group.grouped ? group.members.filter((row: ShareGroupMember): boolean => row.quotaDevice.length > 0) : [];
    if (!group.grouped) { const own = new ShareGroupMember(); own.key = 'host'; own.quotaDevice = this.device; own.quotaProvider = this.providerId; targets.push(own); }
    const previous = this.quotas;
    this.quotas = targets.map((row: ShareGroupMember): ShareQuotaReading => {
      const reading = previous.find((entry: ShareQuotaReading): boolean => entry.key === row.key) ?? new ShareQuotaReading(); reading.key = row.key; return reading;
    });
    this.quotaBusy = true; this.changed();
    const worker = async (): Promise<void> => {
      while (this.visible && this.current(owner, selection)) {
        const target = targets.shift(); if (target === undefined) return;
        const reading = this.quotas.find((row: ShareQuotaReading): boolean => row.key === target.key) as ShareQuotaReading;
        try {
          const reply = recordOrEmpty(await manageShare(this.invoke, target.quotaDevice, 'quota-account', target.quotaProvider));
          if (!this.current(owner, selection)) return;
          reading.accounts = parseShareQuotas(reply['result']); reading.error = '';
        } catch (error) { if (this.current(owner, selection)) reading.error = shareError(error as Error); }
        finally { if (this.current(owner, selection)) { reading.loading = false; this.changed(); } }
      }
    };
    try {
      const workers: Promise<void>[] = [];
      const count = Math.min(3, targets.length);
      for (let index = 0; index < count; index++) workers.push(worker());
      await Promise.all(workers);
    }
    finally {
      if (this.current(owner, selection)) { this.quotaBusy = false; if (targets.length > 0) this.lastQuota = -Infinity; }
    }
  }
  private async tick(): Promise<void> {
    if (!this.visible || !this.providerId) return;
    if (this.tickBusy) { this.tickAgain = true; return; }
    const owner = this.ownerEpoch, selection = this.selectionEpoch;
    this.tickBusy = true;
    this.clock.cancel(this.timer); this.now = this.clock.now(); this.changed();
    if (this.now - this.lastGroup >= 15_000) { this.lastGroup = this.now; void this.loadGroup(); }
    await this.loadOwned();
    if (!this.current(owner, selection)) return;
    this.tickBusy = false;
    if (!this.visible) return;
    this.quotasIfDue();
    if (this.tickAgain) { this.tickAgain = false; void this.tick(); return; }
    this.timer = this.clock.after((): void => { void this.tick(); }, this.clock.now() < this.watchUntil ? 5000 : 15_000);
  }
  async createLink(): Promise<void> {
    if (this.writing || !this.visible || this.gate() !== 'ready') return;
    const owner = this.ownerEpoch, selection = this.selectionEpoch, device = this.device, provider = this.providerId;
    const current = (): boolean => this.current(owner, selection);
    this.writing = true; this.memberNotice = ''; this.linkSeen = false; this.link = null; this.notice = ''; this.changed();
    try {
      const reply = await manageShare(this.invoke, device, 'create-link', provider, '', current);
      if (!current()) return;
      this.link = parseShareLink(reply, this.clock.now()); this.now = this.clock.now();
      this.watchUntil = this.now + SHARE_WATCH_WINDOW; this.startCountdown();
    } catch (error) { if (current()) this.notice = shareWriteNotice(error as Error); }
    finally { if (current()) { this.writing = false; this.changed(); void this.tick(); } }
  }
  unusedLinks(): UnusedShareLink[] {
    return (this.share?.links ?? []).filter((row: UnusedShareLink): boolean => row.expiresAt > this.now);
  }
  private clearLink(): void {
    this.link = null;
    this.clock.cancel(this.countdown);
  }
  async revokeLink(id: string): Promise<void> {
    if (this.writing || !this.available() || !this.unusedLinks().some((row: UnusedShareLink): boolean => row.id === id)) return;
    const owner = this.ownerEpoch, selection = this.selectionEpoch;
    const current = (): boolean => this.current(owner, selection);
    this.writing = true; this.memberNotice = ''; this.notice = ''; this.changed();
    try {
      const reply = recordOrEmpty(await manageShare(this.invoke, this.device, 'revoke-link', '', id, current));
      if (!current()) return;
      if (recordOrEmpty(reply['result'])['ok'] !== true) throw new ShareManagementError('failed');
      this.revoked.add(id);
      if (this.share !== null) this.share.links = this.unusedLinks().filter((row: UnusedShareLink): boolean => row.id !== id);
      if (this.link?.id === id) this.clearLink();
      this.notice = 'revoked';
    } catch (error) {
      if (current()) this.notice = shareWriteNotice(error as Error);
    } finally {
      if (current()) { this.writing = false; this.changed(); void this.tick(); }
    }
  }
  async removeMember(member: ShareMember, confirm: () => Promise<boolean>): Promise<void> {
    const selection = this.selectionEpoch;
    if (await confirm() && selection === this.selectionEpoch) await this.setMember(member, 'remove');
  }

  async toggleMember(member: ShareMember): Promise<void> {
    await this.setMember(member, member.status === 'paused' ? 'resume' : 'pause');
  }

  private async setMember(member: ShareMember, status: string): Promise<void> {
    if (this.writing || !this.available() || !this.share?.members.some((row: ShareMember) => row.id === member.id)) return;
    const owner = this.ownerEpoch, selection = this.selectionEpoch, device = this.device;
    const current = (): boolean => this.current(owner, selection);
    const command: Record<string, Object> = { 'action': 'set-member', 'memberId': member.id, 'status': status };
    this.writing = true; this.updatingMember = member.id; this.notice = ''; this.memberNotice = ''; this.changed();
    try {
      const reply = recordOrEmpty(await manageShare(this.invoke, device, command, '', '', current));
      if (!current()) return;
      if (recordOrEmpty(reply['result'])['ok'] !== true) throw new ShareManagementError('failed');
      this.memberRevision++;
      const computer = this.computers.find((row: ShareComputer) => row.id === device);
      if (computer) computer.memberRevision++;
      const cached = computer?.shares.find((row: OwnedProviderShare) => row.providerId === this.providerId);
      for (const share of [this.share, cached]) {
        if (!share) continue;
        if (status === 'remove') {
          share.members = share.members.filter((row: ShareMember) => row.id !== member.id);
        } else {
          const target = share.members.find((row: ShareMember) => row.id === member.id);
          if (target) target.status = status === 'pause' ? 'paused' : 'active';
        }
      }
      this.memberName = member.note || member.name;
      this.memberNotice = status === 'remove' ? 'member_removed' : status === 'pause' ? 'member_paused' : 'member_resumed';
    } catch (error) {
      if (current()) this.memberNotice = shareWriteNotice(error as Error);
    } finally {
      if (current()) { this.updatingMember = ''; this.writing = false; this.changed(); void this.tick(); }
    }
  }
  async decide(request: ShareRequest, decision: string): Promise<void> {
    if (this.writing || !this.available() || !this.providerId || (decision === 'approve' && (!this.catalogReady || this.provider() === undefined))) return;
    const owner = this.ownerEpoch, selection = this.selectionEpoch, device = this.device;
    const current = (): boolean => this.current(owner, selection);
    this.writing = true; this.memberNotice = ''; this.notice = ''; this.changed();
    try {
      const reply = recordOrEmpty(await manageShare(this.invoke, device, decision, '', request.id, current));
      if (!current()) return;
      if (recordOrEmpty(reply['result'])['ok'] !== true) throw new ShareManagementError('failed');
      this.settled.add(request.id); this.notice = decision === 'approve' ? 'approved' : 'rejected';
    } catch (error) {
      if (!current()) return;
      const code = shareError(error as Error);
      if (code === 'gone') this.settled.add(request.id);
      this.notice = shareWriteNotice(error as Error);
    } finally {
      if (current()) {
        if (this.share !== null) this.share.requests = this.share.requests.filter((row: ShareRequest): boolean => !this.settled.has(row.id));
        this.writing = false; this.changed(); void this.tick();
      }
    }
  }
  private startCountdown(): void {
    this.clock.cancel(this.countdown); this.now = this.clock.now(); this.changed();
    if (this.visible && this.link !== null && this.link.expiresAt > this.now) {
      this.countdown = this.clock.after((): void => this.startCountdown(), this.link.expiresAt - this.now >= 3_600_000 ? 30_000 : 1000);
    }
  }
  private stopTimers(): void { this.clock.cancel(this.timer); this.clock.cancel(this.countdown); }
  private current(owner: number, selection: number): boolean { return owner === this.ownerEpoch && selection === this.selectionEpoch; }
}
