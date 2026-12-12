import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppConfig } from '../../AppConfig';
import { SecureStore } from '../storage/SecureStore';
import { AuthApi, AuthApiError, LoginMember, LoginOutcome } from './AuthApi';

export class SavedAccount {
  id: string = '';
  name: string = '';
  email: string = '';
  org: string = '';
  relay: string = '';
  passport: string = '';
  kind: string = '';
  resource: boolean = false;
}

class Directory {
  active: string = '';
  accounts: SavedAccount[] = [];
}

export class AccountSecrets {
  private query(key: string): asset.AssetMap {
    const query = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto('cindy.login.' + AppConfig.region + '.' + key));
    query.set(asset.Tag.REQUIRE_ATTR_ENCRYPTED, true);
    return query;
  }

  async write(key: string, value: string): Promise<void> {
    const request = this.query(key);
    request.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(value));
    request.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    request.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    request.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
    await asset.add(request);
  }

  async read(key: string): Promise<string> {
    const request = this.query(key);
    request.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const rows = await asset.query(request);
      return util.TextDecoder.create('utf-8').decodeToString(rows[0].get(asset.Tag.SECRET) as Uint8Array);
    } catch (error) {
      if ((error as BusinessError).code === asset.ErrorCode.NOT_FOUND) return '';
      throw error as Error;
    }
  }

  async remove(key: string): Promise<void> {
    try { await asset.remove(this.query(key)); } catch (error) {
      if ((error as BusinessError).code !== asset.ErrorCode.NOT_FOUND) throw error as Error;
    }
  }
}

export class AccountVault {
  private directory: Directory = new Directory();
  private store: SecureStore;
  private secrets: AccountSecrets;
  private key: string = 'auth.accounts.' + AppConfig.region;

  constructor(store: SecureStore, secrets: AccountSecrets = new AccountSecrets()) {
    this.store = store;
    this.secrets = secrets;
  }

  get accounts(): SavedAccount[] { return this.directory.accounts; }
  get active(): string { return this.directory.active; }

  async restore(): Promise<string> {
    const raw = await this.store.get(this.key, '');
    if (!raw) return '';
    this.directory = JSON.parse(raw) as Directory;
    return this.active ? this.secrets.read('member.' + this.active) : '';
  }

  async save(pair: LoginOutcome, relay: string): Promise<void> {
    if (!pair.membershipId || !pair.refreshToken || !pair.accessToken) throw new Error('INVALID_RESPONSE');
    const next = new Directory();
    next.active = pair.membershipId;
    next.accounts = this.accounts.slice();
    if (pair.accountRefreshToken && pair.passportId) {
      for (const member of pair.accounts) {
        if (next.accounts.some((row: SavedAccount): boolean => row.id === member.id)) continue;
        const linked = new SavedAccount();
        linked.id = member.id;
        linked.name = member.displayName;
        linked.email = member.email ?? '';
        linked.org = member.orgName ?? '';
        linked.passport = pair.passportId;
        next.accounts.push(linked);
      }
    }
    const previous = next.accounts.find((row: SavedAccount): boolean => row.id === pair.membershipId);
    const account = new SavedAccount();
    account.id = pair.membershipId;
    account.kind = pair.membershipKind;
    account.name = pair.displayName;
    account.email = pair.email;
    account.org = pair.orgName;
    account.passport = pair.accountRefreshToken ? pair.passportId : previous?.passport ?? '';
    account.resource = true;
    account.relay = relay || previous?.relay || '';
    next.accounts = [account].concat(next.accounts.filter((row: SavedAccount): boolean => row.id !== account.id));
    const newPassport = account.passport && !this.accounts.some((row: SavedAccount): boolean =>
      row.passport === account.passport);
    try {
      if (pair.accountRefreshToken && account.passport) {
        await this.secrets.write('passport.' + account.passport, pair.accountRefreshToken);
      }
      await this.secrets.write('member.' + account.id, pair.refreshToken);
      await this.store.set(this.key, JSON.stringify(next));
    } catch (error) {
      if (!previous?.resource) await this.secrets.remove('member.' + account.id);
      if (newPassport) await this.secrets.remove('passport.' + account.passport);
      throw error as Error;
    }
    this.directory = next;
  }

  async rememberRelay(relay: string): Promise<void> {
    const row = this.accounts.find((item: SavedAccount): boolean => item.id === this.active);
    if (!row) return;
    row.relay = relay;
    await this.store.set(this.key, JSON.stringify(this.directory));
  }

  async refreshMembers(api: AuthApi, device: string): Promise<void> {
    const passport = this.accounts.find((row: SavedAccount): boolean => row.id === this.active)?.passport;
    if (!passport) return;
    const secret = await this.secrets.read('passport.' + passport);
    if (!secret) throw new Error('SAVED_ACCOUNT_REAUTH_REQUIRED');
    const pair = await api.outcome('account/refresh', { 'accountRefreshToken': secret, 'deviceId': device });
    await this.secrets.write('passport.' + passport, pair.accountRefreshToken);
    const result = await api.request('account', undefined, pair.accountToken);
    const members = result['memberships'] as LoginMember[];
    const next = new Directory();
    next.active = this.active;
    next.accounts = this.accounts.filter((row: SavedAccount): boolean => row.resource || row.passport !== passport);
    for (const member of members) {
      if (next.accounts.some((row: SavedAccount): boolean => row.id === member.id)) continue;
      const row = new SavedAccount();
      row.id = member.id;
      row.name = member.displayName;
      row.email = member.email ?? '';
      row.org = member.orgName ?? '';
      row.passport = passport;
      next.accounts.push(row);
    }
    await this.store.set(this.key, JSON.stringify(next));
    this.directory = next;
  }

  async revocations(api: AuthApi, device: string, access: string): Promise<Array<() => Promise<void>>> {
    const actions: Array<() => Promise<void>> = [];
    if (access) actions.push(async (): Promise<void> => { await api.request('logout', {}, access); });
    const passports = new Set<string>();
    for (const row of this.accounts) {
      if (row.resource) {
        const token = await this.secrets.read('member.' + row.id);
        if (token) actions.push(async (): Promise<void> => {
          const pair = await api.refresh(token, device);
          await api.request('logout', {}, pair.accessToken);
        });
      }
      if (row.passport && !passports.has(row.passport)) {
        passports.add(row.passport);
        const token = await this.secrets.read('passport.' + row.passport);
        if (token) actions.push(async (): Promise<void> => {
          const pair = await api.outcome('account/refresh', { 'accountRefreshToken': token, 'deviceId': device });
          await api.request('account/logout', {}, pair.accountToken);
        });
      }
    }
    return actions;
  }

  async resolve(api: AuthApi, id: string, device: string): Promise<LoginOutcome> {
    const row = this.accounts.find((item: SavedAccount): boolean => item.id === id);
    if (!row) throw new Error('SAVED_ACCOUNT_REAUTH_REQUIRED');
    let pair: LoginOutcome | undefined;
    const refresh = row.resource ? await this.secrets.read('member.' + id) : '';
    if (refresh) {
      try { pair = await api.refresh(refresh, device); } catch (error) {
        if (!(error instanceof AuthApiError) || ![401, 403].includes(error.statusCode)
          || !['INVALID_REFRESH_TOKEN', 'REFRESH_TOKEN_EXPIRED', 'ACCOUNT_NOT_FOUND', 'ACCOUNT_DISABLED',
            'ACCOUNT_UNAVAILABLE', 'MEMBERSHIP_DISABLED'].includes(error.code)) throw error as Error;
      }
    }
    if (!pair) {
      const secret = row.passport ? await this.secrets.read('passport.' + row.passport) : '';
      if (!secret) throw new Error('SAVED_ACCOUNT_REAUTH_REQUIRED');
      const passport = await api.outcome('account/refresh', { 'accountRefreshToken': secret, 'deviceId': device });
      await this.secrets.write('passport.' + row.passport, passport.accountRefreshToken);
      const result = await api.request('account', undefined, passport.accountToken);
      const members = result['memberships'] as LoginMember[];
      if (!members.some((member: LoginMember): boolean => member.id === id)) throw new Error('MEMBERSHIP_DISABLED');
      pair = await api.outcome('account/exchange', { 'membershipId': id }, passport.accountToken);
    }
    if (pair.membershipId !== id) throw new Error('SAVED_ACCOUNT_MISMATCH');
    return pair;
  }

  async clear(): Promise<void> {
    const keys = new Set<string>();
    for (const row of this.accounts) {
      if (row.resource) keys.add('member.' + row.id);
      if (row.passport) keys.add('passport.' + row.passport);
    }
    await this.store.remove(this.key);
    this.directory = new Directory();
    for (const key of keys) await this.secrets.remove(key);
  }
}
