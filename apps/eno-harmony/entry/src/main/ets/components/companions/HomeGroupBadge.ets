import { GlassMaterial } from '../common/UiSurfaceModifiers';
import { FLOATING_GLASS_LEVEL } from '../common/UiSurfaceTokens';
import { HomeGroupRow } from '../../core/chat/HomeGroupRows';
import { UI_FONT_CAPTION, UI_RADIUS_PILL } from '../UiKit';

@Component
export struct HomeGroupBadge {
  @Prop group: HomeGroupRow = new HomeGroupRow();

  build() {
    if (this.group.unread > 0) {
      CompanionUnreadBadge({ unread: this.group.unread, mentioned: this.group.mentioned })
    }
  }
}

@Component
export struct CompanionUnreadBadge {
  @Prop unread: number = 0;
  @Prop mentioned: boolean = false;

  private count(): string {
    return this.unread > 99 ? '99+' : String(this.unread);
  }

  build() {
    if (this.unread > 0) {
      Text(this.count())
        .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_primary'))
        .height(16).constraintSize({ minWidth: 16 }).textAlign(TextAlign.Center)
        .padding({ left: this.unread < 10 ? 0 : this.unread > 99 ? 3 : 3.5,
          right: this.unread < 10 ? 0 : this.unread > 99 ? 3 : 3.5 })
        .borderRadius(UI_RADIUS_PILL).attributeModifier(new GlassMaterial(FLOATING_GLASS_LEVEL))
        .accessibilityText((this.mentioned ? '@ ' : '') + this.count())
    }
  }
}
