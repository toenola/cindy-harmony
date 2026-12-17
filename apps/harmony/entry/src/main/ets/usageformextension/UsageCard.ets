import { CardAccount } from '../core/usage-card/UsageCardStore';
import {
  CardEmpty, CardStaleMark, DailyCompact, DailyLarge, DailyMedium, QuotaCompact, QuotaLarge, QuotaMedium
} from './UsageCardViews';

class UsageCardRouteParams { usageCardId: string = ''; }
class UsageCardRouteAction {
  action: string = 'router'; abilityName: string = 'EntryAbility'; params: UsageCardRouteParams = new UsageCardRouteParams();
}

const DIMENSION_WIDE = 3;
const DIMENSION_LARGE = 4;

@Entry
@Component
struct UsageCard {
  @LocalStorageProp('daily') daily: boolean = false;
  @LocalStorageProp('accounts') accounts: CardAccount[] = [];
  @LocalStorageProp('trend') trend: number[] = [];
  @LocalStorageProp('trendDates') trendDates: string[] = [];
  @LocalStorageProp('dimension') dimension: number = 2;
  @LocalStorageProp('formId') formId: string = '';
  @LocalStorageProp('status') status: string = 'signed-out';
  @LocalStorageProp('updatedAt') updatedAt: number = 0;
  @LocalStorageProp('publishedAt') publishedAt: number = 0;
  @LocalStorageProp('stale') stale: boolean = true;
  @LocalStorageProp('tokens') tokens: string = '';
  @LocalStorageProp('estimatedCost') estimatedCost: string = '';
  @LocalStorageProp('estimateIncomplete') estimateIncomplete: boolean = false;

  private hasContent(): boolean {
    if (this.status !== 'snapshot') return false;
    return this.daily || this.accounts.length > 0;
  }

  private renderedAt(): number {
    return this.publishedAt > 0 ? this.publishedAt : Date.now();
  }

  private cardPadding(): Padding {
    if (this.dimension === DIMENSION_LARGE) return { top: 16, bottom: 14, left: 16, right: 16 };
    if (this.dimension === DIMENSION_WIDE && !this.daily) return { top: 10, bottom: 10, left: 16, right: 16 };
    if (this.dimension === DIMENSION_WIDE) return { top: 12, bottom: 12, left: 16, right: 16 };
    if (this.daily) return { top: 12, bottom: 10, left: 12, right: 12 };
    return { top: 12, bottom: 10, left: 10, right: 10 };
  }

  private staleAlign(): Alignment {
    if (this.dimension === DIMENSION_LARGE) return Alignment.TopEnd;
    if (this.dimension === DIMENSION_WIDE) return Alignment.TopStart;
    return Alignment.Top;
  }

  private staleMargin(): Margin {
    if (this.dimension === DIMENSION_LARGE) return { top: 3, right: 26 };
    if (this.dimension === DIMENSION_WIDE) return { top: 1, left: 44 };
    return { top: 2 };
  }

  private showsQuotaStale(): boolean {
    return this.hasContent() && !this.daily && this.stale;
  }

  build() {
    Stack({ alignContent: this.staleAlign() }) {
      this.content()
      if (this.showsQuotaStale()) {
        CardStaleMark({ withText: false, markSize: this.dimension === DIMENSION_LARGE ? 10 : 8 })
          .margin(this.staleMargin())
      }
    }
    .width('100%').height('100%')
    .linearGradient({
      angle: 160,
      colors: [[$r('app.color.card_surface_top'), 0], [$r('app.color.card_surface_bottom'), 1]]
    })
    .clip(true)
    .onClick(() => {
      const action = new UsageCardRouteAction(); action.params.usageCardId = this.formId; postCardAction(this, action);
    })
  }

  @Builder
  content() {
    Column() {
      if (!this.hasContent()) {
        CardEmpty({ status: this.status, daily: this.daily, compact: this.dimension !== DIMENSION_LARGE })
      } else if (this.daily) {
        if (this.dimension === DIMENSION_LARGE) {
          DailyLarge({
            tokens: this.tokens, estimatedCost: this.estimatedCost, estimateIncomplete: this.estimateIncomplete,
            trend: this.trend, dates: this.trendDates, updatedAt: this.updatedAt,
            stale: this.stale, now: this.renderedAt()
          })
        } else if (this.dimension === DIMENSION_WIDE) {
          DailyMedium({
            tokens: this.tokens, estimatedCost: this.estimatedCost, estimateIncomplete: this.estimateIncomplete,
            trend: this.trend, dates: this.trendDates, stale: this.stale,
            now: this.renderedAt()
          })
        } else {
          DailyCompact({
            tokens: this.tokens, estimatedCost: this.estimatedCost, estimateIncomplete: this.estimateIncomplete,
            trend: this.trend, dates: this.trendDates, stale: this.stale, now: this.renderedAt()
          })
        }
      } else if (this.dimension === DIMENSION_LARGE) {
        QuotaLarge({ accounts: this.accounts, now: this.renderedAt() })
      } else if (this.dimension === DIMENSION_WIDE) {
        QuotaMedium({ accounts: this.accounts })
      } else {
        QuotaCompact({ accounts: this.accounts })
      }
    }
    .width('100%').height('100%').padding(this.cardPadding()).alignItems(HorizontalAlign.Start)
  }
}
