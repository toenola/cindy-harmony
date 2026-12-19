import { UI_SPACE_INLINE, UI_SPACE_TIGHT } from '../components/UiKit';
import { TaskHeaderTitleSpace } from './TaskSplitLayout';

@Component
export struct TaskCenteredHeader {
  @Require @BuilderParam leading: () => void;
  @Require @BuilderParam title: () => void;
  @Require @BuilderParam trailing: () => void;
  @Prop gap: number = UI_SPACE_TIGHT;
  private leadingSize: SizeResult = { width: 0, height: 0 };
  private titleSize: SizeResult = { width: 0, height: 0 };
  private trailingSize: SizeResult = { width: 0, height: 0 };
  private barWidth: number = 0;
  private barHeight: number = 0;
  private titleX: number = 0;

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
    return { width: this.barWidth, height: this.barHeight };
  }

  onPlaceChildren(_self: GeometryInfo, children: Layoutable[], _constraint: ConstraintSizeOptions): void {
    children[0].layout({ x: UI_SPACE_INLINE, y: (this.barHeight - this.leadingSize.height) / 2 });
    children[1].layout({ x: this.titleX, y: (this.barHeight - this.titleSize.height) / 2 });
    children[2].layout({ x: this.barWidth - UI_SPACE_INLINE - this.trailingSize.width,
      y: (this.barHeight - this.trailingSize.height) / 2 });
  }

  build() {
    ForEach(['leading', 'title', 'trailing'], (part: string) => {
      if (part === 'leading') {
        Row() { this.leading() }
      } else if (part === 'title') {
        Row() { this.title() }.clip(true)
      } else {
        Row({ space: this.gap }) { this.trailing() }.clip(false)
      }
    }, (part: string): string => part)
  }
}
