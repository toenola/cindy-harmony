import { DrawerGesture } from './TaskDrawer';
import { FrameCallback, LengthMetrics, window } from '@kit.ArkUI';
import { SheetBase } from './UiSurfaceModifiers';
import { UI_GLASS_SCOPE } from './UiGlassScope';
import { PANE_SHEET_HANDLE_EXTENT, PaneSheetDrag, paneSheetDragLimit,
  paneSheetInputScrollDelta, paneSheetRestExtent, paneSheetScrimScale, paneSheetUsesEdgePan } from './PaneSheetExtent';
import { PaneSheetScrollConnection, paneSheetScroll } from './PaneSheetScroll';
import { UI_COLOR_MODE_STORAGE_KEY, UI_CURVE_ENTER, UI_CURVE_EXIT, UI_FONT_TITLE_S, UI_MOTION_BASE,
  UI_MOTION_FAST, UI_RADIUS_PILL, UI_SPACE_SECTION } from '../UiKit';

let paneSheetNodeSequence: number = 0;

export function paneSheetNodeId(): string {
  return 'pane-sheet-' + ++paneSheetNodeSequence;
}

class PaneSheetLayoutCallback extends FrameCallback {
  private readonly afterLayout: () => void;

  constructor(afterLayout: () => void) {
    super();
    this.afterLayout = afterLayout;
  }

  onIdle(_timeLeftInNano: number): void {
    this.afterLayout();
  }
}

@Component
export struct UiPaneSheet {
  @Prop heading: ResourceStr = '';
  @Prop initiallyExpanded: boolean = false;
  @Prop independentContent: boolean = false;
  @Prop ownHeader: boolean = false;
  @Prop showHeaderClose: boolean = true;
  @Prop hasFooter: boolean = false;
  @Prop fitContent: boolean = false;
  @Prop scrollBody: boolean = true;
  @Prop bodyUnderSystemBar: boolean = false;
  @Prop @Watch('syncKeyboardGap') keyboardInset: number = 0;
  @Prop alignToKeyboardTop: boolean = false;
  @Prop windowScrim: boolean = false;
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop useWindowKeyboardInset: boolean = false;
  @Prop @Watch('scheduleInputReveal') focusedInputId: string = '';
  @Prop extendSystemBottom: boolean = true;
  @Prop edgeFade: boolean = false;
  @Prop @Watch('restoreContentPosition') contentDepth: number = 0;
  @BuilderParam headerLeading: () => void = this.emptyContent;
  @BuilderParam headerAction: () => void = this.emptyContent;
  @BuilderParam footer: () => void = this.emptyContent;
  @BuilderParam content: () => void = this.emptyContent;
  @BuilderParam nestedContent: (scroll: PaneSheetScrollConnection) => void = this.emptyNestedContent;
  onRequestClose: () => void = (): void => {};
  onHeaderClose?: () => void;
  onDismissed: () => void = (): void => {};
  @State private paneExtent: number = 0;
  @State private keyboardGap: number = 0;
  private paneBottom: number = 0;
  @State private expanded: boolean = false;
  @State private draggedExtent: number = 0;
  @State private dragging: boolean = false;
  @State private independentPreview: boolean = false;
  @State private contentExtent: number = 0;
  @State private headingExtent: number = 0;
  @State private systemBottomInset: number = 0;
  @State private footerExtent: number = 0;
  private hostWindow?: window.Window;
  private mounted: boolean = false;
  private inputRevealScheduled: boolean = false;
  private bodyViewport: number = 0;
  @State private windowKeyboardInset: number = 0;
  private linkedPan: boolean = false;
  private panePan: boolean = false;
  private pendingPanePan: boolean = false;
  private readonly keyboardChanged = (height: number): void => {
    this.windowKeyboardInset = this.getUIContext().px2vp(height);
  };
  private panOffset: number = 0;
  private scrollDragging: boolean = false;
  private shownDepth: number = 0;
  private readonly contentOffsets: number[] = [];
  private readonly bodyScroller: Scroller = new Scroller();
  private readonly bodyScrollId: string = paneSheetNodeId();
  private readonly drag: PaneSheetDrag = new PaneSheetDrag();
  private readonly scroll: PaneSheetScrollConnection = new PaneSheetScrollConnection(
    (content: number, viewport: number, independentPreview: boolean, chrome?: number): void => {
      if (independentPreview) {
        this.independentPreview = true;
        return;
      }
      if (this.scrollBody) return;
      this.recordContent(content + (chrome ?? Math.max(0, this.bodyViewport - viewport)));
    },
    (offset: number, position: number): number => this.scrollDrag(offset, position),
    (velocity: number): boolean => this.releaseScroll(velocity),
    (): void => this.cancelScroll());

  @Builder
  private emptyContent() {}

  @Builder
  private emptyNestedContent(_scroll: PaneSheetScrollConnection) {}

  aboutToAppear(): void {
    this.expanded = this.initiallyExpanded;
    this.mounted = true;
    window.getLastWindow(this.getUIContext().getHostContext()).then((win: window.Window): void => {
      if (!this.mounted) return;
      this.hostWindow = win;
      if (this.useWindowKeyboardInset) {
        this.keyboardChanged(win.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect.height);
        win.on('keyboardHeightChange', this.keyboardChanged);
      }
      const area = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.systemBottomInset = this.getUIContext().px2vp(area.bottomRect.height);
      this.syncKeyboardGap();
    }).catch((): void => {});
  }

  aboutToDisappear(): void {
    this.mounted = false;
    if (this.useWindowKeyboardInset) this.hostWindow?.off('keyboardHeightChange', this.keyboardChanged);
    this.hostWindow = undefined;
  }

  private effectiveKeyboardInset(): number {
    return this.useWindowKeyboardInset ? this.windowKeyboardInset : this.keyboardInset;
  }

  private scrimEdges(): SafeAreaEdge[] {
    if (this.windowScrim) {
      return this.coversSystemBottom()
        ? [SafeAreaEdge.TOP, SafeAreaEdge.START, SafeAreaEdge.END, SafeAreaEdge.BOTTOM]
        : [SafeAreaEdge.TOP, SafeAreaEdge.START, SafeAreaEdge.END];
    }
    return this.coversSystemBottom() ? [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM] : [SafeAreaEdge.TOP];
  }

  private scheduleInputReveal(): void {
    if (this.dragging || this.inputRevealScheduled || !this.scrollBody || this.focusedInputId === '' ||
      this.effectiveKeyboardInset() <= 0) return;
    this.inputRevealScheduled = true;
    this.getUIContext().postFrameCallback(new PaneSheetLayoutCallback((): void => {
      this.inputRevealScheduled = false;
      this.revealFocusedInput();
    }));
  }

  private revealFocusedInput(): void {
    if (this.dragging || !this.mounted || this.focusedInputId === '' || this.effectiveKeyboardInset() <= 0) return;
    const context = this.getUIContext();
    const geometry = context.getComponentUtils();
    const field = geometry.getRectangleById(this.focusedInputId);
    const viewport = geometry.getRectangleById(this.bodyScrollId);
    const delta = paneSheetInputScrollDelta(field.windowOffset.y, field.size.height,
      viewport.windowOffset.y, viewport.size.height);
    if (delta !== 0) this.bodyScroller.scrollBy(0, context.px2vp(delta));
  }

  private restoreContentPosition(): void {
    if (this.contentDepth > this.shownDepth) this.contentOffsets[this.shownDepth] = this.bodyScroller.currentOffset()?.yOffset ?? 0;
    const offset = this.contentDepth < this.shownDepth ? this.contentOffsets[this.contentDepth] : 0;
    this.shownDepth = this.contentDepth;
    this.bodyScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
    if (offset === 0) return;
    this.getUIContext().postFrameCallback(new PaneSheetLayoutCallback((): void => {
      if (this.mounted) this.bodyScroller.scrollTo({ xOffset: 0, yOffset: offset, animation: false });
    }));
  }

  private syncKeyboardGap(): void {
    if (!this.alignToKeyboardTop || this.hostWindow === undefined) return;
    if (this.effectiveKeyboardInset() <= 0 || this.paneBottom <= 0) {
      this.keyboardGap = 0;
      return;
    }
    const rect = this.hostWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect;
    const keyboardTop = this.getUIContext().px2vp(rect.top);
    this.keyboardGap = rect.height > 0
      ? Math.max(0, Math.min(this.systemBottomInset, keyboardTop - this.paneBottom)) : 0;
  }

  private coversSystemBottom(): boolean {
    return this.extendSystemBottom && this.effectiveKeyboardInset() <= 0;
  }

  private bottomInset(): number {
    return this.coversSystemBottom() ? this.systemBottomInset : 0;
  }

  private chromeExtent(): number {
    return PANE_SHEET_HANDLE_EXTENT + this.headingExtent + this.footerExtent + this.bottomInset();
  }

  private measuredExtent(): number {
    return this.contentExtent + this.chromeExtent();
  }

  private restExtent(): number {
    return paneSheetRestExtent(this.paneExtent, this.effectiveKeyboardInset(), this.measuredExtent(), this.expanded, this.fitContent && this.contentExtent > 0);
  }

  private maximumDragExtent(): number {
    if (this.fitContent) return this.restExtent();
    return paneSheetDragLimit(this.paneExtent, this.effectiveKeyboardInset(), this.measuredExtent(), this.restExtent(), this.independentContent || this.independentPreview);
  }

  private panelExtent(): number {
    return this.dragging ? Math.max(this.restExtent(), this.draggedExtent) : this.restExtent();
  }

  private panelOffset(): number {
    return this.keyboardGap + (this.dragging ? Math.max(0, this.restExtent() - this.draggedExtent) : 0);
  }

  private recordContent(extent: number): void {
    const next = Math.max(0, extent);
    if (next !== this.contentExtent) this.contentExtent = next;
    if (this.independentPreview) this.independentPreview = false;
  }

  private beginDrag(position: number): void {
    this.drag.begin(this.restExtent(), position);
    this.draggedExtent = this.drag.extent;
    this.dragging = true;
  }

  private dragBy(offset: number, position: number): number {
    const remaining = this.drag.consume(offset, position, this.maximumDragExtent());
    this.draggedExtent = this.drag.extent;
    return remaining;
  }

  private scrollDrag(offset: number, position: number): number {
    if (!this.scrollDragging) {
      this.beginDrag(position);
      this.scrollDragging = true;
    }
    return this.dragBy(offset, position);
  }

  private releaseScroll(velocity: number): boolean {
    if (!this.scrollDragging) return false;
    const belowMaximum = this.drag.extent < this.maximumDragExtent();
    this.scrollDragging = false;
    this.finishDrag(velocity);
    return belowMaximum;
  }

  private cancelScroll(): void {
    if (!this.scrollDragging) return;
    this.scrollDragging = false;
    this.resetDrag();
  }

  private parallelScroll(others: GestureRecognizer[]): GestureRecognizer | undefined {
    this.linkedPan = false;
    let scrollRecognizer: GestureRecognizer | undefined;
    for (const recognizer of others) {
      if (recognizer.getType() !== GestureControl.GestureType.PAN_GESTURE) continue;
      if (!recognizer.isBuiltIn() || !this.scroll.matchesTarget(recognizer.getEventTargetInfo())) return undefined;
      scrollRecognizer = recognizer;
    }
    this.linkedPan = scrollRecognizer !== undefined;
    return scrollRecognizer;
  }

  private startPan(offset: number): void {
    this.scroll.measure();
    this.pendingPanePan = true;
    this.movePan(offset);
  }

  private movePan(offset: number): void {
    if (this.pendingPanePan && offset !== 0) {
      this.pendingPanePan = false;
      this.panePan = !this.linkedPan || paneSheetUsesEdgePan(offset, this.scroll.offset(), this.scroll.isAtEnd(),
        this.restExtent(), this.maximumDragExtent());
      if (this.panePan) {
        this.scrollDragging = false;
        this.scroll.setPanePan(true);
        this.panOffset = 0;
        this.beginDrag(this.scroll.offset());
      }
    }
    if (!this.panePan || !this.dragging) return;
    const delta = this.panOffset - offset;
    this.panOffset = offset;
    this.scroll.scrollBy(this.dragBy(delta, this.scroll.offset()));
  }

  private endPan(event?: GestureEvent): void {
    this.pendingPanePan = false;
    if (!this.panePan) return;
    if (event !== undefined) {
      this.movePan(event.offsetY);
      this.finishDrag(event.velocityY);
    } else {
      this.resetDrag();
    }
    this.panePan = false;
    this.scroll.setPanePan(false);
  }

  private resetDrag(): void {
    if (!this.dragging) return;
    this.getUIContext().animateTo({ duration: UI_MOTION_FAST, curve: UI_CURVE_ENTER }, () => {
      this.dragging = false;
    });
  }

  private finishDrag(velocity: number): void {
    if (!this.dragging) return;
    this.getUIContext().animateTo({ duration: UI_MOTION_FAST, curve: UI_CURVE_ENTER }, () => {
      this.dragging = false;
      this.expanded = this.drag.settle(velocity, this.maximumDragExtent(), this.expanded, this.onRequestClose);
    });
  }

  @Builder
  private panelBody() {
    Column() {
      Row() {
        Row().width(36).height(4).borderRadius(UI_RADIUS_PILL)
          .backgroundColor($r('app.color.text_tertiary'))
      }
      .width('100%').height(PANE_SHEET_HANDLE_EXTENT).justifyContent(FlexAlign.Center)
      .accessibilityLevel('no')

      if (!this.ownHeader) {
        Row({ space: 8 }) {
          this.headerLeading()
          Text(this.heading).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).layoutWeight(1).maxLines(2)
          this.headerAction()
          if (this.showHeaderClose) {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.xmark')).fontSize(20)
                .fontColor([$r('app.color.text_primary')]).accessibilityLevel('no')
            }
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .width(44).height(44).padding(0)
            .accessibilityText($r('app.string.v131_close'))
            .onClick(() => {
              if (this.onHeaderClose !== undefined) this.onHeaderClose();
              else this.onRequestClose();
            })
          }
        }
        .width('100%').padding({ left: 16, right: 12 })
        .onAreaChange((_old: Area, area: Area) => { this.headingExtent = Number(area.height); })
      }
      if (this.scrollBody) {
        Scroll(this.bodyScroller) {
          Column() {
            Column() { this.content() }.width('100%')
              .onAreaChange((_old: Area, area: Area) => {
                this.recordContent(Number(area.height));
              })
          }.width('100%').padding({ bottom: this.bodyUnderSystemBar ? this.bottomInset() : 0 })
        }
        .width('100%')
        .align(Alignment.TopStart)
        .layoutWeight(1)
        .id(this.bodyScrollId)
        .fadingEdge(this.edgeFade, { fadingEdgeLength: LengthMetrics.vp(UI_SPACE_SECTION) })
        .attributeModifier(paneSheetScroll(this.scroll, this.bodyScroller))
        .onAreaChange(() => this.scheduleInputReveal())
      } else {
        Column() { this.nestedContent(this.scroll) }.width('100%').layoutWeight(1)
          .onAreaChange((_old: Area, area: Area) => {
            this.bodyViewport = Number(area.height);
            this.scroll.measure();
          })
      }
      if (this.hasFooter) {
        Column() { this.footer() }.width('100%').flexShrink(0)
          .onAreaChange((_old: Area, area: Area) => { this.footerExtent = Number(area.height); })
      }
    }
    .width('100%')
    .height(this.panelExtent())
    .opacity(this.fitContent && this.contentExtent <= 0 ? 0 : 1)
    .attributeModifier(new SheetBase(this.glassColorMode))
    .translate({ y: this.panelOffset() })
    .customProperty(UI_GLASS_SCOPE, true)
    .clip(false)
    .padding({ bottom: this.bodyUnderSystemBar ? 0 : this.bottomInset() })
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM],
      this.coversSystemBottom() ? [LayoutSafeAreaEdge.BOTTOM] : [])
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.linkedPan = false;
    })
    .shouldRecognizerParallelWith((_current: GestureRecognizer, others: GestureRecognizer[]) => this.parallelScroll(others))
    .gesture(PanGesture({ direction: PanDirection.Vertical, distance: 5 })
      .onActionStart((event: GestureEvent) => this.startPan(event.offsetY))
      .onActionUpdate((event: GestureEvent) => this.movePan(event.offsetY))
      .onActionEnd((event: GestureEvent) => this.endPan(event))
      .onActionCancel(() => this.endPan()))
    .transition(TransitionEffect.asymmetric(
      TransitionEffect.move(TransitionEdge.BOTTOM).animation({ duration: UI_MOTION_BASE, curve: UI_CURVE_ENTER }),
      TransitionEffect.move(TransitionEdge.BOTTOM).animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_EXIT })))
  }

  @Builder
  private pane() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row().width('100%').height('100%')
        .backgroundColor($r('app.color.overlay'))
        .scale({ y: paneSheetScrimScale(this.paneExtent, this.keyboardGap), centerY: 0 })
        .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
          this.scrimEdges())
        .accessibilityLevel('no')
        .onClick(() => this.onRequestClose())
        .transition(TransitionEffect.OPACITY.animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_ENTER }))
      if (this.paneExtent > 0) {
        this.panelBody()
      }
    }
    .width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], this.coversSystemBottom() ? [SafeAreaEdge.BOTTOM] : [])
    .onAreaChange((_old: Area, area: Area) => {
      const extent = Number(area.height);
      this.paneBottom = Number(area.globalPosition.y) + extent;
      this.syncKeyboardGap();
      if (extent > 0 && extent !== this.paneExtent) {
        this.scrollDragging = false;
        this.dragging = false;
        this.paneExtent = extent;
      }
    })
    .onTouch((event: TouchEvent): void => DrawerGesture.reserve(event))
    .onDisAppear(() => this.onDismissed())
  }

  build() {
    if (this.useWindowKeyboardInset) {
      Column() {
        this.pane()
      }.width('100%').height('100%').padding({ bottom: this.windowKeyboardInset })
        .expandSafeArea([SafeAreaType.KEYBOARD], [SafeAreaEdge.BOTTOM])
    } else {
      this.pane()
    }
  }

}
