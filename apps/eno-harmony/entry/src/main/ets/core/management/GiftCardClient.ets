import { AppConfig } from '../../AppConfig';
import { installPlatformUrl } from '../device-link/PlatformUrl';
import { HarmonyHttp } from '../../network/HarmonyHttp';
import { AuthStore } from '../auth/AuthStore';
import { SavedAccount } from '../auth/AccountVault';
import { GiftResult, giftCardCodeFromInput, giftCardFailureForError, projectGiftCardPreview, projectGiftCardRedemption } from './portable';

export class GiftCardClient {
  private code: string = '';
  private auth: AuthStore;
  private epoch: number;
  private disposed: boolean = false;

  constructor(auth: AuthStore) {
    this.auth = auth;
    this.epoch = auth.sessionEpoch;
    installPlatformUrl();
  }

  close(): void { this.disposed = true; this.code = ''; }

  current(): boolean { return !this.disposed && this.auth.sessionEpoch === this.epoch; }

  async send(raw: string, redeem: boolean): Promise<GiftResult> {
    const code = redeem ? this.code : giftCardCodeFromInput(raw);
    if (!code) throw new Error('INVALID');
    if (!redeem) this.code = '';
    await this.auth.prepareAdditionalLogin();
    const account = this.auth.savedAccounts.find((item: SavedAccount): boolean => item.id === this.auth.activeMembership);
    if (account?.kind === 'org') throw new Error('PERSONAL_REQUIRED');
    const token = await this.auth.getAccessToken();
    if (!token || !this.current()) throw new Error('OWNER_CHANGED');
    const base = AppConfig.region === 'global' ? 'https://model-access.cindy.app' : 'https://model-access.cindy.com.cn';
    const response = await new HarmonyHttp().requestJson(base + '/api/gift-cards/' + (redeem ? 'redeem' : 'preview'),
      'POST', { 'Authorization': 'Bearer ' + token }, JSON.stringify({ code: code }), undefined, true);
    if (!this.current()) throw new Error('OWNER_CHANGED');
    let data: Record<string, Object>;
    try { data = JSON.parse(response.body) as Record<string, Object>; }
    catch (_) { throw new Error('FAILED'); }
    if (response.statusCode >= 300) {
      const nested = data['error'] as Record<string, Object>;
      const reason = giftCardFailureForError((nested?.['code'] ?? data['code']) as string, response.statusCode);
      if (reason) this.code = '';
      throw new Error(reason ?? 'FAILED');
    }
    const result = redeem ? projectGiftCardRedemption(data) : projectGiftCardPreview(data);
    const status = result.card.status;
    if (status === 'AVAILABLE') this.code = code;
    else if (status !== 'CLAIMED_BY_YOU') throw new Error(status);
    return result;
  }
}
