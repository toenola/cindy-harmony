import { describe, expect, it } from '@ohos/hypium';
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
  pair.membershipId = id;
  pair.refreshToken = 'mock-refresh-' + id;
  pair.accessToken = 'mock-access-' + id;
  return pair;
}

export default function v160AccountTests(): void {
  describe('V160Account', () => {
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
