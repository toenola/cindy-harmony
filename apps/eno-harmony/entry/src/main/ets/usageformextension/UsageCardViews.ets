import { CardAccount } from '../core/usage/UsageAccounts';

const MINUTE_MS = 60000;
const PRIORITY_LOW = 1;
const PRIORITY_MID = 2;
const PRIORITY_HIGH = 3;
const FIT = TextHeightAdaptivePolicy.LAYOUT_CONSTRAINT_FIRST;
const NAME_FLOOR = '8vp';
const LABEL_FLOOR = '6vp';
const DIGIT_EM = 0.62;
const UNIT_EM = 0.68;
const STROKE = 3;
const NAME_FIT_VP = 9;
const NAME_MIN_VP = 8;
const NAME_SAFETY = 0.92;
const NAME_TAIL = 5;
const NAME_TAIL_MIN = 3;
const ELLIPSIS_EM = 1;
const NAME_BREAKS = '-_. @/';
const CONTENT_2X2 = 115;
const LABEL_2X4 = 97;
const CONTENT_4X4 = 273;
const RING_GAP = 6;

export function cardBrandKey(logo: string): string {
  const key = (logo ?? '').toLowerCase();
  if (key === 'claude' || key === 'cc' || key === 'claude-code' || key === 'anthropic') return 'claude';
  if (key === 'codex' || key === 'openai') return 'openai';
  if (key === 'google' || key === 'gemini' || key === 'antigravity' || key === 'agy') return 'gemini';
  if (key === 'grok') return 'grok';
  return '';
}

export function cardBrandMark(logo: string): ResourceStr {
  const key = cardBrandKey(logo);
  if (key === 'claude') return $r('app.media.card_brand_claude');
  if (key === 'openai') return $r('app.media.card_brand_openai');
  if (key === 'gemini') return $r('app.media.card_brand_gemini');
  if (key === 'grok') return $r('app.media.card_brand_grok');
  return '';
}

export function cardBrandColor(logo: string): ResourceColor {
  const key = cardBrandKey(logo);
  if (key === 'claude') return $r('app.color.card_brand_claude');
  if (key === 'openai') return $r('app.color.card_brand_openai');
  if (key === 'gemini') return $r('app.color.card_brand_gemini');
  return $r('app.color.card_brand_other');
}

export function cardShowsCost(estimatedCost: string, estimateIncomplete: boolean): boolean {
  return estimatedCost !== '' || estimateIncomplete;
}

export function cardTrendHeight(value: number): number {
  return Number.isFinite(value) ? Math.max(0, Math.min(100, value)) : 0;
}

export function cardHasTrend(trend: number[]): boolean {
  return trend.some((value: number): boolean => cardTrendHeight(value) > 0);
}

export function cardMonogram(name: string): string {
  const point = (name ?? '').trim().codePointAt(0);
  return point === undefined ? '?' : String.fromCodePoint(point).toUpperCase();
}

export function cardPercent(value: number): string {
  return Number.isFinite(value) && value >= 0 ? String(Math.round(Math.min(100, value))) : '—';
}

export function cardHasPercent(value: number): boolean {
  return cardPercent(value) !== '—';
}

export function cardPercentWidth(numberSize: number): number {
  return Math.ceil(numberSize * DIGIT_EM * 3 + numberSize * UNIT_EM * 0.9 + 2);
}

export function cardRemainingSpeech(value: number): Resource {
  return $r('app.string.task_detail_quota_remaining', cardHasPercent(value) ? cardPercent(value) + '%' : '—');
}

export function cardRingSize(count: number): number {
  if (count <= 1) return 38;
  if (count === 2) return 34;
  return 27;
}

function cardChars(text: string): string[] {
  const chars: string[] = [];
  let index = 0;
  while (index < text.length) {
    const step = (text.codePointAt(index) ?? 0) > 0xffff ? 2 : 1;
    chars.push(text.slice(index, index + step));
    index += step;
  }
  return chars;
}

function cardGlyphEm(char: string): number {
  if ((char.codePointAt(0) ?? 0) >= 0x2e80) return 1;
  if (/[0-9]/.test(char)) return 0.58;
  if (/[A-Z]/.test(char)) return 0.66;
  if (/[a-z]/.test(char)) return 0.54;
  return 0.4;
}

function cardEm(chars: string[]): number {
  let total = 0;
  chars.forEach((char: string): void => {
    total += cardGlyphEm(char);
  });
  return total;
}

function cardSplit(chars: string[], capacity: number, atBreak: boolean): number {
  let used = 0;
  let end = 0;
  while (end < chars.length && used + cardGlyphEm(chars[end]) <= capacity) {
    used += cardGlyphEm(chars[end]);
    end++;
  }
  if (end === 0 || end >= chars.length) return -1;
  for (let index = end; index > 0; index--) {
    const fits = cardEm(chars.slice(index)) <= capacity;
    if (fits && (!atBreak || NAME_BREAKS.includes(chars[index - 1]))) return index;
    if (!atBreak) return -1;
  }
  return -1;
}

function cardMiddle(chars: string[], capacity: number): string[] {
  const mark = chars.indexOf('…');
  const cut = Math.max(1, chars.length - NAME_TAIL);
  let head = mark >= 0 ? chars.slice(0, mark) : chars.slice(0, cut);
  let tail = mark >= 0 ? chars.slice(mark + 1) : chars.slice(cut);
  while (tail.length > NAME_TAIL_MIN && cardEm(tail) + ELLIPSIS_EM + cardGlyphEm(head[0] ?? '') > capacity) {
    tail = tail.slice(1);
  }
  while (head.length > 1 && cardEm(head) + ELLIPSIS_EM + cardEm(tail) > capacity) {
    head = head.slice(0, -1);
  }
  return head.concat(['…'], tail);
}

function cardJoinLines(chars: string[], split: number): string {
  return chars.slice(0, split).join('') + '\n' + chars.slice(split).join('');
}

export function cardFitName(name: string, width: number, lines: number, preferred: number): string {
  const chars = cardChars(name);
  if (width <= 0 || chars.length === 0) return name;
  const sizes: number[] = lines > 1 ? [Math.max(NAME_FIT_VP, preferred), NAME_FIT_VP] : [NAME_MIN_VP];
  for (const atBreak of [true, false]) {
    for (const size of sizes) {
      const capacity = width / size * NAME_SAFETY;
      if (cardEm(chars) <= capacity) return name;
      const split = lines > 1 ? cardSplit(chars, capacity, atBreak) : -1;
      if (split > 0) return cardJoinLines(chars, split);
    }
  }
  const capacity = width / (lines > 1 ? NAME_FIT_VP : NAME_MIN_VP) * NAME_SAFETY;
  const kept = cardMiddle(chars, lines > 1 ? capacity * 2 - 1 : capacity);
  const split = lines > 1 ? cardSplit(kept, capacity, false) : -1;
  return split > 0 ? cardJoinLines(kept, split) : kept.join('');
}

export function cardRingNumberSize(ringSize: number, value: number): number {
  const inner = ringSize - STROKE * 2 - 2;
  const glyphs = cardPercent(value).length * DIGIT_EM + (cardHasPercent(value) ? UNIT_EM * 0.9 : 0);
  return Math.min(Math.round(ringSize * 0.34 * 2) / 2, Math.floor(inner / glyphs * 2) / 2);
}

export function cardResetLabel(resetAt: number, now: number): ResourceStr {
  if (!resetAt || resetAt <= 0) return '';
  const left = resetAt - now;
  if (left <= 0) return $r('app.string.card_reset_wait');
  const minutes = Math.max(1, Math.floor(left / MINUTE_MS));
  const days = Math.floor(minutes / 1440);
  const hours = Math.floor(minutes % 1440 / 60);
  const rest = minutes % 60;
  if (days > 0) return hours > 0 ? $r('app.string.card_reset_in_dh', days, hours) : $r('app.string.card_reset_in_d', days);
  if (hours > 0) return rest > 0 ? $r('app.string.card_reset_in_hm', hours, rest) : $r('app.string.card_reset_in_h', hours);
  return $r('app.string.card_reset_in_m', rest);
}

export function cardClock(ms: number): string {
  if (!ms) return '';
  const date = new Date(ms);
  return String(date.getHours()).padStart(2, '0') + ':' + String(date.getMinutes()).padStart(2, '0');
}

export function cardResetClock(resetAt: number, now: number): ResourceStr {
  if (!resetAt || resetAt <= 0) return '';
  return resetAt <= now ? $r('app.string.card_reset_wait') : $r('app.string.v167_reset_at', cardClock(resetAt));
}

export function cardLocalDate(ms: number): string {
  const date = new Date(ms);
  return date.getFullYear() + '-' + String(date.getMonth() + 1).padStart(2, '0') + '-' + String(date.getDate()).padStart(2, '0');
}

export function cardDayLabel(iso: string, now: number): ResourceStr {
  if (!iso) return '';
  if (iso === cardLocalDate(now)) return $r('app.string.card_today_short');
  const day = iso.slice(8, 10);
  return /^[0-9]{2}$/.test(day) ? day : '';
}

@Component
export struct CardBrandMark {
  @Prop logo: string = '';
  @Prop name: string = '';
  @Prop markSize: number = 16;

  build() {
    Stack() {
      if (cardBrandMark(this.logo) !== '') {
        Image(cardBrandMark(this.logo)).width(this.markSize).height(this.markSize).objectFit(ImageFit.Contain)
      } else {
        Text(cardMonogram(this.name)).fontSize(Math.round(this.markSize * 0.62) + 'vp').fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.card_brand_other')).textAlign(TextAlign.Center).maxLines(1)
          .width(this.markSize).height(this.markSize).borderRadius(Math.round(this.markSize * 0.25))
          .borderWidth(1).borderColor($r('app.color.card_brand_other'))
      }
    }.width(this.markSize).height(this.markSize).flexShrink(0)
  }
}

@Component
export struct CardStaleMark {
  @Prop withText: boolean = true;
  @Prop markSize: number = 11;

  build() {
    Row({ space: 3 }) {
      Image($r('app.media.card_stale_mark')).width(this.markSize).height(this.markSize).displayPriority(PRIORITY_MID)
      if (this.withText) {
        Text($r('app.string.card_stale_short')).fontSize(10).fontColor($r('app.color.warn')).maxLines(1)
          .maxFontSize(10).minFontSize(8).textOverflow({ overflow: TextOverflow.Ellipsis })
          .displayPriority(PRIORITY_LOW)
      }
    }.flexShrink(0).accessibilityGroup(true).accessibilityText($r('app.string.card_stale'))
  }
}

@Component
export struct CardQuotaBar {
  @Prop value: number = -1;
  @Prop logo: string = '';
  @Prop barSize: number = 4;

  build() {
    Stack({ alignContent: Alignment.Start }) {
      if (Number.isFinite(this.value) && this.value > 0) {
        Row().width(Math.min(100, this.value) + '%').height('100%').borderRadius(this.barSize / 2)
          .backgroundColor(cardBrandColor(this.logo))
      }
    }.width('100%').height(this.barSize).borderRadius(this.barSize / 2)
    .backgroundColor($r('app.color.card_track')).clip(true)
  }
}

@Component
export struct CardPercent {
  @Prop value: number = -1;
  @Prop numberSize: number = 14;
  @Prop fixedWidth: boolean = true;

  build() {
    Row() {
      Text(cardPercent(this.value)).fontSize(this.numberSize + 'vp').fontWeight(FontWeight.Medium)
        .fontColor(cardHasPercent(this.value) ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
        .maxLines(1).flexShrink(0)
      if (cardHasPercent(this.value)) {
        Text('%').fontSize(Math.round(this.numberSize * UNIT_EM) + 'vp').fontColor($r('app.color.text_secondary'))
          .margin({ left: 1 }).maxLines(1).flexShrink(0)
      }
    }.constraintSize({ minWidth: this.fixedWidth ? cardPercentWidth(this.numberSize) : 0 })
    .justifyContent(this.fixedWidth ? FlexAlign.End : FlexAlign.Start).alignItems(VerticalAlign.Bottom)
    .flexShrink(0).accessibilityGroup(true).accessibilityText(cardRemainingSpeech(this.value))
  }
}

@Component
struct CardRing {
  @Prop value: number = -1;
  @Prop logo: string = '';
  @Prop ringSize: number = 27;

  build() {
    Stack() {
      Progress({ value: cardHasPercent(this.value) ? Math.min(100, this.value) : 0, total: 100, type: ProgressType.Ring })
        .width(this.ringSize).height(this.ringSize).color(cardBrandColor(this.logo))
        .backgroundColor($r('app.color.card_track')).style({ strokeWidth: STROKE })
        .accessibilityText($r('app.string.card_col_week'))
      Row() {
        Text(cardPercent(this.value)).fontSize(cardRingNumberSize(this.ringSize, this.value) + 'vp')
          .fontWeight(FontWeight.Bold).maxLines(1).flexShrink(0)
          .fontColor(cardHasPercent(this.value) ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
        if (cardHasPercent(this.value)) {
          Text('%').fontSize(Math.round(cardRingNumberSize(this.ringSize, this.value) * UNIT_EM * 2) / 2 + 'vp')
            .fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary')).maxLines(1).flexShrink(0)
        }
      }.justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Bottom)
      .accessibilityGroup(true).accessibilityText(cardRemainingSpeech(this.value))
    }.width(this.ringSize).height(this.ringSize).flexShrink(0).accessibilityGroup(true)
  }
}

@Component
struct PeriodLabel {
  @Prop week: boolean = false;
  @Prop labelSize: number = 10;
  @Prop labelWidth: number = 0;

  private fixed(): boolean {
    return this.labelWidth > 0;
  }

  build() {
    Text(this.week ? $r('app.string.card_col_week') : $r('app.string.card_col_5h_short'))
      .fontSize(this.fixed() ? this.labelSize + 'vp' : this.labelSize).fontColor($r('app.color.text_secondary'))
      .maxLines(1).maxFontSize(this.fixed() ? this.labelSize + 'vp' : this.labelSize).minFontSize(LABEL_FLOOR)
      .heightAdaptivePolicy(FIT).textOverflow({ overflow: TextOverflow.Clip })
      .textAlign(this.fixed() ? TextAlign.End : TextAlign.Start)
      .constraintSize({ minWidth: this.labelWidth, maxWidth: this.fixed() ? this.labelWidth : '40%' })
      .flexShrink(this.fixed() ? 0 : 1)
  }
}

@Component
struct PeriodReset {
  @Prop resetAt: number = 0;
  @Prop now: number = 0;
  @Prop clock: boolean = false;
  @Prop textSize: number = 10;

  build() {
    Text(this.clock ? cardResetClock(this.resetAt, this.now) : cardResetLabel(this.resetAt, this.now))
      .fontSize(this.textSize).fontColor($r('app.color.card_reset_text'))
      .maxLines(1).maxFontSize(this.textSize).minFontSize(LABEL_FLOOR).heightAdaptivePolicy(FIT)
      .textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.End).width('100%')
  }
}

@Component
struct AccountLabel {
  @Prop account: CardAccount = new CardAccount();
  @Prop full: boolean = false;
  @Prop nameSize: number = 13;
  @Prop markSize: number = 15;
  @Prop labelWidth: number = 0;
  @Prop lines: number = 1;

  private markGap(): number {
    return Math.round(this.markSize * 0.4);
  }

  private shown(): string {
    return cardFitName(this.label(), this.labelWidth - this.markSize - this.markGap(), this.lines,
      Math.round(this.nameSize * 0.86));
  }

  private label(): string {
    if (this.full) return this.account.name !== '' ? this.account.name : this.account.shortName;
    return this.account.shortName !== '' ? this.account.shortName : this.account.name;
  }

  build() {
    Row({ space: this.markGap() }) {
      CardBrandMark({ logo: this.account.logo, name: this.label(), markSize: this.markSize })
      Text(this.shown()).fontSize(this.nameSize).fontWeight(this.full ? FontWeight.Bold : FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).maxLines(this.lines).maxFontSize(this.nameSize)
        .minFontSize(NAME_FLOOR).heightAdaptivePolicy(FIT).textOverflow({ overflow: TextOverflow.Clip })
        .layoutWeight(1)
    }.width('100%').alignItems(VerticalAlign.Center)
  }
}

@Component
struct RowDivider {
  build() {
    Divider().strokeWidth(0.5).color($r('app.color.card_hairline'))
  }
}

@Component
export struct QuotaCompact {
  @Prop accounts: CardAccount[] = [];

  build() {
    Column() {
      ForEach(this.accounts, (row: CardAccount, index: number) => {
        Column() {
          if (index > 0) {
            RowDivider()
          }
          Row({ space: RING_GAP }) {
            AccountLabel({ account: row, nameSize: this.accounts.length <= 2 ? 14 : 12,
              markSize: this.accounts.length <= 2 ? 16 : 14, lines: this.accounts.length <= 2 ? 2 : 1,
              labelWidth: CONTENT_2X2 - RING_GAP - cardRingSize(this.accounts.length) }).layoutWeight(1)
            CardRing({ value: row.week, logo: row.logo, ringSize: cardRingSize(this.accounts.length) })
          }.width('100%').layoutWeight(1).accessibilityGroup(true)
        }.width('100%').layoutWeight(1).clip(true)
      }, (row: CardAccount, index: number) => index + ':' + JSON.stringify(row))
    }.width('100%').height('100%')
  }
}

@Component
struct MediumPeriod {
  @Prop account: CardAccount = new CardAccount();
  @Prop week: boolean = false;
  @Prop numberSize: number = 11;

  build() {
    Row({ space: 6 }) {
      PeriodLabel({ week: this.week, labelSize: Math.max(8, this.numberSize - 2), labelWidth: this.numberSize * 2.6 })
      CardQuotaBar({ value: this.week ? this.account.week : this.account.fiveHour, logo: this.account.logo, barSize: 5 })
        .layoutWeight(1)
      CardPercent({ value: this.week ? this.account.week : this.account.fiveHour, numberSize: this.numberSize })
    }.width('100%').alignItems(VerticalAlign.Center)
  }
}

@Component
export struct QuotaMedium {
  @Prop accounts: CardAccount[] = [];

  private numberSize(): number {
    return this.accounts.length <= 2 ? 13 : 10;
  }

  build() {
    Column() {
      ForEach(this.accounts, (row: CardAccount, index: number) => {
        Column() {
          if (index > 0) {
            RowDivider()
          }
          Row({ space: 10 }) {
            Row() {
              AccountLabel({ account: row, nameSize: this.accounts.length <= 2 ? 15 : 13,
                markSize: this.accounts.length <= 2 ? 18 : 16, lines: this.accounts.length <= 2 ? 2 : 1,
                labelWidth: LABEL_2X4 })
            }.width('36%')
            Column({ space: this.accounts.length <= 2 ? 6 : 1 }) {
              if (!row.weekOnly) {
                MediumPeriod({ account: row, week: false, numberSize: this.numberSize() })
              }
              MediumPeriod({ account: row, week: true, numberSize: this.numberSize() })
            }.layoutWeight(1).justifyContent(FlexAlign.Center)
          }.width('100%').layoutWeight(1).accessibilityGroup(true)
        }.width('100%').layoutWeight(1).clip(true)
      }, (row: CardAccount, index: number) => index + ':' + JSON.stringify(row))
    }.width('100%').height('100%')
  }
}

@Component
struct LargePeriod {
  @Prop account: CardAccount = new CardAccount();
  @Prop week: boolean = false;
  @Prop now: number = 0;
  @Prop numberSize: number = 15;

  build() {
    Row({ space: 6 }) {
      PeriodLabel({ week: this.week, labelSize: 11 })
      CardPercent({ value: this.week ? this.account.week : this.account.fiveHour, numberSize: this.numberSize,
        fixedWidth: false })
      PeriodReset({ resetAt: this.week ? this.account.weekResetAt : this.account.fiveHourResetAt, now: this.now,
        clock: !this.week })
        .layoutWeight(1)
    }.width('100%').alignItems(VerticalAlign.Bottom)
  }
}

@Component
struct LargeAccount {
  @Prop account: CardAccount = new CardAccount();
  @Prop now: number = 0;
  @Prop roomy: boolean = false;

  build() {
    Column({ space: this.roomy ? 10 : 6 }) {
      Row() {
        AccountLabel({ account: this.account, full: true, nameSize: this.roomy ? 17 : 15,
          markSize: this.roomy ? 20 : 18, labelWidth: CONTENT_4X4 })
      }.width('100%')
      if (this.account.weekOnly) {
        LargePeriod({ account: this.account, week: true, now: this.now, numberSize: this.roomy ? 17 : 15 })
        CardQuotaBar({ value: this.account.week, logo: this.account.logo, barSize: 6 })
      } else {
        Row({ space: 16 }) {
          LargePeriod({ account: this.account, week: false, now: this.now, numberSize: this.roomy ? 17 : 15 })
            .layoutWeight(1)
          LargePeriod({ account: this.account, week: true, now: this.now, numberSize: this.roomy ? 17 : 15 })
            .layoutWeight(1)
        }.width('100%')
        Row({ space: 16 }) {
          CardQuotaBar({ value: this.account.fiveHour, logo: this.account.logo, barSize: 6 }).layoutWeight(1)
          CardQuotaBar({ value: this.account.week, logo: this.account.logo, barSize: 6 }).layoutWeight(1)
        }.width('100%')
      }
    }.width('100%').height('100%').justifyContent(FlexAlign.Center).clip(true).accessibilityGroup(true)
  }
}

@Component
export struct QuotaLarge {
  @Prop accounts: CardAccount[] = [];
  @Prop now: number = 0;

  build() {
    Column() {
      ForEach(this.accounts, (row: CardAccount, index: number) => {
        Column() {
          if (index > 0) {
            RowDivider()
          }
          LargeAccount({ account: row, now: this.now, roomy: this.accounts.length <= 2 }).layoutWeight(1)
        }.width('100%').layoutWeight(1)
      }, (row: CardAccount, index: number) => index + ':' + JSON.stringify(row))
    }.width('100%').height('100%')
  }
}

@Component
export struct CardFooter {
  @Prop updatedAt: number = 0;
  @Prop stale: boolean = false;

  build() {
    Row({ space: 4 }) {
      Text('Cindy').fontSize(11).fontColor($r('app.color.text_tertiary')).maxLines(1).layoutWeight(1)
      if (this.stale) {
        CardStaleMark({ withText: false })
        Text($r('app.string.card_stale')).fontSize(11).fontColor($r('app.color.warn')).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
      }
      if (this.updatedAt > 0) {
        Text($r('app.string.card_updated_at', cardClock(this.updatedAt))).fontSize(11)
          .fontColor($r('app.color.text_tertiary')).maxLines(1).flexShrink(0)
      }
    }.width('100%').constraintSize({ minHeight: 18 })
  }
}

@Component
struct CardHeading {
  @Prop titleKey: string = 'quota';
  @Prop titleSize: number = 14;
  @Prop allComputers: boolean = false;
  @Prop stale: boolean = false;

  build() {
    Row({ space: 6 }) {
      Text(this.titleKey === 'daily' ? $r('app.string.card_today_title') : $r('app.string.card_quota_title'))
        .fontSize(this.titleSize).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).maxLines(1)
        .maxFontSize(this.titleSize).minFontSize(10).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        .displayPriority(PRIORITY_HIGH)
      if (this.stale) {
        CardStaleMark().displayPriority(PRIORITY_MID)
      }
      Blank(4)
      if (this.allComputers) {
        Text($r('app.string.v143_ui_usage_all_computers')).fontSize(12).fontColor($r('app.color.text_secondary')).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.End).flexShrink(1)
          .displayPriority(PRIORITY_LOW)
      }
    }.width('100%').constraintSize({ minHeight: this.titleSize + 6 })
  }
}

@Component
export struct CardEmpty {
  @Prop status: string = '';
  @Prop daily: boolean = false;
  @Prop compact: boolean = true;

  private titleText(): ResourceStr {
    if (this.status === 'snapshot') return $r('app.string.card_no_quota_accounts');
    return this.daily ? $r('app.string.card_empty_usage') : $r('app.string.card_empty_quota');
  }

  private bodyText(): ResourceStr {
    if (this.status === 'snapshot') return '';
    if (this.status === 'unsupported') return $r('app.string.usage_unsupported');
    if (this.status === 'unavailable') return $r('app.string.usage_unavailable');
    return $r('app.string.card_signed_out');
  }

  build() {
    Column({ space: this.compact ? 4 : 6 }) {
      Image($r('app.media.card_cindy_mark')).width(this.compact ? 18 : 22).height(this.compact ? 18 : 22)
      Blank()
      Text(this.titleText()).fontSize(this.compact ? 14 : 16).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).maxLines(2).maxFontSize(this.compact ? 14 : 16).minFontSize(11)
        .heightAdaptivePolicy(FIT).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      if (this.status !== 'snapshot') {
        Text(this.bodyText()).fontSize(this.compact ? 11 : 12).fontColor($r('app.color.text_secondary'))
          .maxLines(this.compact ? 3 : 4).maxFontSize(this.compact ? 11 : 12).minFontSize(9)
          .heightAdaptivePolicy(FIT).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }
    }.width('100%').height('100%').alignItems(HorizontalAlign.Start).clip(true)
  }
}

@Component
export struct CardTrendBars {
  @Prop trend: number[] = [];
  @Prop dates: string[] = [];
  @Prop now: number = 0;
  @Prop labeled: boolean = false;
  @Prop gap: number = 6;

  private isToday(index: number): boolean {
    const iso = this.dates[index] ?? '';
    return iso !== '' && iso === cardLocalDate(this.now);
  }

  build() {
    Column() {
      if (!cardHasTrend(this.trend)) {
        Text($r('app.string.usage_no_history')).fontSize(11).fontColor($r('app.color.text_tertiary')).maxLines(2)
          .maxFontSize(11).minFontSize(9).heightAdaptivePolicy(FIT).textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Center)
      } else {
        Row({ space: this.gap }) {
          ForEach(this.trend, (value: number, index: number) => {
            Column({ space: 4 }) {
              Column() {
                if (cardTrendHeight(value) > 0) {
                  Column().width('100%').height(Math.max(6, cardTrendHeight(value)) + '%').borderRadius(4)
                    .backgroundColor(this.isToday(index) ? $r('app.color.card_trend_today') : $r('app.color.card_trend_bar'))
                } else {
                  Column().width('100%').height(2).borderRadius(1).backgroundColor($r('app.color.card_track'))
                }
              }.width('100%').layoutWeight(1).justifyContent(FlexAlign.End)
              if (this.labeled) {
                Text(cardDayLabel(this.dates[index] ?? '', this.now)).fontSize(10)
                  .fontColor(this.isToday(index) ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
                  .maxLines(1).maxFontSize(10).minFontSize(7).textOverflow({ overflow: TextOverflow.Clip })
                  .constraintSize({ minHeight: 14 })
              }
            }.layoutWeight(1).height('100%')
          }, (value: number, index: number) => index + ':' + value + ':' + (this.dates[index] ?? ''))
        }.width('100%').height('100%').alignItems(VerticalAlign.Bottom)
      }
    }.width('100%').height('100%').justifyContent(FlexAlign.Center)
  }
}

@Component
struct DailyCost {
  @Prop estimatedCost: string = '';
  @Prop estimateIncomplete: boolean = false;
  @Prop valueSize: number = 12;
  @Prop alignEnd: boolean = false;

  build() {
    Column({ space: 1 }) {
      Row({ space: 4 }) {
        Text($r('app.string.card_estimated_cost')).fontSize(11).fontColor($r('app.color.text_secondary')).maxLines(1)
          .maxFontSize(11).minFontSize(8).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        Text(this.estimatedCost !== '' ? this.estimatedCost : $r('app.string.card_estimate_none'))
          .fontSize(this.estimatedCost !== '' ? this.valueSize : 11).fontWeight(FontWeight.Medium)
          .fontColor(this.estimatedCost !== '' ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(0)
      }.alignItems(VerticalAlign.Bottom)
      if (this.estimatedCost !== '' && this.estimateIncomplete) {
        Text($r('app.string.card_estimate_partial')).fontSize(10).fontColor($r('app.color.text_tertiary')).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }.alignItems(this.alignEnd ? HorizontalAlign.End : HorizontalAlign.Start)
  }
}

@Component
export struct DailyCompact {
  @Prop tokens: string = '';
  @Prop estimatedCost: string = '';
  @Prop estimateIncomplete: boolean = false;
  @Prop trend: number[] = [];
  @Prop dates: string[] = [];
  @Prop stale: boolean = false;
  @Prop now: number = 0;

  build() {
    Column({ space: 4 }) {
      CardHeading({ titleKey: 'daily', titleSize: 13, stale: this.stale })
      Row({ space: 4 }) {
        Text(this.tokens !== '' ? this.tokens : '—').fontSize(26).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary')).maxLines(1).minFontSize(16).maxFontSize(26).flexShrink(1)
        Text($r('app.string.card_tokens_unit')).fontSize(11).fontColor($r('app.color.text_secondary')).maxLines(1)
          .margin({ bottom: 3 }).flexShrink(0)
      }.width('100%').alignItems(VerticalAlign.Bottom)
      if (cardShowsCost(this.estimatedCost, this.estimateIncomplete)) {
        DailyCost({ estimatedCost: this.estimatedCost, estimateIncomplete: this.estimateIncomplete, valueSize: 12 })
          .width('100%')
      }
      CardTrendBars({ trend: this.trend, dates: this.dates, now: this.now, labeled: false, gap: 4 })
        .layoutWeight(1).margin({ top: 4 })
    }.width('100%').height('100%').alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct DailyMedium {
  @Prop tokens: string = '';
  @Prop estimatedCost: string = '';
  @Prop estimateIncomplete: boolean = false;
  @Prop trend: number[] = [];
  @Prop dates: string[] = [];
  @Prop stale: boolean = false;
  @Prop now: number = 0;

  build() {
    Column({ space: 6 }) {
      CardHeading({ titleKey: 'daily', titleSize: 14, allComputers: true, stale: this.stale })
      Row({ space: 8 }) {
        Row({ space: 4 }) {
          Text(this.tokens !== '' ? this.tokens : '—').fontSize(30).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).maxLines(1).minFontSize(18).maxFontSize(30).flexShrink(1)
          Text($r('app.string.card_tokens_unit')).fontSize(12).fontColor($r('app.color.text_secondary'))
            .maxLines(1).margin({ bottom: 4 }).flexShrink(0)
        }.layoutWeight(1).alignItems(VerticalAlign.Bottom)
        if (cardShowsCost(this.estimatedCost, this.estimateIncomplete)) {
          DailyCost({ estimatedCost: this.estimatedCost, estimateIncomplete: this.estimateIncomplete, valueSize: 13,
            alignEnd: true }).constraintSize({ maxWidth: '50%' })
        }
      }.width('100%').alignItems(VerticalAlign.Bottom)
      CardTrendBars({ trend: this.trend, dates: this.dates, now: this.now, labeled: false, gap: 8 })
        .layoutWeight(1)
    }.width('100%').height('100%')
  }
}

@Component
export struct DailyLarge {
  @Prop tokens: string = '';
  @Prop estimatedCost: string = '';
  @Prop estimateIncomplete: boolean = false;
  @Prop trend: number[] = [];
  @Prop dates: string[] = [];
  @Prop updatedAt: number = 0;
  @Prop stale: boolean = false;
  @Prop now: number = 0;

  build() {
    Column({ space: 8 }) {
      CardHeading({ titleKey: 'daily', titleSize: 16, allComputers: true })
      Row({ space: 12 }) {
        Column({ space: 2 }) {
          Row({ space: 4 }) {
            Text(this.tokens !== '' ? this.tokens : '—').fontSize(32).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary')).maxLines(1).minFontSize(20).maxFontSize(32).flexShrink(1)
            Text($r('app.string.card_tokens_unit')).fontSize(12).fontColor($r('app.color.text_secondary'))
              .maxLines(1).margin({ bottom: 5 }).flexShrink(0)
          }.alignItems(VerticalAlign.Bottom)
          Text($r('app.string.card_today_tokens')).fontSize(11).fontColor($r('app.color.text_secondary')).maxLines(1)
            .maxFontSize(11).minFontSize(8).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (cardShowsCost(this.estimatedCost, this.estimateIncomplete)) {
          Column({ space: 2 }) {
            Text(this.estimatedCost !== '' ? this.estimatedCost : $r('app.string.card_estimate_none'))
              .fontSize(this.estimatedCost !== '' ? 32 : 14)
              .fontWeight(this.estimatedCost !== '' ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.estimatedCost !== '' ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
              .maxLines(1).minFontSize(this.estimatedCost !== '' ? 18 : 11).maxFontSize(this.estimatedCost !== '' ? 32 : 14)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.End)
            Text(this.estimatedCost !== '' && this.estimateIncomplete ? $r('app.string.card_estimate_partial')
              : $r('app.string.card_estimated_cost')).fontSize(11).fontColor($r('app.color.text_secondary'))
              .maxLines(1).maxFontSize(11).minFontSize(8).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1).alignItems(HorizontalAlign.End)
        }
      }.width('100%').alignItems(VerticalAlign.Bottom)
      Divider().strokeWidth(0.5).color($r('app.color.card_hairline'))
      Row() {
        Text($r('app.string.card_recent_7_days')).fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).maxLines(1).maxFontSize(13).minFontSize(10)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Text($r('app.string.card_tokens_unit')).fontSize(11).fontColor($r('app.color.text_secondary')).maxLines(1)
      }.width('100%')
      CardTrendBars({ trend: this.trend, dates: this.dates, now: this.now, labeled: true, gap: 10 })
        .layoutWeight(1)
      CardFooter({ updatedAt: this.updatedAt, stale: this.stale })
    }.width('100%').height('100%')
  }
}
