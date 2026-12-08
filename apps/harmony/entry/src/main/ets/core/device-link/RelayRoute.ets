import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { AgentNetSocket, AgentNetSocketConfig } from './AgentNetSocket';
import { base64Url } from './AgentNetPairing';
import { transportModeProof } from './TransportModeProof';
import { AppConfig } from '../../AppConfig';
import { RelayMembershipStore } from './RelayMembershipStore';
import { LegacyRelayMembership } from './LegacyRelayPairing';
import { readStr, readObj, recordOrEmpty } from '../tasks/TaskModels';
import { normalizeRelayBaseUrl } from './RelayJoinLink';

export interface AgentNetRejection {
  code: string;
  message?: string;
}

const AGENT_NET_IDENTITY_REJECTION_CODES: string[] = [
  'AGENT_NET_UPGRADE_401', 'AGENT_NET_UPGRADE_403',
  'AGENT_NET_CLOSED_4401', 'AGENT_NET_CLOSED_4403', 'AGENT_NET_CLOSED_4410',
];

export class RelayRoute {
  static readonly instance: RelayRoute = new RelayRoute();
  private readonly store: RelayMembershipStore = new RelayMembershipStore();
  socket: AgentNetSocket | undefined;
  private encrypted: AgentNetSocketConfig | undefined;
  private owner: string = '';
  private revision: number = 0;
  private membership: LegacyRelayMembership | undefined;
  private parallel: LegacyRelayMembership | undefined;
  private loading: Promise<void> | undefined;
  private error: string = '';
  private dual: boolean = false;
  private identityRejection: AgentNetRejection | null = null;
  private readonly rejectionListeners: Set<(state: AgentNetRejection | null) => void> = new Set();
  private readonly rejoinListeners: Set<() => void> = new Set();

  get rejection(): AgentNetRejection | null { return this.identityRejection; }

  onRejectionChanged(listener: (state: AgentNetRejection | null) => void): () => void {
    this.rejectionListeners.add(listener);
    return (): void => { this.rejectionListeners.delete(listener); };
  }

  onRejoinRequested(listener: () => void): () => void {
    this.rejoinListeners.add(listener);
    return (): void => { this.rejoinListeners.delete(listener); };
  }

  rejoin(): boolean {
    if (!this.rejection || !this.encrypted) return false;
    const entry = this.rejoinListeners.values().next();
    if (entry.done) return false;
    entry.value();
    return true;
  }

  noteAgentNetIdentity(socket: AgentNetSocket, generation: number, code: string): void {
    if (this.socket !== socket || this.revision !== generation || !this.encrypted) return;
    if (code && !AGENT_NET_IDENTITY_REJECTION_CODES.includes(code)) return;
    this.setRejection(code);
  }

  private setRejection(code: string): void {
    if ((this.identityRejection?.code ?? '') === code) return;
    this.identityRejection = code ? { code } : null;
    this.rejectionListeners.forEach((listener: (state: AgentNetRejection | null) => void): void => {
      listener(this.identityRejection);
    });
  }

  /** Agent-Net signing identity (certificate device ID and raw signing seed) for transport-mode proofs, in both modes. */
  private proofDeviceId: string = '';
  private proofSeed: string = '';
  get canToggleEncryption(): boolean { return this.dual; }

  get agentNet(): AgentNetSocketConfig | undefined { return this.encrypted; }
  get custom(): boolean { return this.membership !== undefined || this.encrypted !== undefined; }
  get legacy(): LegacyRelayMembership | undefined { return this.membership; }
  /** The relay's V1 membership while Agent-Net carries the primary connection. */
  get parallelLegacy(): LegacyRelayMembership | undefined { return this.parallel; }
  get generation(): number { return this.revision; }
  get issue(): string { return this.error; }
  get apiBase(): string { return this.membership?.baseUrl ?? this.encrypted?.baseUrl ?? AppConfig.deviceLinkApiBaseUrl; }
  get wsUrl(): string { return this.custom
    ? this.apiBase.replace(/^http/, 'ws') + (this.encrypted ? '/api/agent-net/ws' : '/api/device-link/ws')
    : AppConfig.deviceLinkWsUrl; }

  cacheScope(accountId: string): string {
    return this.custom ? JSON.stringify([accountId, this.apiBase, this.membership?.relayId ?? this.encrypted?.relayId]) : accountId;
  }

  async prepare(accountId: string): Promise<void> {
    if (this.owner === accountId) {
      if (this.loading) await this.loading;
      if (this.error) throw new Error(this.error);
      return;
    }
    this.reset();
    if (!accountId) return;
    this.owner = accountId;
    const revision = this.revision;
    const guard = (): void => {
      if (revision !== this.revision || this.owner !== accountId) throw new Error('RELAY_ACCOUNT_CHANGED');
    };
    const operation = this.load(accountId, guard);
    this.loading = operation;
    try {
      await operation;
    } finally {
      if (this.loading === operation) this.loading = undefined;
    }
  }

  private async load(accountId: string, guard: () => void): Promise<void> {
    try {
      const value = await this.store.read(AppConfig.region, accountId, guard);
      guard();
      if (value === null) return;
      const data = recordOrEmpty(JSON.parse(value) as Object);
      this.dual = data['agentNet'] !== undefined;
      if (data['version'] !== 1) throw new Error('RELAY_STORED_MEMBERSHIP_INVALID');
      if (data['mode'] === 'agent-net') {
        const raw = readObj(data, this.dual ? 'agentNet' : 'membership');
        const config = new AgentNetSocketConfig();
        config.accountId = accountId;
        config.name = readStr(readObj(data, 'membership'), 'name');
        config.baseUrl = readStr(data, 'baseUrl');
        config.seed = readStr(raw, 'seed');
        config.rootPublicKey = readStr(raw, 'rootPublicKey');
        config.certificate = readObj(raw, 'certificate');
        config.deviceId = readStr(data, 'deviceId');
        config.relayId = readStr(raw, 'networkId').replace(/^private:/, '');
        if (!config.baseUrl || normalizeRelayBaseUrl(config.baseUrl) !== config.baseUrl || !config.relayId
          || config.certificate['subject'] !== accountId || config.certificate['deviceId'] !== config.deviceId
          || !/^[A-Za-z0-9_-]{43}$/.test(config.seed) || !/^[A-Za-z0-9_-]{43}$/.test(config.rootPublicKey)) {
          throw new Error('RELAY_STORED_MEMBERSHIP_INVALID');
        }
        this.encrypted = config;
        this.proofDeviceId = config.deviceId;
        this.proofSeed = config.seed;
        // As Mobile with Agent-Net on and the relay's V1 membership kept: a parallel Device Link connection.
        if (this.dual) this.parallel = this.legacyMembership(data);
        return;
      }
      if (data['mode'] !== 'legacy') throw new Error('RELAY_STORED_MEMBERSHIP_INVALID');
      const membership = this.legacyMembership(data);
      this.membership = membership;
      // As Mobile's route signing: only an Agent-Net membership of this same relay and owner signs the "off" statement.
      const agentNet = readObj(data, 'agentNet');
      if (this.dual && readStr(agentNet, 'networkId') === 'private:' + membership.relayId
        && readStr(agentNet, 'rootPublicKey') === membership.ownerPublicKey
        && /^[A-Za-z0-9_-]{43}$/.test(readStr(agentNet, 'seed'))) {
        this.proofDeviceId = membership.deviceId;
        this.proofSeed = readStr(agentNet, 'seed');
      }
    } catch (error) {
      guard();
      this.error = error instanceof Error ? error.message : 'RELAY_MEMBERSHIP_UNAVAILABLE';
      throw new Error(this.error);
    }
  }

  private legacyMembership(data: Record<string, Object>): LegacyRelayMembership {
    const raw = readObj(data, 'membership');
    const membership = new LegacyRelayMembership();
    membership.baseUrl = readStr(data, 'baseUrl');
    membership.relayId = readStr(raw, 'relayId');
    membership.deviceId = readStr(raw, 'deviceId');
    membership.name = readStr(raw, 'name');
    membership.seed = readStr(raw, 'seed');
    membership.credential = readStr(raw, 'credential');
    membership.ownerPublicKey = readStr(raw, 'ownerPublicKey');
    if (!membership.baseUrl || normalizeRelayBaseUrl(membership.baseUrl) !== membership.baseUrl
      || raw['baseUrl'] !== membership.baseUrl || data['deviceId'] !== membership.deviceId
      || !membership.relayId || !membership.deviceId
      || !/^[A-Za-z0-9_-]{43}$/.test(membership.seed)
      || !/^[A-Za-z0-9_-]{43}$/.test(membership.credential)
      || !/^[A-Za-z0-9_-]{43}$/.test(membership.ownerPublicKey)) throw new Error('RELAY_STORED_MEMBERSHIP_INVALID');
    return membership;
  }

  reset(): void {
    this.socket?.terminate();
    this.socket = undefined;
    this.revision += 1;
    this.owner = '';
    this.membership = undefined;
    this.parallel = undefined;
    this.encrypted = undefined;
    this.loading = undefined;
    this.error = '';
    this.dual = false;
    this.proofDeviceId = '';
    this.proofSeed = '';
    this.setRejection('');
  }

  /**
   * Mobile's mobileAgentNetTransportProof for a link-open: "on" while this relay's Agent-Net switch is on.
   * Agent-Net certificates use the raw seed as signing key (engine legacySigning), as Mobile's route signing seed.
   */
  transportProof(peer: string, requestId: string): Record<string, Object> | undefined {
    if (!this.proofSeed) return undefined;
    const der = new Uint8Array(48);
    let seed: Uint8Array | undefined;
    try {
      seed = new util.Base64Helper().decodeSync(this.proofSeed.replace(/-/g, '+').replace(/_/g, '/') + '=');
      der.set(new Uint8Array([48, 46, 2, 1, 0, 48, 5, 6, 3, 43, 101, 112, 4, 34, 4, 32]));
      der.set(seed, 16);
      const key = cryptoFramework.createAsyKeyGenerator('Ed25519').convertKeySync(null, { data: der });
      const signer = cryptoFramework.createSign('Ed25519');
      signer.initSync(key.priKey);
      return transportModeProof(this.proofDeviceId, peer, requestId, this.encrypted !== undefined, Date.now(),
        (payload: string): string => base64Url(signer.signSync({ data: new util.TextEncoder().encodeInto(payload) }).data));
    } catch (_error) {
      return undefined;
    } finally {
      seed?.fill(0);
      der.fill(0);
    }
  }

  async setEncryption(accountId: string, enabled: boolean): Promise<void> {
    const generation = this.revision;
    const guard = (): void => {
      this.assertGeneration(generation);
      if (this.owner !== accountId) throw new Error('RELAY_ACCOUNT_CHANGED');
    };
    guard();
    if (!this.dual) throw new Error('RELAY_ROUTE_UNAVAILABLE');
    const value = await this.store.read(AppConfig.region, accountId, guard);
    if (!value) throw new Error('RELAY_MEMBERSHIP_UNAVAILABLE');
    const data = recordOrEmpty(JSON.parse(value) as Object);
    if (!data['agentNet'] || !readStr(readObj(data, 'membership'), 'credential')) throw new Error('RELAY_ROUTE_UNAVAILABLE');
    data['mode'] = enabled ? 'agent-net' : 'legacy';
    await this.store.save(AppConfig.region, accountId, JSON.stringify(data), guard);
  }

  async official(accountId: string): Promise<void> {
    const revision = this.revision;
    await this.store.remove(AppConfig.region, accountId, (): void => {
      if (revision !== this.revision) throw new Error('RELAY_ACCOUNT_CHANGED');
    });
    this.reset();
  }

  authorization(officialToken: string): string {
    if (this.error || this.loading || this.encrypted) throw new Error('RELAY_ROUTE_UNAVAILABLE');
    return this.membership ? 'CindyRelay ' + this.membership.credential : 'Bearer ' + officialToken;
  }

  assertGeneration(generation: number): void {
    if (this.revision !== generation || this.error) throw new Error('RELAY_ROUTE_CHANGED');
  }
}
