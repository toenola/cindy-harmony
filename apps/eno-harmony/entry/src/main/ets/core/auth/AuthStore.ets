import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AccountDeletionAvailability, AccountDeletionChallenge, AccountDeletionStatus,
  AuthApi, AuthApiError, LoginOutcome,
} from './AuthApi';
import { AccountSecrets, AccountVault, SavedAccount } from './AccountVault';
import { SecureStore } from '../storage/SecureStore';

const DOMAIN = 0x0000;
const TAG = 'CindyAuth';

const KEY_ACCESS = 'auth.accessToken';
const KEY_REFRESH = 'auth.refreshToken';
const KEY_DEVICE_ID = 'auth.deviceId';
const KEY_RELAY_USER_ID = 'auth.relayUserId';
const KEY_ACCOUNT_NAME = 'auth.accountName';
const KEY_ACCOUNT_EMAIL = 'auth.accountEmail';
const KEY_ACCOUNT_DELETION_RECEIPT = 'auth.accountDeletionReceipt';

export class AuthStore {
  private api: AuthApi;
  private store: SecureStore;
  private secrets: AccountSecrets;
  private vault: AccountVault;
  private loggingOut: boolean = false;
  private resumeAccount?: () => Promise<void>;

  constructor(store: SecureStore = new SecureStore(), secrets: AccountSecrets = new AccountSecrets(), api: AuthApi = new AuthApi()) {
    this.api = api;
    this.store = store;
    this.secrets = secrets;
    this.vault = new AccountVault(store, secrets);
  }

  get endingSession(): boolean { return this.loggingOut; }
  get accountSwitchInProgress(): boolean { return this.switching; }

  setResumeAccount(action: () => Promise<void>): void { this.resumeAccount = action; }

  private async migrateSecret(key: string): Promise<string> {
    const saved = await this.secrets.read(key);
    const legacy = await this.store.get(key, '');
    if (legacy) {
      if (!saved) await this.secrets.write(key, legacy);
      await this.store.remove(key).catch((): void => {});
    }
    return saved || legacy;
  }

  private async removeLegacy(): Promise<void> {
    for (const key of [KEY_ACCESS, KEY_REFRESH, KEY_RELAY_USER_ID, KEY_ACCOUNT_NAME, KEY_ACCOUNT_EMAIL]) {
      await this.store.remove(key).catch((): void => {});
    }
    for (const key of [KEY_ACCESS, KEY_REFRESH]) await this.secrets.remove(key).catch((): void => {});
  }
  private writing: Promise<void> = Promise.resolve();
  private switching: boolean = false;
  private deviceId: string = '';
  private accessToken: string = '';
  private refreshToken: string = '';
  /** relay hello-ack 的稳定账号 id；仅用于隔离可丢弃的本地列表快照。 */
  private relayUserId: string = '';
  /** 当前 membership 展示名；用于设置页账号头部，不参与鉴权。 */
  private accountName: string = '';
  /** 当前 membership 邮箱；用于设置页账号头部，不参与鉴权。 */
  private accountEmail: string = '';
  /** 注销确认后用于登录页查询状态的短期 receipt；普通登出会清除。 */
  private accountDeletionReceipt: string = '';
  /** 登录/登出账号代次；旧网络响应不得跨代写回新账号状态。 */
  private authEpoch: number = 0;
  /** 同一账号代次只允许一个 refresh 在途，避免并发 401 互相覆盖 token pair。 */
  private refreshInFlight: Promise<string | null> | undefined = undefined;
  private refreshInFlightEpoch: number = -1;
  /** 登录状态（UI 订阅用）。 */
  private listeners: Array<() => void> = [];
  beforeSessionEnd?: () => Promise<void>;
  private logoutCleanup: ((switching: boolean) => Promise<void>) | undefined = undefined;

  async init(context: common.Context): Promise<void> {
    await this.store.init(context);
  }

  /** 订阅变更；返回退订函数（页面 aboutToDisappear 调用）。 */
  onChanged(listener: () => void): () => void {
    this.listeners.push(listener);
    return () => {
      const idx = this.listeners.indexOf(listener);
      if (idx >= 0) {
        this.listeners.splice(idx, 1);
      }
    };
  }

  private notifyChanged(): void {
    for (const l of this.listeners) {
      l();
    }
  }

  setLogoutCleanup(cleanup: (switching: boolean) => Promise<void>): void {
    this.logoutCleanup = cleanup;
  }

  get isLoggedIn(): boolean {
    // 冷启动时 access 可能尚未刷新，但只要 refresh 仍在就应进入主流程，
    // 由首次网络请求统一换取新 access；两者都为空才是真正的未登录。
    return this.accessToken.length > 0 || this.refreshToken.length > 0;
  }

  get cacheAccountId(): string {
    return this.relayUserId;
  }

  private avatarRequests: Set<string> = new Set();
  private legacyAvatar: string = '';

  get avatarUrl(): string {
    if (!this.activeMembership) return this.legacyAvatar;
    return this.savedAccounts.find((row: SavedAccount): boolean => row.id === this.activeMembership)?.avatarUrl ?? '';
  }

  private async refreshAvatar(token: string): Promise<void> {
    const epoch = this.authEpoch;
    const owner = this.activeMembership || this.relayUserId;
    if (this.avatarRequests.has(owner)) return;
    const requests = this.avatarRequests;
    requests.add(owner);
    let avatar: string;
    try {
      avatar = await this.api.profileAvatar(token, this.activeMembership);
    } catch {
      requests.delete(owner);
      return;
    }
    if (!avatar) return;
    await this.serialize(async (): Promise<void> => {
      if (epoch !== this.authEpoch || avatar === this.avatarUrl) return;
      if (this.activeMembership) await this.vault.saveAvatar(avatar);
      else this.legacyAvatar = avatar;
      this.notifyChanged();
    });
  }

  get displayName(): string {
    return this.accountName;
  }

  get email(): string {
    return this.accountEmail;
  }

  get deletionReceipt(): string {
    return this.accountDeletionReceipt;
  }

  get sessionEpoch(): number {
    return this.authEpoch;
  }

  async ensureDeviceId(): Promise<string> {
    if (this.deviceId.length > 0) {
      return this.deviceId;
    }
    const existing = await this.store.get(KEY_DEVICE_ID, '');
    if (existing.length > 0) {
      this.deviceId = existing;
      return existing;
    }
    const next = util.generateRandomUUID();
    await this.store.set(KEY_DEVICE_ID, next);
    this.deviceId = next;
    hilog.info(DOMAIN, TAG, 'generated deviceId=%{public}s', next.slice(0, 8));
    return next;
  }

  /** 启动时恢复本地会话；返回 true = 有可恢复的登录凭据。 */
  async restoreSession(): Promise<boolean> {
    await this.ensureDeviceId();
    const saved = await this.vault.restore();
    if (saved) {
      await this.removeLegacy();
      this.refreshToken = saved;
      this.restoreProfile();
      this.accountDeletionReceipt = await this.migrateSecret(KEY_ACCOUNT_DELETION_RECEIPT);
      this.authEpoch++;
      this.notifyChanged();
      return true;
    }
    const access = await this.migrateSecret(KEY_ACCESS);
    const refresh = await this.migrateSecret(KEY_REFRESH);
    this.relayUserId = await this.store.get(KEY_RELAY_USER_ID, '');
    this.accountName = await this.store.get(KEY_ACCOUNT_NAME, '');
    this.accountEmail = await this.store.get(KEY_ACCOUNT_EMAIL, '');
    this.accountDeletionReceipt = await this.migrateSecret(KEY_ACCOUNT_DELETION_RECEIPT);
    // access 可能在上次进程退出前已被清空，但 refresh 仍然有效；必须恢复它，
    // 否则冷启动后的第一次 Device Link 会被误判为未登录。
    this.accessToken = access;
    this.refreshToken = refresh;
    if (access.length > 0 || refresh.length > 0) {
      this.authEpoch += 1;
      if (access) void this.refreshAvatar(access).catch((): void => {});
      this.notifyChanged();
      return true;
    }
    return false;
  }

  get savedAccounts(): SavedAccount[] { return this.vault.accounts; }
  get activeMembership(): string { return this.vault.active; }

  private restoreProfile(): void {
    const row = this.savedAccounts.find((item: SavedAccount): boolean => item.id === this.activeMembership);
    this.relayUserId = row?.relay ?? '';
    this.accountName = row?.name ?? '';
    this.accountEmail = row?.email ?? '';
  }

  private serialize(action: () => Promise<void>): Promise<void> {
    const next = this.writing.then(action);
    this.writing = next.catch((): void => {});
    return next;
  }

  async prepareAdditionalLogin(): Promise<void> {
    if (this.activeMembership || !this.isLoggedIn) return;
    if (!this.refreshToken || !await this.obtainRefresh() || !this.activeMembership) throw new Error('SAVED_ACCOUNT_REAUTH_REQUIRED');
  }

  async refreshAccounts(): Promise<void> {
    await this.serialize((): Promise<void> => this.vault.refreshMembers(this.api, this.deviceId));
  }

  async switchAccount(id: string): Promise<void> {
    if (this.switching || this.loggingOut) throw new Error('AUTH_SWITCH_IN_PROGRESS');
    if (id === this.activeMembership) return;
    const epoch = this.authEpoch;
    this.switching = true;
    try {
      await this.serialize(async (): Promise<void> => {
        const pair = await this.vault.resolve(this.api, id, this.deviceId);
        await this.activate(pair, epoch);
      });
    } finally { this.switching = false; }
  }

  async acceptLogin(pair: LoginOutcome, epoch: number): Promise<void> {
    if (pair.status !== 'ok' || this.switching || this.loggingOut) throw new Error('INVALID_AUTH_ACTION');
    this.switching = true;
    try {
      await this.serialize((): Promise<void> => this.activate(pair, epoch));
    } finally { this.switching = false; }
  }

  private async activate(pair: LoginOutcome, epoch: number): Promise<void> {
    if (epoch !== this.authEpoch) throw new Error('AUTH_FLOW_SUPERSEDED');
    const switching = this.isLoggedIn;
    try {
      if (switching) {
        await this.beforeSessionEnd?.();
        await this.logoutCleanup?.(true);
      }
      if (this.loggingOut || epoch !== this.authEpoch) throw new Error('AUTH_FLOW_SUPERSEDED');
      await this.vault.save(pair, '');
    } catch (error) {
      if (switching && !this.loggingOut) {
        this.authEpoch++;
        this.notifyChanged();
        try { await this.resumeAccount?.(); } catch (_) {}
      }
      throw error as Error;
    }
    this.authEpoch++;
    this.accessToken = pair.accessToken;
    this.refreshToken = pair.refreshToken;
    this.restoreProfile();
    this.accountDeletionReceipt = '';
    await this.removeLegacy();
    await this.secrets.remove(KEY_ACCOUNT_DELETION_RECEIPT).catch((): void => {});
    await this.store.remove(KEY_ACCOUNT_DELETION_RECEIPT).catch((): void => {});
    this.notifyChanged();
    void this.refreshAvatar(pair.accessToken).catch((): void => {});
  }

  async getAccessToken(): Promise<string | null> {
    if (this.accessToken.length > 0) {
      return this.accessToken;
    }
    if (this.refreshToken.length === 0) {
      return null;
    }

    return this.obtainRefresh();
  }

  private async obtainRefresh(): Promise<string | null> {
    const epoch = this.authEpoch;
    const existing = this.refreshInFlight;
    if (existing !== undefined && this.refreshInFlightEpoch === epoch) {
      return await existing;
    }
    const refreshToken = this.refreshToken;
    const operation = this.refreshAccessToken(refreshToken, epoch);
    this.refreshInFlight = operation;
    this.refreshInFlightEpoch = epoch;
    void operation.finally(() => {
      if (this.refreshInFlight === operation) {
        this.refreshInFlight = undefined;
        this.refreshInFlightEpoch = -1;
      }
    });
    return await operation;
  }

  private async refreshAccessToken(refreshToken: string, epoch: number): Promise<string | null> {
    try {
      await this.serialize(async (): Promise<void> => {
        if (this.authEpoch !== epoch || this.refreshToken !== refreshToken || this.loggingOut) return;
        const outcome = await this.api.refresh(refreshToken, await this.ensureDeviceId());
        if (this.activeMembership && outcome.membershipId !== this.activeMembership) throw new Error('SAVED_ACCOUNT_MISMATCH');
        const migrating = !this.activeMembership;
        if (migrating && this.avatarRequests.has(this.relayUserId)) this.avatarRequests.add(outcome.membershipId);
        const previousAvatar = this.avatarUrl;
        if (migrating && !outcome.avatarUrl) outcome.avatarUrl = this.legacyAvatar;
        await this.vault.save(outcome, this.relayUserId);
        this.accessToken = outcome.accessToken;
        this.refreshToken = outcome.refreshToken;
        this.restoreProfile();
        if (migrating) await this.removeLegacy();
        if (previousAvatar !== this.avatarUrl) this.notifyChanged();
        void this.refreshAvatar(outcome.accessToken).catch((): void => {});
      });
      return this.authEpoch === epoch ? this.accessToken : null;
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'refresh failed');
      return null;
    }
  }

  /**
   * 强制刷新 token（连接层收到 401 时调用）。清掉内存 access token 走 refresh；
   * 返回 null 表示 refresh 也失败（调用方保持重连退避，不主动登出）。
   */
  async forceRefreshToken(): Promise<string | null> {
    this.accessToken = '';
    return this.getAccessToken();
  }

  async getAccountDeletionAvailability(): Promise<AccountDeletionAvailability> {
    const token = await this.getAccessToken();
    if (token === null || token.length === 0) throw new AuthApiError('UNAUTHENTICATED', 'not signed in');
    return await this.api.getAccountDeletionAvailability(token);
  }

  async requestAccountDeletionChallenge(): Promise<AccountDeletionChallenge> {
    const token = await this.getAccessToken();
    if (token === null || token.length === 0) throw new AuthApiError('UNAUTHENTICATED', 'not signed in');
    const challenge = await this.api.requestAccountDeletionChallenge(token);
    this.accountDeletionReceipt = challenge.receiptToken;
    await this.secrets.write(KEY_ACCOUNT_DELETION_RECEIPT, this.accountDeletionReceipt);
    this.notifyChanged();
    return challenge;
  }

  async confirmAccountDeletion(
    challengeId: string,
    receiptToken: string,
    code: string,
  ): Promise<AccountDeletionStatus> {
    const token = await this.getAccessToken();
    if (token === null || token.length === 0) throw new AuthApiError('UNAUTHENTICATED', 'not signed in');
    return await this.api.confirmAccountDeletion(token, challengeId, receiptToken, code);
  }

  async getAccountDeletionStatus(): Promise<AccountDeletionStatus | null> {
    if (this.accountDeletionReceipt.length === 0) return null;
    return await this.api.getAccountDeletionStatus(this.accountDeletionReceipt);
  }

  async clearAccountDeletionReceipt(): Promise<void> {
    this.accountDeletionReceipt = '';
    await this.secrets.remove(KEY_ACCOUNT_DELETION_RECEIPT);
    await this.store.remove(KEY_ACCOUNT_DELETION_RECEIPT);
    this.notifyChanged();
  }

  /** 注销确认成功后清理本地会话，但保留 receipt 供登录页展示服务端状态。 */
  async completeAccountDeletion(): Promise<void> {
    await this.serialize((): Promise<void> => this.clearSession(true));
  }

  /**
   * hello-ack 到达后记住稳定账号 id。返回 true 表示账号作用域发生变化，调用方
   * 必须让旧请求/旧快照失效并重新拉取。
   */
  rememberRelayUserId(userId: string): boolean {
    if (userId.length === 0 || userId === this.relayUserId) return false;
    this.relayUserId = userId;
    this.authEpoch += 1;
    if (this.activeMembership) {
      const owner = this.activeMembership;
      void this.serialize(async (): Promise<void> => {
        if (owner === this.activeMembership) await this.vault.rememberRelay(userId);
      });
    } else void this.store.set(KEY_RELAY_USER_ID, userId);
    return true;
  }

  async logout(): Promise<void> {
    if (this.loggingOut) throw new Error('AUTH_LOGOUT_IN_PROGRESS');
    this.loggingOut = true;
    try {
      await this.serialize(async (): Promise<void> => {
        const actions = await this.vault.revocations(this.api, this.deviceId, this.accessToken)
          .catch((): Array<() => Promise<void>> => []);
        try { await this.clearSession(false); }
        finally { for (const revoke of actions) void revoke().catch((): void => {}); }
      });
    } finally { this.loggingOut = false; }
  }

  private async clearSession(preserveDeletionReceipt: boolean): Promise<void> {
    await this.beforeSessionEnd?.();
    this.authEpoch += 1;
    this.accessToken = '';
    this.refreshToken = '';
    this.avatarRequests = new Set();
    this.legacyAvatar = '';
    this.relayUserId = '';
    this.accountName = '';
    this.accountEmail = '';
    if (!preserveDeletionReceipt) this.accountDeletionReceipt = '';
    let failed = false;
    try { await this.logoutCleanup?.(false); } catch (_) { failed = true; }
    try { await this.vault.clear(); } catch (_) { failed = true; }
    const keys = [KEY_ACCESS, KEY_REFRESH, KEY_RELAY_USER_ID, KEY_ACCOUNT_NAME, KEY_ACCOUNT_EMAIL];
    if (!preserveDeletionReceipt) keys.push(KEY_ACCOUNT_DELETION_RECEIPT);
    for (const key of keys) {
      try { await this.store.remove(key); } catch (_) { failed = true; }
      if (key === KEY_ACCESS || key === KEY_REFRESH || key === KEY_ACCOUNT_DELETION_RECEIPT) {
        try { await this.secrets.remove(key); } catch (_) { failed = true; }
      }
    }
    this.notifyChanged();
    if (failed) throw new Error('ACCOUNT_CLEANUP_FAILED');
  }
}
