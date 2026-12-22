import { AppConfig } from '../../AppConfig';
import { AppServices } from '../../core/AppServices';
import { harmonyV12String, localDateLabel } from '../../core/HarmonyStrings';
import { GiftCardClient } from '../../core/management/GiftCardClient';
import { GiftCard, giftCardAmountLabel, GiftCredit, GiftResult } from '../../core/management/portable';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_FONT_TITLE_S, UI_RADIUS_CONTENT, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE,
  UI_SPACE_SECTION, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { SettingsHeader } from '../common/SettingsHeader';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { UiFactRow } from '../common/UiFactRow';
import { UiCard, UiListGroup } from '../common/UiList';
import { GiftCardFace } from './GiftCardFace';

const ERRORS: Record<string, string> = {
  'INVALID': 'v160_giftcard_invalid', 'NOT_FOUND': 'v160_giftcard_missing', 'WRONG_REGION': 'v160_giftcard_region',
  'PERSONAL_REQUIRED': 'v160_giftcard_personal', 'CLAIMED': 'v160_giftcard_claimed', 'ALREADY_CLAIMED': 'v160_giftcard_claimed',
  'EXPIRED': 'v160_giftcard_expired', 'VOIDED': 'v160_giftcard_voided', 'RATE_LIMITED': 'v160_giftcard_rate'
};
const PURCHASED = 'PURCHASED';
const AVAILABLE = 'AVAILABLE';
const INPUT_LIMIT = 512;

interface GiftFact {
  label: string;
  value: string;
}

@Component
export struct GiftCardPanel {
  @Prop backHidden: boolean = false;
  onClose: () => void = () => {};
  registerBack: (handler: () => boolean) => void = () => {};
  @State private input: string = '';
  @State private result: GiftResult | null = null;
  @State private busy: boolean = false;
  @State private error: string = '';
  private client: GiftCardClient = new GiftCardClient(AppServices.instance.auth);
  private unsubscribe?: () => void;

  aboutToAppear(): void {
    this.registerBack(() => this.goBack());
    this.unsubscribe = AppServices.instance.auth.onChanged(() => {
      if (this.client.current()) return;
      this.client.close();
      this.result = null;
      this.input = '';
      this.onClose();
    });
    this.input = AppServices.instance.takeGiftUri();
    if (this.input) void this.readGift(false);
  }

  aboutToDisappear(): void {
    this.unsubscribe?.();
    this.client.close();
  }

  private copy(name: string, ...args: string[]): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private goBack(): boolean {
    if (!this.result) return false;
    if (!this.busy) this.startOver();
    return true;
  }

  private startOver(): void {
    this.result = null;
    this.error = '';
    this.input = '';
  }

  private async readGift(redeem: boolean): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.error = '';
    try {
      this.result = await this.client.send(this.input, redeem);
    } catch (failure) {
      const reason = ERRORS[(failure as Error).message];
      this.error = this.copy(reason ?? 'v160_giftcard_error');
      if (reason || !redeem) this.result = null;
    } finally { this.busy = false; }
  }

  private amountLabel(amount: string): string {
    const currency = AppConfig.region === 'global' ? 'USD' : 'CNY';
    return giftCardAmountLabel(amount, currency) ?? currency + ' ' + amount;
  }

  private dateLabel(date: string | null): string { return date ? localDateLabel(Date.parse(date)) : ''; }

  private validity(card: GiftCard): string {
    if (card.destination === PURCHASED) return this.copy('v167_gift_permanent');
    if (!card.validityDays) return '';
    return this.copy(card.validityDays === 1 ? 'v167_gift_days_one' : 'v167_gift_days_other', String(card.validityDays));
  }

  private facts(result: GiftResult): GiftFact[] {
    const card = result.card;
    const facts: GiftFact[] = [
      { label: this.copy('v167_gift_sender'), value: card.senderName },
      { label: this.copy('v167_gift_message'), value: card.message ?? '' },
      { label: this.copy('v167_gift_validity'), value: this.validity(card) },
      { label: this.copy('v167_gift_claim_by'), value: card.status === AVAILABLE ? this.dateLabel(card.claimDeadline) : '' },
      { label: this.copy('v160_giftcard_expires').trim(), value: this.dateLabel(result.credit?.expiresAt ?? null) },
      { label: this.copy('v167_gift_destination'),
        value: this.copy(card.destination === PURCHASED ? 'v167_gift_purchased' : 'v167_gift_promotional') },
    ];
    return facts.filter((fact: GiftFact): boolean => !!fact.value);
  }

  private outcomeTitle(card: GiftCard, credit: GiftCredit | null | undefined): string {
    if (card.status === AVAILABLE) return this.copy('v167_gift_confirm');
    if (!credit) return this.copy('v167_gift_already');
    return credit.state === 'PENDING' ? this.copy('v167_gift_pending') : this.copy('v167_gift_done', this.amountLabel(credit.amount));
  }

  private outcomeNote(card: GiftCard, credit: GiftCredit | null | undefined): string {
    if (card.status === AVAILABLE || !credit) return '';
    const kind = card.destination === PURCHASED ? 'purchased' : 'promotional';
    return credit.state === 'PENDING' ? this.copy('v167_gift_pending_' + kind, this.amountLabel(credit.amount)) :
      this.copy('v167_gift_done_' + kind);
  }

  @Builder
  private failure() {
    if (this.error) { Text(this.error).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.danger')).width('100%') }
  }

  @Builder
  private inputForm() {
    UiCard({ outlined: true }) {
      Column({ space: UI_SPACE_GROUP }) {
        Text($r('app.string.v167_gift_hint')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
        TextInput({ text: this.input, placeholder: $r('app.string.acct_gift_input') })
          .enabled(!this.busy).maxLength(INPUT_LIMIT).enterKeyType(EnterKeyType.Go)
          .fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_placeholder'))
          .backgroundColor($r('app.color.bg_page')).borderRadius(UI_RADIUS_CONTENT)
          .border({ width: 1, color: $r('app.color.border') })
          .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).width('100%')
          .accessibilityText($r('app.string.v167_gift_label'))
          .onChange((value: string) => { this.input = value; })
          .onSubmit(() => { if (this.input.trim()) void this.readGift(false); })
        this.failure()
        UiActionButton({ label: $r('app.string.acct_gift_view'), kind: UiActionKind.Primary,
          actionEnabled: !this.busy && !!this.input.trim(), onAction: () => { void this.readGift(false); } }).width('100%')
      }.width('100%')
    }
  }

  @Builder
  private giftResult() {
    GiftCardFace({ faceCode: this.result!.card.faceCode, face: this.result!.card.face, amount: this.amountLabel(this.result!.card.amount),
      spoken: this.copy('v167_gift_card', this.amountLabel(this.result!.card.amount)) })
    Text(this.outcomeTitle(this.result!.card, this.result!.credit)).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
      .fontColor($r('app.color.text_primary')).textAlign(TextAlign.Center).width('100%')
    if (this.outcomeNote(this.result!.card, this.result!.credit)) {
      Text(this.outcomeNote(this.result!.card, this.result!.credit)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center).width('100%')
    }
    UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
      ForEach(this.facts(this.result!), (fact: GiftFact, index: number) => {
        if (index > 0) { Divider().color($r('app.color.border')).margin({ left: UI_SPACE_PAGE }) }
        UiFactRow({ label: fact.label, value: fact.value })
      }, (fact: GiftFact): string => fact.label + fact.value)
    }
    this.failure()
    if (this.result!.card.status === AVAILABLE) {
      UiActionButton({ label: $r('app.string.acct_giftCard_confirmAction'), kind: UiActionKind.Primary, actionEnabled: !this.busy,
        onAction: () => { void this.readGift(true); } }).width('100%')
    } else {
      UiActionButton({ label: $r('app.string.v167_gift_finish'), kind: UiActionKind.Primary,
        onAction: () => { if (this.backHidden) this.startOver(); else this.onClose(); } }).width('100%')
    }
  }

  build() {
    Column() {
      SettingsHeader({ heading: $r('app.string.acct_giftCard_action'), backHidden: this.backHidden && !this.result,
        goBack: () => { if (!this.goBack()) this.onClose(); } })
      Scroll() {
        Column({ space: UI_SPACE_GROUP }) {
          if (this.result) { this.giftResult() } else { this.inputForm() }
          if (this.busy) { LoadingProgress().width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN) }
        }.width('100%').alignItems(HorizontalAlign.Center)
        .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_SECTION })
      }.align(Alignment.Top).width('100%').layoutWeight(1)
    }.width('100%').height('100%')
  }
}
