import { router } from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { GiftCardClient } from '../core/management/GiftCardClient';
import { GiftResult } from '../core/management/portable';

const ERRORS: Record<string, string> = {
  'INVALID': '请检查兑换码或礼品卡链接', 'NOT_FOUND': '找不到这张礼品卡', 'WRONG_REGION': '礼品卡所属地区不同',
  'PERSONAL_REQUIRED': '请切换到个人账号兑换', 'CLAIMED': '已被他人领取', 'ALREADY_CLAIMED': '已被他人领取',
  'EXPIRED': '礼品卡已过期', 'VOIDED': '礼品卡已作废', 'RATE_LIMITED': '操作频繁，请稍后再试'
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
      this.error = reason || '请求失败，请重试';
      if (reason || !redeem) this.result = null;
    } finally { this.busy = false; }
  }

  build() {
    Navigation() {
      Column({ space: 16 }) {
        if (this.result) {
          Text(this.result.card.amount + (this.result.card.destination === 'PROMOTIONAL' ? ' 赠送额度' : ' 购买额度'))
            .fontSize(26).fontWeight(FontWeight.Bold)
          Text('来自 ' + this.result.card.senderName)
          if (this.result.card.message) { Text(this.result.card.message) }
          if (this.result.card.validityDays) { Text('有效期 ' + this.result.card.validityDays + ' 天') }
          if (this.result.card.status === 'AVAILABLE') {
            if (this.result.card.claimDeadline) { Text('领取截止 ' + this.result.card.claimDeadline) }
            Button($r('app.string.acct_giftCard_confirmAction')).enabled(!this.busy).onClick(() => { void this.readGift(true); })
          } else {
            Text(this.result.credit?.state === 'PENDING' ? '已领取，等待到账' : '已领取')
            if (this.result.credit?.expiresAt) { Text('到期时间 ' + this.result.credit.expiresAt) }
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
