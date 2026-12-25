import { CapsuleSegmentButtonV2, SegmentButtonV2ItemOptions, SegmentButtonV2Items } from '@kit.ArkUI';
import { uiAccessibleString } from './UiAccessibility';

const SEGMENT_TAP_DISTANCE = 8;

@Component
export struct UiSegmented {
  @Require @Prop labels: ResourceStr[] = [];
  @Require @Prop selectedIndex: number = 0;
  @Prop disabledIndexes: number[] = [];
  @State private visualHeight: number = 0;
  onSelectionChange: (index: number) => void = () => {};

  private nativeItems(): SegmentButtonV2Items {
    return new SegmentButtonV2Items(this.labels.map((label: ResourceStr, index: number): SegmentButtonV2ItemOptions => {
      return { text: label, enabled: !this.disabledIndexes.includes(index) };
    }));
  }

  private activate(index: number): void {
    if (index !== this.selectedIndex && !this.disabledIndexes.includes(index)) this.onSelectionChange(index);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        CapsuleSegmentButtonV2({ items: this.nativeItems(), selectedIndex: this.selectedIndex })
      }.hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS).focusable(false).accessibilityLevel('no-hide-descendants')
        .onAreaChange((_old: Area, area: Area): void => { this.visualHeight = Number(area.height); })
      Row() {
        ForEach(this.labels, (_label: ResourceStr, index: number) => {
          Button({ type: ButtonType.Normal, stateEffect: false }) {}
            .layoutWeight(1).height('100%').padding(0).backgroundColor(Color.Transparent)
            .focusable(!this.disabledIndexes.includes(index)).enabled(!this.disabledIndexes.includes(index))
            .accessibilityLevel('yes').accessibilityText(uiAccessibleString(this.getUIContext(), this.labels[index]))
            .accessibilitySelected(index === this.selectedIndex)
            .onClick((): void => this.activate(index), SEGMENT_TAP_DISTANCE)
        }, (_label: ResourceStr, index: number): string => String(index))
      }.width('100%').height(this.visualHeight).position({ x: 0, y: 0 })
    }
  }
}
