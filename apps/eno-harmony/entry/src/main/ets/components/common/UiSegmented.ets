import { CapsuleSegmentButtonV2, ColorMetrics, LengthMetrics, SegmentButtonV2ItemOptions, SegmentButtonV2Items } from '@kit.ArkUI';
import { UI_COLOR_MODE_STORAGE_KEY, UI_RADIUS_PILL, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { uiAccessibleString } from './UiAccessibility';

const SEGMENT_TAP_DISTANCE = 8;

function segmentColor(color: Resource, _colorMode: number): ColorMetrics {
  return ColorMetrics.resourceColor(color);
}

@Component
export struct UiSegmented {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private colorMode: number = -1;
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
        CapsuleSegmentButtonV2({
          items: this.nativeItems(),
          selectedIndex: this.selectedIndex,
          buttonBackgroundColor: segmentColor($r('sys.color.segment_button_v2_tab_button_background'), this.colorMode),
          itemSelectedBackgroundColor: segmentColor($r('sys.color.segment_button_v2_tab_selected_item_background'), this.colorMode),
          itemFontColor: segmentColor($r('sys.color.font_secondary'), this.colorMode),
          itemSelectedFontColor: segmentColor($r('sys.color.font_primary'), this.colorMode),
          buttonMinHeight: LengthMetrics.vp(UI_TOUCH_TARGET_MIN),
          buttonPadding: LengthMetrics.vp(UI_SPACE_TIGHT),
          itemMinHeight: LengthMetrics.vp(UI_TOUCH_TARGET_MIN - 2 * UI_SPACE_TIGHT),
          buttonBorderRadius: LengthMetrics.vp(UI_RADIUS_PILL),
          itemBorderRadius: LengthMetrics.vp(UI_RADIUS_PILL),
        })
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
