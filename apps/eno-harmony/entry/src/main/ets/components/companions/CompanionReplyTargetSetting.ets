import { AppServices } from '../../core/AppServices';
import { UI_FONT_BODY, UI_FONT_CAPTION, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../UiKit';

@Component
export struct CompanionReplyTargetSetting {
  @State private showTargets: boolean = false;
  private unsubscribe?: () => void;

  aboutToAppear(): void {
    const preference = AppServices.instance.companionReplyTargetPreference;
    this.showTargets = preference.enabled;
    this.unsubscribe = preference.onChanged((): void => { this.showTargets = preference.enabled; });
  }

  aboutToDisappear(): void {
    this.unsubscribe?.();
  }

  build() {
    Column({ space: UI_SPACE_INLINE }) {
      Row({ space: UI_SPACE_INLINE }) {
        Text($r('app.string.companion_show_reply_target')).fontSize(UI_FONT_BODY)
          .fontColor($r('app.color.text_primary')).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.showTargets })
          .accessibilityText($r('app.string.companion_show_reply_target'))
          .onChange((value: boolean): void => AppServices.instance.companionReplyTargetPreference.save(value))
      }
      .constraintSize({ minHeight: 44 })
      .width('100%')
      Text($r('app.string.companion_show_reply_target_hint')).fontSize(UI_FONT_CAPTION)
        .fontColor($r('app.color.text_secondary'))
    }
    .alignItems(HorizontalAlign.Start).width('100%')
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
  }
}
