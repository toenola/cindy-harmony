import { harmonyV12String } from '../core/HarmonyStrings';
import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { GiftCardClient } from '../core/management/GiftCardClient';
import { GiftResult } from '../core/management/portable';

const ERRORS: Record<string, string> = {
  'INVALID': 'v160_giftcard_invalid', 'NOT_FOUND': 'v160_giftcard_missing', 'WRONG_REGION': 'v160_giftcard_region',
  'PERSONAL_REQUIRED': 'v160_giftcard_personal', 'CLAIMED': 'v160_giftcard_claimed', 'ALREADY_CLAIMED': 'v160_giftcard_claimed',
  'EXPIRED': 'v160_giftcard_expired', 'VOIDED': 'v160_giftcard_voided', 'RATE_LIMITED': 'v160_giftcard_rate'
};

@Entry
@Component
struct GiftCardPage {
  @State private input: string = '';
  @State private result: GiftResult | null = null;
  @State private busy: boolean = false;
  @State private error: string = '';
  private client: GiftCardClient = new GiftCardClient(AppServices.instance.auth);
  private unsubscribe?: () => void;

  aboutToAppear(): void {
    this.unsubscribe = AppServices.instance.auth.onChanged(() => {
      if (!this.client.current()) { this.client.close(); this.result = null; this.input = ''; router.back(); }
    });
    this.input = AppServices.instance.takeGiftUri();
    if (this.input) void this.readGift(false);
  }

  aboutToDisappear(): void { this.unsubscribe?.(); this.client.close(); }

  private async readGift(redeem: boolean): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.error = '';
    try {
      this.result = await this.client.send(this.input, redeem);
    } catch (e) {
      const reason = ERRORS[(e as Error).message];
      this.error = reason ? harmonyV12String(getContext(this), reason) : harmonyV12String(getContext(this), 'v160_giftcard_error');
      if (reason || !redeem) this.result = null;
    } finally { this.busy = false; }
  }

  build() {
    Navigation() {
      Column({ space: 16 }) {
        if (this.result) {
          Text(this.result.card.amount + (this.result.card.destination === 'PROMOTIONAL' ? harmonyV12String(getContext(this), 'v160_giftcard_bonus') : harmonyV12String(getContext(this), 'v160_giftcard_paid')))
            .fontSize(26).fontWeight(FontWeight.Bold)
          Text(harmonyV12String(getContext(this), 'v160_giftcard_from') + this.result.card.senderName)
          if (this.result.card.message) { Text(this.result.card.message) }
          if (this.result.card.validityDays) { Text(harmonyV12String(getContext(this), 'v160_giftcard_valid', String(this.result.card.validityDays))) }
          if (this.result.card.status === 'AVAILABLE') {
            if (this.result.card.claimDeadline) { Text(harmonyV12String(getContext(this), 'v160_giftcard_deadline') + this.result.card.claimDeadline) }
            Button($r('app.string.acct_giftCard_confirmAction')).enabled(!this.busy).onClick(() => { void this.readGift(true); })
          } else {
            Text(this.result.credit?.state === 'PENDING' ? harmonyV12String(getContext(this), 'v160_giftcard_pending') : harmonyV12String(getContext(this), 'v160_giftcard_done'))
            if (this.result.credit?.expiresAt) { Text(harmonyV12String(getContext(this), 'v160_giftcard_expires') + this.result.credit.expiresAt) }
          }
        } else {
          TextInput({ text: this.input, placeholder: $r('app.string.acct_gift_input') }).enabled(!this.busy)
            .onChange((v: string) => { this.input = v; })
          Button($r('app.string.acct_gift_view')).enabled(!this.busy && !!this.input.trim()).onClick(() => { void this.readGift(false); })
        }
        if (this.error) { Text(this.error).fontColor($r('app.color.danger')) }
        if (this.busy) { LoadingProgress().width(32).height(32) }
      }.padding(16).width('100%')
    }.title($r('app.string.acct_giftCard_action')).titleMode(NavigationTitleMode.Mini).mode(NavigationMode.Stack)
  }
}
