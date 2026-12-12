class QuickParams {
  quickAction: string = '';
  quickForm: string = '';
}
class QuickRouter {
  action: string = 'router';
  abilityName: string = 'EntryAbility';
  params: QuickParams = new QuickParams();
}

@Entry
@Component
struct QuickActionsCard {
  @LocalStorageProp('formId') formId: string = '';

  private open(kind: string): void {
    const action = new QuickRouter();
    action.params.quickAction = kind;
    action.params.quickForm = this.formId;
    postCardAction(this, action);
  }

  @Builder
  tile(label: Resource, action: string) {
    Text(label).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      .textAlign(TextAlign.Center).layoutWeight(1).height('100%').backgroundColor($r('app.color.bg_chip'))
      .borderRadius(14).onClick(() => this.open(action))
  }

  build() {
    Column({ space: 8 }) {
      Row() {
        Text('Cindy').fontSize(16).fontWeight(FontWeight.Medium).layoutWeight(1).fontColor($r('app.color.text_primary'))
        Text($r('app.string.v160_settings_title')).fontSize(13).fontColor($r('app.color.accent')).onClick(() => this.open('configure'))
      }.width('100%')
      Row({ space: 8 }) { this.tile($r('app.string.quick_voice_task'), 'voice'); this.tile($r('app.string.sys_call'), 'call') }.layoutWeight(1).width('100%')
      Row({ space: 8 }) { this.tile($r('app.string.quick_text_task'), 'new'); this.tile($r('app.string.sys_open'), 'open') }.layoutWeight(1).width('100%')
    }.width('100%').height('100%').padding(12).backgroundColor($r('app.color.bg_card'))
  }
}
