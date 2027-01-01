import { getSystemFontSizeScale, UI_FONT_CAPTION, UI_SPACE_INLINE, UI_SPACE_TIGHT } from '../components/UiKit';
import { TaskHeaderTitleSpace } from './TaskSplitLayout';

@Component
export struct TaskCenteredHeader {
  @Require @BuilderParam leading: () => void;
  @Require @BuilderParam title: () => void;
  @Require @BuilderParam trailing: () => void;
  @Prop gap: number = UI_SPACE_TIGHT;
  @Prop titleText: string = '';
  @Prop statusText: string = '';
  @Prop statusColor: ResourceColor = $r('app.color.chat_text_secondary');
  onStatusPress?: () => void;
  private leadingSize: SizeResult = { width: 0, height: 0 };
  private titleSize: SizeResult = { width: 0, height: 0 };
  private trailingSize: SizeResult = { width: 0, height: 0 };
  private barWidth: number = 0;
  private barHeight: number = 0;
  private titleX: number = 0;
  private statusX: number = 0;
  private statusSize: SizeResult = { width: 0, height: 0 };

  private spokenTitle(): string {
    return this.statusText ? this.titleText + ' · ' + this.statusText : this.titleText;
  }

  onMeasureSize(_self: GeometryInfo, children: Measurable[], constraint: ConstraintSizeOptions): SizeResult {
    this.barWidth = Number(constraint.maxWidth);
    const sideLimit = Math.max(0, this.barWidth / 2 - UI_SPACE_INLINE);
    const sideConstraint: ConstraintSizeOptions = { maxWidth: sideLimit, maxHeight: constraint.maxHeight };
    this.leadingSize = children[0].measure(sideConstraint);
    this.trailingSize = children[2].measure(sideConstraint);
    const titleSpace = new TaskHeaderTitleSpace(this.barWidth, this.leadingSize.width, this.trailingSize.width,
      UI_SPACE_INLINE + this.gap);
    this.titleSize = children[1].measure({ maxWidth: titleSpace.width(), maxHeight: constraint.maxHeight });
    this.titleX = titleSpace.titleX(this.titleSize.width);
    this.barHeight = Math.max(Number(constraint.minHeight ?? 0), this.leadingSize.height, this.titleSize.height,
      this.trailingSize.height);
    if (children.length > 3) {
      this.statusX = titleSpace.statusX(this.titleSize.width, this.gap);
      const minimumStatusWidth = 3 * Number.parseFloat(UI_FONT_CAPTION) * getSystemFontSizeScale();
      const statusWidth = titleSpace.statusWidth(this.titleSize.width, this.gap, minimumStatusWidth);
      this.statusSize = children[3].measure({ maxWidth: statusWidth, maxHeight: statusWidth > 0 ? this.barHeight : 0 });
    }
    return { width: this.barWidth, height: this.barHeight };
  }

  onPlaceChildren(_self: GeometryInfo, children: Layoutable[], _constraint: ConstraintSizeOptions): void {
    children[0].layout({ x: UI_SPACE_INLINE, y: (this.barHeight - this.leadingSize.height) / 2 });
    children[1].layout({ x: this.titleX, y: (this.barHeight - this.titleSize.height) / 2 });
    children[2].layout({ x: this.barWidth - UI_SPACE_INLINE - this.trailingSize.width,
      y: (this.barHeight - this.trailingSize.height) / 2 });
    if (children.length > 3) {
      children[3].layout({ x: this.statusX, y: (this.barHeight - this.statusSize.height) / 2 });
    }
  }

  build() {
    ForEach(this.statusText ? ['leading', 'title', 'trailing', 'status'] : ['leading', 'title', 'trailing'], (part: string) => {
      if (part === 'leading') {
        Row({ space: this.gap }) { this.leading() }
      } else if (part === 'title') {
        Row() { this.title() }.clip(true)
          .accessibilityGroup(this.titleText.length > 0)
          .accessibilityText(this.spokenTitle())
      } else if (part === 'trailing') {
        Row({ space: this.gap }) { this.trailing() }.clip(false)
      } else {
        Row() {
          Text(this.statusText).fontSize(UI_FONT_CAPTION).fontColor(this.statusColor)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        }.clip(true).accessibilityLevel('no-hide-descendants').onClick((): void => { this.onStatusPress?.(); })
      }
    }, (part: string): string => part)
  }
}
