import { AppConfig } from '../../AppConfig';
import { authLocale, AuthApi, AuthApiError, LoginOutcome } from './AuthApi';

export function legalLink(privacy: boolean): string {
  return (AppConfig.region === 'global' ? 'https://cindy.app' : 'https://cindy.cn') + (privacy ? '/privacy' : '/terms');
}

export function loginMethod(region: string, phone: boolean, email: boolean): string {
  if (region === 'global') return email ? 'email' : phone ? 'phone' : '';
  return phone ? 'phone' : email ? 'email' : '';
}

export function phoneDigits(value: string): string {
  const digits = value.replace(/\D/g, '');
  return (digits.length > 11 && digits.startsWith('86') ? digits.slice(2) : digits).slice(0, 11);
}

export function loginIdentifier(kind: string, value: string): string {
  if (kind === 'phone') return /^1[3-9]\d{9}$/.test(value) ? '+86' + value : '';
  const email = value.trim().toLowerCase();
  if (email.length > 254 || /\s/.test(email)) return '';
  const parts = email.split('@');
  if (parts.length !== 2 || !parts[0]) return '';
  const dot = parts[1].lastIndexOf('.');
  return dot > 0 && dot < parts[1].length - 1 ? email : '';
}

export function captchaUrl(kind: string, dark: boolean): string {
  return AppConfig.authApiBaseUrl + '/captcha/turnstile?action=' + kind + '_request_code&lang='
    + encodeURIComponent(AppConfig.locale) + '&theme=' + (dark ? 'dark' : 'light');
}

export function captchaNavigation(url: string, main: boolean): boolean {
  if (main) return url.split(/[?#]/)[0] === AppConfig.authApiBaseUrl + '/captcha/turnstile';
  return url === 'about:blank' || url === 'about:srcdoc' || url.startsWith('https://challenges.cloudflare.com/');
}

export function captchaResponse(raw: string): string | undefined {
  let value: Record<string, Object>;
  try { value = JSON.parse(raw) as Record<string, Object>; } catch (_) { return undefined; }
  if (!value || value['type'] !== 'cindy-captcha') return undefined;
  if (value['ok'] === false) return '';
  const token = value['token'];
  return value['ok'] === true && typeof token === 'string' && token.length > 0 && token.length <= 2048 ? token : undefined;
}

export class LoginFlow {
  private api: AuthApi;
  private required: string[] = [];
  private passport: LoginOutcome | undefined;
  private newAccount: boolean = false;

  constructor(api: AuthApi = new AuthApi()) { this.api = api; }

  reset(): void {
    this.passport = undefined;
    this.newAccount = false;
  }

  async initialize(): Promise<string> {
    const providers = await this.api.providers();
    this.required = providers.required;
    return loginMethod(providers.region, providers.phone, providers.email);
  }

  async send(kind: string, identifier: string, discover: boolean, challenge: () => Promise<string>,
    current: () => boolean): Promise<boolean> {
    if (discover && kind === 'email') await this.api.discoverEmail(identifier);
    if (!current()) return false;
    let token = '';
    if (this.required.includes(kind + '_request_code')) {
      token = await challenge();
      if (!token || !current()) return false;
    }
    try {
      await this.api.requestCode(kind, identifier, token);
    } catch (error) {
      if (!(error instanceof AuthApiError) || !['CAPTCHA_REQUIRED', 'CAPTCHA_INVALID'].includes(error.code)) throw error as Error;
      if (!current()) return false;
      token = await challenge();
      if (!token || !current()) return false;
      await this.api.requestCode(kind, identifier, token);
    }
    return current();
  }

  async submit(previous: LoginOutcome, kind: string, identifier: string, code: string, device: string,
    selected: string): Promise<LoginOutcome> {
    let next: LoginOutcome;
    if (previous.status === 'signup_required') {
      next = await this.api.outcome('signup', { 'signupTicket': previous.signupTicket, 'deviceId': device });
      this.newAccount = true;
    } else if (previous.status === 'select_account') {
      next = await this.api.outcome('select-account', { 'loginTicket': previous.loginTicket, 'accountId': selected, 'deviceId': device });
    } else if (previous.status === 'binding_required') {
      const input: Record<string, Object> = { 'bindTicket': previous.bindTicket, 'deviceId': device, 'code': code };
      input[previous.bindType] = identifier;
      next = await this.api.outcome('binding/verify', input);
    } else {
      this.newAccount = false;
      next = await this.api.verifyCode(kind, identifier, code, device);
    }
    if (next.status === 'select_account') this.passport = next;
    if (next.status === 'ok' && this.passport) {
      if (!next.accountRefreshToken) {
        next.accountToken = this.passport.accountToken;
        next.accountRefreshToken = this.passport.accountRefreshToken;
      }
      next.accounts = this.passport.accounts;
    }
    next.newAccount = this.newAccount;
    return next;
  }

  async binding(previous: LoginOutcome, identifier: string): Promise<void> {
    const input: Record<string, Object> = { 'bindTicket': previous.bindTicket, 'locale': authLocale() };
    input[previous.bindType] = identifier;
    await this.api.sent('binding/request-code', input);
  }
}
