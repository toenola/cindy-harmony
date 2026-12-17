import { ModelQuotaPresentation } from '../../core/messages/ModelQuotaPool';
import { ModelQuotaBarLayout, modelQuotaBarLayout } from '../../core/model-routing/ModelQuotaBarLayout';

export const MODEL_QUOTA_BAR_WIDTH = 32;
export const MODEL_QUOTA_BAR_HEIGHT = 4;
export const MODEL_QUOTA_TILE_BAR_WIDTH = 20;
export const MODEL_QUOTA_TILE_BAR_HEIGHT = 3;
const RECOVERY_TICK_OVERHANG = 2;
const QUOTA_PIE_SIZE = 8;

function quotaFill(level: string): ResourceColor {
  if (level === 'crit') return $r('app.color.danger');
  if (level === 'warn') return $r('app.color.warn');
  return $r('app.color.text_secondary');
}

@Component
export struct ModelQuotaBar {
  @Prop quota: ModelQuotaPresentation = new ModelQuotaPresentation();
  @Prop barWidth: number = MODEL_QUOTA_BAR_WIDTH;
  @Prop barHeight: number = MODEL_QUOTA_BAR_HEIGHT;
  @Prop stripes: boolean = true;
  @Prop showEnjoy: boolean = true;

  private layout(): ModelQuotaBarLayout {
    return modelQuotaBarLayout(this.quota, this.barWidth);
  }

  build() {
    if (this.layout().visible) {
      Row({ space: 4 }) {
        Stack({ alignContent: Alignment.Start }) {
          Stack({ alignContent: Alignment.Start }) {
            Column()
              .width(this.barWidth)
              .height(this.barHeight)
              .backgroundColor($r('app.color.bg_chip'))
            if (this.layout().showCycle) {
              Column()
                .width(this.layout().cycleWidth)
                .height(this.barHeight)
                .backgroundColor(quotaFill(this.layout().level))
                .opacity(0.38)
                .border({ width: { right: 1 }, color: { right: $r('app.color.text_primary') } })
            }
            if (this.stripes && this.layout().showRecovery) {
              Stack({ alignContent: Alignment.Start }) {
                Column()
                  .width(this.barWidth)
                  .height(this.barHeight)
                  .linearGradient({
                    angle: 45,
                    repeating: true,
                    colors: [[$r('app.color.text_secondary'), 0], [$r('app.color.text_secondary'), 0.06],
                      [Color.Transparent, 0.06], [Color.Transparent, 0.12]],
                  })
                  .opacity(0.6)
              }
              .width(this.layout().recoveryWidth)
              .height(this.barHeight)
              .clip(true)
            }
            Column()
              .width(this.layout().nowWidth)
              .height(this.barHeight)
              .backgroundColor(quotaFill(this.layout().level))
          }
          .width(this.barWidth)
          .height(this.barHeight)
          .borderRadius(this.barHeight / 2)
          .clip(true)
          if (this.stripes && this.layout().showRecovery) {
            Column()
              .width(1)
              .height(this.barHeight + RECOVERY_TICK_OVERHANG * 2)
              .backgroundColor($r('app.color.text_secondary'))
              .position({ x: Math.max(0, this.layout().recoveryWidth - 1), y: -RECOVERY_TICK_OVERHANG })
          }
        }
        .width(this.barWidth)
        .height(this.barHeight)
        if (this.showEnjoy && this.quota.enjoyUseHints.length > 0) {
          Circle()
            .width(QUOTA_PIE_SIZE)
            .height(QUOTA_PIE_SIZE)
            .fill($r('app.color.usage_quota_plenty'))
        }
      }
      .alignItems(VerticalAlign.Center)
      .accessibilityLevel('no-hide-descendants')
    }
  }
}
