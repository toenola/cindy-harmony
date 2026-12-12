import { CardAccount } from '../core/usage-card/UsageCardStore';
class UsageCardRouteParams { usageCardId: string = ''; }
class UsageCardRouteAction {
  action: string = 'router'; abilityName: string = 'EntryAbility'; params: UsageCardRouteParams = new UsageCardRouteParams();
}
/** Live Form data comes from the provider's sanitized snapshot. All colors follow existing dual-mode resources. */
@Entry
@Component
struct UsageCard {
  @LocalStorageProp('daily') daily: boolean = false;
  @LocalStorageProp('accounts') accounts: CardAccount[] = [];
  @LocalStorageProp('trend') trend: number[] = [];
  @LocalStorageProp('dimension') dimension: number = 2;
  @LocalStorageProp('formId') formId: string = '';
  @LocalStorageProp('deviceName') deviceName: string = '';
  @LocalStorageProp('status') status: string = 'signed-out';
  @LocalStorageProp('updatedAt') updatedAt: number = 0;
  @LocalStorageProp('stale') stale: boolean = true;
  @LocalStorageProp('source1') source1: string = '';
  @LocalStorageProp('value1') value1: string = '';
  @LocalStorageProp('reset1') reset1: string = '';
  @LocalStorageProp('fill1') fill1: number = 0;
  @LocalStorageProp('source2') source2: string = '';
  @LocalStorageProp('value2') value2: string = '';
  @LocalStorageProp('reset2') reset2: string = '';
  @LocalStorageProp('fill2') fill2: number = 0;
  @LocalStorageProp('tokens') tokens: string = '';
  @LocalStorageProp('paid') paid: string = '';
  private resetLabel(minutes: number | undefined, text: string): ResourceStr {
    if (minutes === undefined) return text;
    if (!minutes) return $r('app.string.card_reset_wait');
    const hours = Math.floor(minutes / 60);
    if (!hours) return $r('app.string.card_reset_minutes', minutes);
    if (minutes % 60 === 0) return $r('app.string.card_reset_hours', hours);
    return $r('app.string.card_reset_duration', hours, minutes % 60);
  }

  @Builder
  private quota(name: string, value: string, reset: ResourceStr, fill: number) {
    Column({ space: 3 }) {
      Row({ space: 4 }) {
        Text(name).fontSize(12).fontColor($r('app.color.text_secondary')).maxLines(1).layoutWeight(1)
        Text(value).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).maxLines(1)
      }.width('100%')
      Progress({ value: fill, total: 100, type: ProgressType.Linear }).color($r('app.color.accent'))
        .backgroundColor($r('app.color.bg_chip')).height(3)
      Text(reset).fontSize(10).fontColor($r('app.color.text_tertiary')).maxLines(1)
    }.width('100%')
  }
  build() {
    Column({ space: 4 }) {
      Row({ space: 4 }) {
        Text(this.daily ? $r('app.string.usage_daily_card') : $r('app.string.usage_plans')).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        Text(this.deviceName).fontSize(11).fontColor($r('app.color.text_secondary')).maxLines(1).layoutWeight(1)
      }.width('100%')
      if (this.status === 'snapshot') {
        if (this.daily) {
          Row({ space: 2 }) {
            ForEach(this.trend, (amount: number) => {
              Column().height(amount + '%').layoutWeight(1).borderRadius(2).backgroundColor($r('app.color.accent'))
            }, (amount: number, index: number) => index + ':' + amount)
          }.layoutWeight(1).width('100%').alignItems(VerticalAlign.Bottom)
        } else if (this.accounts.length > 1) {
          Column({ space: 3 }) {
            ForEach(this.accounts, (row: CardAccount) => {
              Row({ space: 4 }) {
                Text(row.name).layoutWeight(1).fontSize(11).maxLines(1).fontColor($r('app.color.text_primary'))
                if (this.dimension !== 2) {
                  Text(this.resetLabel(row.resetMinutes, row.reset)).fontSize(10).maxLines(1).fontColor($r('app.color.text_secondary'))
                }
                Text(row.value).fontSize(11).fontColor($r('app.color.accent')).maxLines(1)
              }.width('100%')
              if (this.dimension === 4) {
                Progress({ value: row.fill, total: 100, type: ProgressType.Linear }).height(3).color($r('app.color.accent'))
              }
            }, (row: CardAccount) => JSON.stringify(row))
          }.width('100%').layoutWeight(1).justifyContent(FlexAlign.SpaceEvenly)
        } else if (this.dimension === 3 && this.source2) {
          Row({ space: 12 }) {
            Column() { this.quota(this.source1, this.value1, this.resetLabel(this.accounts[0]?.resetMinutes, this.reset1), this.fill1) }.layoutWeight(1)
            Column() { this.quota(this.source2, this.value2, this.resetLabel(this.accounts[1]?.resetMinutes, this.reset2), this.fill2) }.layoutWeight(1)
          }.width('100%')
        } else if (this.source1) { this.quota(this.source1, this.value1, this.resetLabel(this.accounts[0]?.resetMinutes, this.reset1), this.fill1) }
        if (this.daily || this.accounts.length < 4 || this.dimension === 4) {
        Row({ space: 4 }) {
          Text($r('app.string.usage_today')).fontSize(11).fontColor($r('app.color.text_tertiary'))
          Text(this.tokens).fontSize(12).fontColor($r('app.color.text_primary')).layoutWeight(1)
          Text(this.paid).fontSize(12).fontColor($r('app.color.text_secondary'))
        }.width('100%')
        }
        if (this.stale) {
          Text($r('app.string.usage_stale')).fontSize(10).fontColor($r('app.color.text_tertiary')).width('100%')
        }
        Text(new Date(this.updatedAt).toLocaleString()).fontSize(10).fontColor($r('app.color.text_tertiary')).maxLines(1).width('100%')
      } else {
        Text(this.status === 'unsupported' ? $r('app.string.usage_unsupported')
          : $r('app.string.usage_unavailable')).fontSize(12).fontColor($r('app.color.text_secondary')).width('100%')
      }
    }.width('100%').height('100%').padding(12).alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.bg_card'))
    .onClick(() => {
      const action = new UsageCardRouteAction(); action.params.usageCardId = this.formId; postCardAction(this, action);
    })
  }
}
