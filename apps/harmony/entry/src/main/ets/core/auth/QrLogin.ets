import { util, url } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { AppConfig } from '../../AppConfig';
import { AuthApi, AuthApiError, LoginOutcome } from './AuthApi';

export class QrClaim {
  i: string = '';
  t: string = '';
  r: string = '';
  v: number = 0;
  k: string = '';
  n?: string;
  p?: string;
}

export function decodeLogin(raw: string): QrClaim | null {
  try {
    const link = url.URL.parseURL(raw.trim());
    if (!['https:', 'http:', 'cindy:', 'cindycn:', 'cindydev:'].includes(link.protocol)) return null;
    const data = new url.URLParams(link.search).get('cindy_login');
    if (!data || data.length > 2048 || !/^[A-Za-z0-9_-]+$/.test(data)) return null;
    const bytes = new util.Base64Helper().decodeSync(data, util.Type.BASIC_URL_SAFE);
    const row = JSON.parse(util.TextDecoder.create('utf-8').decodeToString(bytes)) as QrClaim;
    if (row.v !== 1 || row.k !== 'h' || !['cn', 'global'].includes(row.r) ||
      typeof row.i !== 'string' || !/^[A-Za-z0-9_-]{16,64}$/.test(row.i) ||
      typeof row.t !== 'string' || !/^[A-Za-z0-9_-]{32,256}$/.test(row.t) ||
      (row.n !== undefined && (typeof row.n !== 'string' || row.n.length > 64)) ||
      (row.p !== undefined && (typeof row.p !== 'string' || row.p.length > 16))) return null;
    return row;
  } catch (_) { return null; }
}

function encoded(data: Uint8Array): string {
  return new util.Base64Helper().encodeToStringSync(data, util.Type.BASIC_URL_SAFE).replace(/=+$/, '');
}

export class QrLogin {
  private timer: number = -1;
  private wake?: () => void;
  private stopped: boolean = false;

  cancel(): void {
    this.stopped = true;
    clearTimeout(this.timer);
    this.wake?.();
  }

  async run(row: QrClaim, device: string, name: string, current: () => boolean): Promise<LoginOutcome | null> {
    if (row.r !== AppConfig.region) throw new Error('REGION_MISMATCH');
    const api = new AuthApi();
    const prefix = 'qr-login/handoffs/' + row.i;
    const secret = encoded(cryptoFramework.createRandom().generateRandomSync(32).data);
    const md = cryptoFramework.createMd('SHA256');
    md.updateSync({ data: new util.TextEncoder().encodeInto(secret) });
    if (this.stopped || !current()) return null;
    const claim = await api.request(prefix + '/claim', { 'scanToken': row.t, 'deviceId': device,
      'clientType': AppConfig.clientType, 'deviceName': (name || 'Cindy Harmony').slice(0, 64),
      'platform': AppConfig.platform, 'pollSecretHash': encoded(md.digestSync().data) });
    if (claim['status'] !== 'claimed') throw new Error('INVALID_QR_LOGIN');
    const expires = Date.parse(claim['expiresAt'] as string);
    const until = Number.isFinite(expires) ? expires : Date.now() + 120000;
    let delay = 2000;
    while (!this.stopped && current()) {
      await new Promise<void>((resolve) => {
        this.wake = resolve;
        this.timer = setTimeout(() => resolve(), delay);
      });
      if (this.stopped || !current()) return null;
      if (Date.now() >= until) throw new Error('QR_LOGIN_EXPIRED');
      delay = 2000;
      let result: Record<string, Object>;
      try {
        result = await api.request(prefix + '/poll', { 'pollSecret': secret, 'deviceId': device }, undefined, 15000);
      } catch (error) {
        if (error instanceof AuthApiError) {
          if (error.code === 'INVALID_QR_LOGIN' || error.retryAt >= until) throw error;
          if (error.retryAt) delay = Math.max(delay, error.retryAt - Date.now());
        }
        continue;
      }
      if (this.stopped || !current()) return null;
      if (result['status'] === 'approved') return api.parseLoginOutcome(result['outcome'] as Record<string, Object>);
      if (result['status'] === 'denied') throw new Error('QR_LOGIN_DENIED');
      if (result['status'] === 'expired') throw new Error('QR_LOGIN_EXPIRED');
    }
    return null;
  }
}
