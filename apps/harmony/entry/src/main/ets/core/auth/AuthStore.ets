import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AccountDeletionAvailability, AccountDeletionChallenge, AccountDeletionStatus,
  AuthApi, AuthApiError, LoginOutcome,
} from './AuthApi';
import { AccountVault, SavedAccount } from './AccountVault';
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
  private api: AuthApi = new AuthApi();
  private store: SecureStore = new SecureStore();
  private vault: AccountVault = new AccountVault(this.store);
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
      this.refreshToken = saved;
      this.restoreProfile();
      this.accountDeletionReceipt = await this.store.get(KEY_ACCOUNT_DELETION_RECEIPT, '');
      this.authEpoch++;
      this.notifyChanged();
      return true;
    }
    const access = await this.store.get(KEY_ACCESS, '');
    const refresh = await this.store.get(KEY_REFRESH, '');
    this.relayUserId = await this.store.get(KEY_RELAY_USER_ID, '');
    this.accountName = await this.store.get(KEY_ACCOUNT_NAME, '');
    this.accountEmail = await this.store.get(KEY_ACCOUNT_EMAIL, '');
    this.accountDeletionReceipt = await this.store.get(KEY_ACCOUNT_DELETION_RECEIPT, '');
    // access 可能在上次进程退出前已被清空，但 refresh 仍然有效；必须恢复它，
    // 否则冷启动后的第一次 Device Link 会被误判为未登录。
    this.accessToken = access;
    this.refreshToken = refresh;
    if (access.length > 0 || refresh.length > 0) {
      this.authEpoch += 1;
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
    if (!await this.forceRefreshToken()) throw new Error('SAVED_ACCOUNT_REAUTH_REQUIRED');
  }

  async refreshAccounts(): Promise<void> {
    await this.serialize((): Promise<void> => this.vault.refreshMembers(this.api, this.deviceId));
  }

  async switchAccount(id: string): Promise<void> {
    if (id === this.activeMembership || this.switching) return;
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
    if (pair.status !== 'ok' || this.switching) throw new Error('INVALID_AUTH_ACTION');
    this.switching = true;
    try {
      await this.serialize((): Promise<void> => this.activate(pair, epoch));
    } finally { this.switching = false; }
  }

  private async activate(pair: LoginOutcome, epoch: number): Promise<void> {
    if (epoch !== this.authEpoch) throw new Error('AUTH_FLOW_SUPERSEDED');
    const switching = this.isLoggedIn;
    await this.vault.save(pair, '');
    this.authEpoch++;
    this.accessToken = '';
    this.refreshToken = '';
    this.relayUserId = '';
    if (switching) await this.logoutCleanup?.(true);
    this.accessToken = pair.accessToken;
    this.refreshToken = pair.refreshToken;
    this.restoreProfile();
    this.accountDeletionReceipt = '';
    await this.store.remove(KEY_ACCOUNT_DELETION_RECEIPT);
    this.notifyChanged();
  }

  async getAccessToken(): Promise<string | null> {
    if (this.accessToken.length > 0) {
      return this.accessToken;
    }
    if (this.refreshToken.length === 0) {
      return null;
    }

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
      const outcome = await this.api.refresh(refreshToken, await this.ensureDeviceId());
      // refresh 响应是 tokenPair（accessToken/refreshToken/membership），没有 status 字段，
      // 与登录响应不同——成功只看 accessToken 非空。旧账号代次的回包不得写入新会话。
      if (this.authEpoch !== epoch || this.refreshToken !== refreshToken) {
        return null;
      }
      await this.serialize(async (): Promise<void> => {
        if (this.authEpoch !== epoch || this.refreshToken !== refreshToken) return;
        if (this.activeMembership && outcome.membershipId !== this.activeMembership) throw new Error('SAVED_ACCOUNT_MISMATCH');
        const migrating = !this.activeMembership;
        await this.vault.save(outcome, this.relayUserId);
        this.accessToken = outcome.accessToken;
        this.refreshToken = outcome.refreshToken;
        this.restoreProfile();
        if (migrating) {
          for (const key of [KEY_ACCESS, KEY_REFRESH, KEY_RELAY_USER_ID, KEY_ACCOUNT_NAME, KEY_ACCOUNT_EMAIL]) {
            await this.store.remove(key);
          }
        }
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
    await this.store.set(KEY_ACCOUNT_DELETION_RECEIPT, this.accountDeletionReceipt);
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
    await this.serialize(async (): Promise<void> => {
      const actions = await this.vault.revocations(this.api, this.deviceId, this.accessToken)
        .catch((): Array<() => Promise<void>> => []);
      await this.clearSession(false);
      for (const revoke of actions) void revoke().catch((): void => {});
    });
  }

  private async clearSession(preserveDeletionReceipt: boolean): Promise<void> {
    this.authEpoch += 1;
    this.accessToken = '';
    this.refreshToken = '';
    this.relayUserId = '';
    this.accountName = '';
    this.accountEmail = '';
    if (!preserveDeletionReceipt) this.accountDeletionReceipt = '';
    if (this.logoutCleanup !== undefined) {
      await this.logoutCleanup(false);
    }
    // 只清 token 等敏感信息，保留 deviceId（设备身份与服务端一致）。
    await this.vault.clear();
    if (preserveDeletionReceipt) {
      await this.store.remove(KEY_ACCESS);
      await this.store.remove(KEY_REFRESH);
      await this.store.remove(KEY_RELAY_USER_ID);
      await this.store.remove(KEY_ACCOUNT_NAME);
      await this.store.remove(KEY_ACCOUNT_EMAIL);
    } else {
      await this.store.clearSensitive();
    }
    this.notifyChanged();
  }
}
