import { HarmonyHttp } from '../../network/HarmonyHttp';
import { AppConfig } from '../../AppConfig';

export function authLocale(): string {
  return AppConfig.locale.startsWith('zh') ? 'zh-CN' : 'en';
}

export class LoginProviders {
  region: string = '';
  phone: boolean = false;
  email: boolean = false;
  required: string[] = [];
}

export class LoginMember {
  id: string = '';
  displayName: string = '';
  avatarUrl: string = '';
  email: string = '';
  orgName: string = '';
  passportId: string = '';
}

export class LoginOutcome {
  status: string = ''; // 'ok' | 'select_account' | 'binding_required' | 'sso_verification_required'
  accessToken: string = '';
  refreshToken: string = '';
  membershipKind: string = '';
  membershipId: string = '';
  displayName: string = '';
  avatarUrl: string = '';
  email: string = '';
  /** 后续登录需要确认账号时服务端给的票据 */
  accounts: LoginMember[] = [];
  passportId: string = '';
  orgName: string = '';
  accountToken: string = '';
  accountRefreshToken: string = '';
  signupTicket: string = '';
  targetMasked: string = '';
  bindType: string = '';
  bindTicket: string = '';
  loginTicket: string = '';
  newAccount: boolean = false;
}

export class AccountDeletionAvailability {
  available: boolean = false;
  channel: string = '';
  maskedTarget: string = '';
  manualAppleRevocationRequired: boolean = false;
}

export class AccountDeletionChallenge {
  challengeId: string = '';
  receiptToken: string = '';
  channel: string = '';
  maskedTarget: string = '';
  expiresAt: string = '';
}

export class AccountDeletionStatus {
  status: string = '';
  requestedAt: string = '';
  deleteAfter: string = '';
  processingAt: string = '';
  completedAt: string = '';
  cancelledAt: string = '';
}

export class AuthApiError extends Error {
  /** 认证服务返回的状态码或错误类型；'ok' 以外的 outcome 也算「需介入」。 */
  readonly code: string;

  retryAt: number = 0;
  readonly statusCode: number;

  constructor(code: string, message: string, statusCode: number = 0) {
    super(message);
    this.name = 'AuthApiError';
    this.code = code;
    this.statusCode = statusCode;
  }
}

export class AuthApi {
  private http: HarmonyHttp;

  constructor(http: HarmonyHttp = new HarmonyHttp()) { this.http = http; }

  async request(path: string, body?: Record<string, Object>, token?: string, timeout?: number): Promise<Record<string, Object>> {
    const headers: Record<string, string> = {};
    if (token) headers['Authorization'] = 'Bearer ' + token;
    const res = await this.http.requestJson(AppConfig.authApiBaseUrl + '/api/auth/' + path,
      body === undefined ? 'GET' : 'POST', headers, JSON.stringify(body), timeout, true);
    if (res.statusCode >= 300) {
      const error = this.responseError(res.body, res.statusCode, path);
      error.retryAt = res.retryAt ?? 0;
      throw error;
    }
    try {
      const value = JSON.parse(res.body) as Record<string, Object>;
      if (value && typeof value === 'object' && !Array.isArray(value)) return value;
    } catch (_) {}
    throw new AuthApiError('INVALID_RESPONSE', 'Invalid authentication response');
  }

  async profileAvatar(token: string, membershipId: string): Promise<string> {
    const headers: Record<string, string> = { 'Authorization': 'Bearer ' + token };
    const response = await this.http.requestJson(AppConfig.authApiBaseUrl + '/api/me', 'GET', headers, undefined, undefined, true);
    if (response.statusCode !== 200) throw this.responseError(response.body, response.statusCode, 'me');
    const profile = JSON.parse(response.body) as Record<string, Object>;
    const member = profile['membership'] as Record<string, Object>;
    return member && (!membershipId || member['id'] === membershipId) ? this.readString(member, 'avatarUrl').trim() : '';
  }

  async providers(): Promise<LoginProviders> {
    const raw = await this.request('providers');
    if (raw['region'] !== AppConfig.region) throw new AuthApiError('REGION_MISMATCH', 'REGION_MISMATCH');
    const providers = new LoginProviders();
    providers.region = AppConfig.region;
    providers.phone = raw['phone'] === true;
    providers.email = raw['email'] === true;
    const captcha = raw['captcha'] as Record<string, Object>;
    if (captcha && !Array.isArray(captcha['requiredFor'])) throw new AuthApiError('INVALID_RESPONSE', 'Invalid captcha');
    if (captcha) providers.required = captcha['requiredFor'] as string[];
    return providers;
  }

  async discoverEmail(email: string): Promise<void> {
    const result = await this.request('discovery', { 'email': email });
    const methods = result['methods'] as Record<string, Object>[];
    if (!Array.isArray(methods)) throw new AuthApiError('INVALID_RESPONSE', 'Invalid login methods');
    if (!methods.some((item: Record<string, Object>): boolean => item['type'] === 'email_code')) {
      throw new AuthApiError('EMAIL_UNAVAILABLE', 'EMAIL_UNAVAILABLE');
    }
  }

  async sent(path: string, input: Record<string, Object>): Promise<void> {
    const raw = await this.request(path, input);
    if (raw['status'] !== 'sent') throw new AuthApiError('INVALID_RESPONSE', 'INVALID_RESPONSE');
  }

  async requestCode(kind: string, identifier: string, captchaToken: string): Promise<void> {
    const input: Record<string, Object> = { 'locale': authLocale() };
    input[kind] = identifier;
    if (captchaToken) input['captchaToken'] = captchaToken;
    await this.sent(kind + '/request-code', input);
  }

  async verifyCode(kind: string, identifier: string, code: string, device: string): Promise<LoginOutcome> {
    const input: Record<string, Object> = { 'code': code, 'deviceId': device, 'clientType': AppConfig.clientType,
      'locale': authLocale(), 'capabilities': ['signup_confirmation_v1'] };
    input[kind] = identifier;
    return this.outcome(kind + '/verify-code', input);
  }

  async outcome(path: string, input: Record<string, Object>, token?: string): Promise<LoginOutcome> {
    return this.parseLoginOutcome(await this.request(path, input, token));
  }

  async refresh(refreshToken: string, deviceId: string): Promise<LoginOutcome> {
    return this.outcome('refresh', { 'refreshToken': refreshToken, 'deviceId': deviceId });
  }

  async getAccountDeletionAvailability(accessToken: string): Promise<AccountDeletionAvailability> {
    const headers: Record<string, string> = {};
    headers['Authorization'] = `Bearer ${accessToken}`;
    const res = await this.http.requestJson(
      `${AppConfig.authApiBaseUrl}/api/auth/account/deletion`,
      'GET',
      headers,
    );
    if (res.statusCode >= 300) {
      throw this.responseError(res.body, res.statusCode, 'account deletion');
    }
    let obj: Record<string, Object>;
    try {
      obj = JSON.parse(res.body) as Record<string, Object>;
    } catch (_) {
      throw new AuthApiError('INVALID_RESPONSE', 'account deletion response is not valid json');
    }
    const result = new AccountDeletionAvailability();
    result.available = obj['available'] === true;
    const verification = obj['verification'];
    if (verification !== undefined && verification !== null
      && typeof verification === 'object' && !Array.isArray(verification)) {
      const record = verification as Record<string, Object>;
      result.channel = this.readString(record, 'channel');
      result.maskedTarget = this.readString(record, 'maskedTarget');
    }
    result.manualAppleRevocationRequired = obj['manualAppleRevocationRequired'] === true;
    return result;
  }

  async requestAccountDeletionChallenge(accessToken: string): Promise<AccountDeletionChallenge> {
    const headers: Record<string, string> = {};
    headers['Authorization'] = `Bearer ${accessToken}`;
    const res = await this.http.requestJson(
      `${AppConfig.authApiBaseUrl}/api/auth/account/deletion/challenge`,
      'POST',
      headers,
      JSON.stringify({ locale: AppConfig.locale }),
    );
    if (res.statusCode >= 300) {
      throw this.responseError(res.body, res.statusCode, 'account deletion challenge');
    }
    let obj: Record<string, Object>;
    try {
      obj = JSON.parse(res.body) as Record<string, Object>;
    } catch (_) {
      throw new AuthApiError('INVALID_RESPONSE', 'account deletion challenge is not valid json');
    }
    const result = new AccountDeletionChallenge();
    result.challengeId = this.readString(obj, 'challengeId');
    result.receiptToken = this.readString(obj, 'receiptToken');
    result.channel = this.readString(obj, 'channel');
    result.maskedTarget = this.readString(obj, 'maskedTarget');
    result.expiresAt = this.readString(obj, 'expiresAt');
    if (result.challengeId.length === 0 || result.receiptToken.length === 0) {
      throw new AuthApiError('INVALID_RESPONSE', 'account deletion challenge is incomplete');
    }
    return result;
  }

  async confirmAccountDeletion(
    accessToken: string,
    challengeId: string,
    receiptToken: string,
    code: string,
  ): Promise<AccountDeletionStatus> {
    const headers: Record<string, string> = {};
    headers['Authorization'] = `Bearer ${accessToken}`;
    const res = await this.http.requestJson(
      `${AppConfig.authApiBaseUrl}/api/auth/account/deletion/confirm`,
      'POST',
      headers,
      JSON.stringify({
        challengeId,
        receiptToken,
        code,
        acknowledged: true,
      }),
    );
    if (res.statusCode >= 300) {
      throw this.responseError(res.body, res.statusCode, 'account deletion confirm');
    }
    let obj: Record<string, Object>;
    try {
      obj = JSON.parse(res.body) as Record<string, Object>;
    } catch (_) {
      throw new AuthApiError('INVALID_RESPONSE', 'account deletion status is not valid json');
    }
    return this.parseAccountDeletionStatus(obj);
  }

  /** 查询确认后保留的 receipt；该接口不再携带登录 token。 */
  async getAccountDeletionStatus(receiptToken: string): Promise<AccountDeletionStatus> {
    const res = await this.http.requestJson(
      `${AppConfig.authApiBaseUrl}/api/auth/account/deletion/status`,
      'POST',
      {},
      JSON.stringify({ receiptToken }),
    );
    if (res.statusCode >= 300) {
      throw this.responseError(res.body, res.statusCode, 'account deletion status');
    }
    let obj: Record<string, Object>;
    try {
      obj = JSON.parse(res.body) as Record<string, Object>;
    } catch (_) {
      throw new AuthApiError('INVALID_RESPONSE', 'account deletion status is not valid json');
    }
    return this.parseAccountDeletionStatus(obj);
  }

  parseLoginOutcome(obj: Record<string, Object>): LoginOutcome {
    const outcome = new LoginOutcome();
    if (obj['accounts'] !== undefined && !Array.isArray(obj['accounts'])) throw new AuthApiError('INVALID_RESPONSE', 'Invalid accounts');
    outcome.accounts = (obj['accounts'] as LoginMember[]) ?? [];
    outcome.accountToken = this.readString(obj, 'accountToken');
    outcome.accountRefreshToken = this.readString(obj, 'accountRefreshToken');
    outcome.signupTicket = this.readString(obj, 'signupTicket');
    outcome.targetMasked = this.readString(obj, 'targetMasked');
    outcome.bindType = this.readString(obj, 'bindType');
    outcome.bindTicket = this.readString(obj, 'bindTicket');
    const status = this.readString(obj, 'status');
    outcome.status = status;
    outcome.accessToken = this.readString(obj, 'accessToken');
    outcome.refreshToken = this.readString(obj, 'refreshToken');
    outcome.loginTicket = this.readString(obj, 'loginTicket');

    const membership = obj['membership'];
    if (membership && typeof membership === 'object') {
      const m = membership as Record<string, Object>;
      outcome.passportId = this.readString(m, 'passportId');
      outcome.orgName = this.readString(m, 'orgName');
      outcome.membershipKind = this.readString(m, 'kind');
      outcome.membershipId = this.readString(m, 'id');
      outcome.displayName = this.readString(m, 'displayName');
      outcome.avatarUrl = this.readString(m, 'avatarUrl');
      outcome.email = this.readString(m, 'email');
    }
    return outcome;
  }

  private parseAccountDeletionStatus(obj: Record<string, Object>): AccountDeletionStatus {
    const result = new AccountDeletionStatus();
    result.status = this.readString(obj, 'status');
    result.requestedAt = this.readString(obj, 'requestedAt');
    result.deleteAfter = this.readString(obj, 'deleteAfter');
    result.processingAt = this.readString(obj, 'processingAt');
    result.completedAt = this.readString(obj, 'completedAt');
    result.cancelledAt = this.readString(obj, 'cancelledAt');
    if (result.status !== 'pending' && result.status !== 'processing'
      && result.status !== 'completed' && result.status !== 'cancelled') {
      throw new AuthApiError('INVALID_RESPONSE', 'account deletion status is incomplete');
    }
    return result;
  }

  private responseError(body: string, statusCode: number, operation: string): AuthApiError {
    let code = `HTTP_${statusCode}`;
    let message = `${operation} ${statusCode}`;
    try {
      const obj = JSON.parse(body) as Record<string, Object>;
      const directCode = this.readString(obj, 'code');
      const directMessage = this.readString(obj, 'message');
      if (directCode.length > 0) code = directCode;
      if (directMessage.length > 0) message = directMessage;
      const nested = obj['error'];
      if (nested !== undefined && nested !== null && typeof nested === 'object'
        && !Array.isArray(nested)) {
        const error = nested as Record<string, Object>;
        const nestedCode = this.readString(error, 'code');
        const nestedMessage = this.readString(error, 'message');
        if (nestedCode.length > 0) code = nestedCode;
        if (nestedMessage.length > 0) message = nestedMessage;
      }
    } catch (_) {
    }
    return new AuthApiError(code, message, statusCode);
  }

  private readString(obj: Record<string, Object>, key: string): string {
    const v = obj[key];
    return typeof v === 'string' ? v : '';
  }
}
