import { describe, expect, it } from '@ohos/hypium';
import { AuthStore } from '../main/ets/core/auth/AuthStore';
import { AccountSecrets, AccountVault } from '../main/ets/core/auth/AccountVault';
import { AuthApi, AuthApiError, LoginOutcome } from '../main/ets/core/auth/AuthApi';
import { captchaNavigation, captchaResponse, captchaUrl, legalLink, loginIdentifier, loginMethod, LoginFlow,
  phoneDigits } from '../main/ets/core/auth/LoginFlow';
import { effectiveLanguage } from '../main/ets/core/settings/AppAppearance';
import { SecureStore } from '../main/ets/core/storage/SecureStore';
import { HarmonyHttp, HttpMethod, HttpResponseData } from '../main/ets/network/HarmonyHttp';
import { AppConfig } from '../main/ets/AppConfig';

class DirectoryStore extends SecureStore {
  value: string = '';
  fail: boolean = false;
  async get(key: string, defaultValue: string): Promise<string> { return this.value; }
  async set(key: string, value: string): Promise<void> {
    if (this.fail) throw new Error('disk');
    this.value = value;
  }
  async remove(key: string): Promise<void> { this.value = ''; }
}

class Secrets extends AccountSecrets {
  data: Map<string, string> = new Map();
  async write(key: string, value: string): Promise<void> { this.data.set(key, value); }
  async read(key: string): Promise<string> { return this.data.get(key) ?? ''; }
  async remove(key: string): Promise<void> { this.data.delete(key); }
}

class AuthPreferences extends SecureStore {
  values: Map<string, string> = new Map();
  async get(key: string, fallback: string): Promise<string> { return this.values.get(key) ?? fallback; }
  async set(key: string, value: string): Promise<void> { this.values.set(key, value); }
  async remove(key: string): Promise<void> { this.values.delete(key); }
}

class LockedSecrets extends Secrets {
  locked: string = '';
  async remove(key: string): Promise<void> {
    if (key === this.locked) throw new Error('locked');
    await super.remove(key);
  }
}

class Requests extends HarmonyHttp {
  paths: string[] = [];
  inputs: string[] = [];
  replies: HttpResponseData[] = [];
  async requestJson(url: string, method: HttpMethod, headers: Record<string, string>, body?: string,
    timeoutMs?: number, privateEndpoint?: boolean): Promise<HttpResponseData> {
    this.paths.push(url.split('/api/auth/')[1]);
    this.inputs.push(body ?? '');
    expect(privateEndpoint).assertTrue();
    return this.replies.shift()!;
  }
}

function loginPair(id: string): LoginOutcome {
  const pair = new LoginOutcome();
  pair.status = 'ok';
  pair.membershipId = id;
  pair.refreshToken = 'mock-refresh-' + id;
  pair.accessToken = 'mock-access-' + id;
  return pair;
}

export default function v160AccountTests(): void {
  describe('V160Account', () => {
    it('keeps prior session and resumes the original owner when switching cleanup fails', 0, async () => {
      const store = new AuthPreferences();
      const secrets = new Secrets();
      const auth = new AuthStore(store, secrets);
      await auth.acceptLogin(loginPair('A'), 0);
      let resumed = '';
      auth.setResumeAccount(async (): Promise<void> => { resumed = auth.activeMembership; throw new Error('resume'); });
      auth.setLogoutCleanup(async (): Promise<void> => { throw new Error('disk'); });
      let failure = '';
      try { await auth.acceptLogin(loginPair('B'), auth.sessionEpoch); } catch (error) { failure = (error as Error).message; }
      expect(failure).assertEqual('disk');
      expect(resumed).assertEqual('A');
      expect(await auth.getAccessToken()).assertEqual('mock-access-A');
      expect(await new AccountVault(store, secrets).restore()).assertEqual('mock-refresh-A');
    });
    it('moves legacy credentials on cold start without losing an access-only session', 0, async () => {
      const store = new AuthPreferences();
      const secrets = new Secrets();
      await store.set('auth.deviceId', 'mock-device');
      await store.set('auth.accessToken', 'mock-access');
      const auth = new AuthStore(store, secrets);
      expect(await auth.restoreSession()).assertTrue();
      expect(store.values.has('auth.accessToken')).assertFalse();
      let rejected = false;
      try { await auth.prepareAdditionalLogin(); } catch (_) { rejected = true; }
      expect(rejected).assertTrue();
      expect(await auth.getAccessToken()).assertEqual('mock-access');
      await auth.acceptLogin(loginPair('B'), auth.sessionEpoch);
      expect(secrets.data.has('auth.accessToken')).assertFalse();
    });
    it('keeps a cleanup index until every secret is removed without restoring the signed-out owner', 0, async () => {
      const store = new AuthPreferences();
      const secrets = new LockedSecrets();
      const vault = new AccountVault(store, secrets);
      await vault.save(loginPair('A'), '');
      await vault.save(loginPair('B'), '');
      secrets.locked = 'member.B';
      let rejected = false;
      try { await vault.clear(); } catch (_) { rejected = true; }
      expect(rejected).assertTrue();
      expect(secrets.data.has('member.A')).assertFalse();
      expect(vault.active).assertEqual('');
      secrets.locked = '';
      expect(await new AccountVault(store, secrets).restore()).assertEqual('');
      expect(secrets.data.size).assertEqual(0);
    });
    it('rejects a second switch while an activation is queued', 0, async () => {
      const auth = new AuthStore(new AuthPreferences(), new Secrets());
      const activation = auth.acceptLogin(loginPair('B'), 0);
      let reason = '';
      try { await auth.switchAccount('A'); } catch (error) { reason = (error as Error).message; }
      await activation;
      expect(reason).assertEqual('AUTH_SWITCH_IN_PROGRESS');
    });
    it('clears a dangling active reference and rejects malformed directory data', 0, async () => {
      const store = new DirectoryStore();
      const vault = new AccountVault(store, new Secrets());
      await vault.save(loginPair('A'), '');
      const restored = new AccountVault(store, new Secrets());
      expect(await restored.restore()).assertEqual('');
      expect(restored.active).assertEqual('');
      store.value = '{}';
      let reason = '';
      try { await restored.restore(); } catch (error) { reason = (error as Error).message; }
      expect(reason).assertEqual('INVALID_ACCOUNT_DIRECTORY');
    });
    it('regionsChooseOnlyOfferedMethods', 0, () => {
      expect(loginMethod('global', true, true)).assertEqual('email');
      expect(loginMethod('cn', true, true)).assertEqual('phone');
      expect(loginMethod('cn', false, true)).assertEqual('email');
      expect(loginMethod('global', false, false)).assertEqual('');
      expect(loginIdentifier('email', '  A@Example.Org ')).assertEqual('a@example.org');
      expect(loginIdentifier('email', 'a@localhost')).assertEqual('');
      expect(loginIdentifier('email', 'a'.repeat(250) + '@ex.org')).assertEqual('');
      expect(loginIdentifier('phone', phoneDigits('+86 138-0000-0000'))).assertEqual('+8613800000000');
    });
    it('restrictsChallengeAndLegalOrigins', 0, () => {
      const url = captchaUrl('email', true);
      expect(captchaNavigation(url, true)).assertTrue();
      expect(captchaNavigation(url.split('?')[0] + '/other', true)).assertFalse();
      expect(captchaNavigation('https://challenges.cloudflare.com/frame', false)).assertTrue();
      expect(captchaNavigation('https://challenges.cloudflare.com.invalid/', false)).assertFalse();
      expect(captchaResponse('{"ok":true,"token":"mock"}') === undefined).assertTrue();
      expect(captchaResponse('{"type":"cindy-captcha","ok":false}')).assertEqual('');
      expect(captchaResponse('{"type":"cindy-captcha","ok":true,"token":"mock"}')).assertEqual('mock');
      expect(legalLink(true)).assertEqual(AppConfig.region === 'cn' ? 'https://cindy.cn/privacy' : 'https://cindy.app/privacy');
    });
    it('discoversEmailAndRechallengesOnlyOnce', 0, async () => {
      const http = new Requests();
      http.replies = [{ statusCode: 200, body: '{"methods":[{"type":"email_code"}]}' },
        { statusCode: 400, body: '{"code":"CAPTCHA_REQUIRED"}' },
        { statusCode: 400, body: '{"code":"CAPTCHA_INVALID"}' }];
      const flow = new LoginFlow(new AuthApi(http));
      let error = '';
      try { await flow.send('email', 'a@example.org', true, async () => 'mock', () => true); }
      catch (e) { if (e instanceof AuthApiError) error = e.code; }
      expect(error).assertEqual('CAPTCHA_INVALID');
      expect(http.paths.join(',')).assertEqual('discovery,email/request-code,email/request-code');
      expect(http.inputs[2].includes('"captchaToken":"mock"')).assertTrue();
    });
    it('cancelledChallengeNeverSendsCode', 0, async () => {
      const http = new Requests();
      http.replies = [{ statusCode: 200, body: `{"region":"${AppConfig.region}","email":true,"phone":false,"captcha":{"requiredFor":["email_request_code"]}}` }];
      const flow = new LoginFlow(new AuthApi(http));
      expect(await flow.initialize()).assertEqual('email');
      expect(await flow.send('email', 'a@example.org', false, async () => '', () => true)).assertFalse();
      expect(http.paths.length).assertEqual(1);
    });
    it('verifyAndSignupUseTicketAndDevice', 0, async () => {
      const http = new Requests();
      http.replies = [{ statusCode: 200, body: '{"status":"signup_required","signupTicket":"mock"}' },
        { statusCode: 200, body: '{"status":"binding_required","bindType":"phone"}' }];
      const flow = new LoginFlow(new AuthApi(http));
      const result = await flow.submit(new LoginOutcome(), 'email', 'a@example.org', '123456', 'device', '');
      expect(http.inputs[0].includes('signup_confirmation_v1')).assertTrue();
      expect((await flow.submit(result, 'email', '', '', 'device', '')).bindType).assertEqual('phone');
      expect(http.paths.join(',')).assertEqual('email/verify-code,signup');
      expect(http.inputs[1].includes('"signupTicket":"mock"')).assertTrue();
    });
    it('preservesPreviousAccountOnFailedDirectoryWrite', 0, async () => {
      const store = new DirectoryStore();
      const secrets = new Secrets();
      const vault = new AccountVault(store, secrets);
      await vault.save(loginPair('A'), 'ownerA');
      store.fail = true;
      let failed = false;
      const target = loginPair('B');
      target.passportId = 'new';
      target.accountRefreshToken = 'mock-passport';
      try { await vault.save(target, 'ownerB'); } catch (_) { failed = true; }
      expect(failed).assertTrue();
      expect(vault.active).assertEqual('A');
      expect(store.value.includes('mock-')).assertFalse();
      expect(secrets.data.size).assertEqual(1);
      const restored = new AccountVault(store, secrets);
      expect(await restored.restore()).assertEqual('mock-refresh-A');
      expect(restored.accounts[0].relay).assertEqual('ownerA');
    });
    it('neverActivatesMismatchedRefresh', 0, async () => {
      const vault = new AccountVault(new DirectoryStore(), new Secrets());
      await vault.save(loginPair('A'), 'ownerA');
      await vault.save(loginPair('B'), 'ownerB');
      const http = new Requests();
      http.replies = [{ statusCode: 200, body: '{"membership":{"id":"C"}}' }];
      let reason = '';
      try { await vault.resolve(new AuthApi(http), 'A', 'device'); } catch (e) { reason = (e as Error).message; }
      expect(reason).assertEqual('SAVED_ACCOUNT_MISMATCH');
      expect(vault.active).assertEqual('B');
    });
    it('normalizesSystemLanguage', 0, () => {
      expect(effectiveLanguage('zh-Hant-HK')).assertEqual('zh-TW');
      expect(effectiveLanguage('zh-Hans-TW')).assertEqual('zh-CN');
      expect(effectiveLanguage('pt_BR')).assertEqual('pt-BR');
      expect(effectiveLanguage('de-DE')).assertEqual('de');
    });
  });
}
