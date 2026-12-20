import { workerSheetMaxHeight } from '../../core/tasks/WorkerSheetLayout';
import { window } from '@kit.ArkUI';
import { SheetBase } from './UiSurfaceModifiers';
import { UI_GLASS_SCOPE } from './UiGlassScope';
import { PANE_SHEET_HANDLE_EXTENT, paneSheetTallExtent, paneSheetScrimScale } from './PaneSheetExtent';
import { UI_CURVE_ENTER, UI_CURVE_EXIT, UI_FONT_TITLE_S, UI_MOTION_BASE,
  UI_MOTION_FAST, UI_RADIUS_PILL } from '../UiKit';

export enum UiPaneSheetDetent {
  Content,
  Medium,
  Tall,
  Large,
}

const PANE_SHEET_DISMISS_DISTANCE = 72;

/** Mount as the last overlay in the owning pane, above its content and below full-screen previews. */
@Component
export struct UiPaneSheet {
  @Prop heading: ResourceStr = '';
  @Prop ownHeader: boolean = false;
  @Prop showHeaderClose: boolean = true;
  @Prop cappedAtTwoThirds: boolean = false;
  @Prop hasFooter: boolean = false;
  @Prop detent: UiPaneSheetDetent = UiPaneSheetDetent.Content;
  @Prop canExpand: boolean = false;
  @Prop scrollBody: boolean = true;
  @Prop fitContentExtent: number = 0;
  @Prop @Watch('syncKeyboardGap') keyboardInset: number = 0;
  @Prop alignToKeyboardTop: boolean = false;
  @Prop extendSystemBottom: boolean = true;
  @BuilderParam headerAction: () => void = this.emptyContent;
  @BuilderParam footer: () => void = this.emptyContent;
  @BuilderParam content: () => void = this.emptyContent;
  onRequestClose: () => void = (): void => {};
  onDismissed: () => void = (): void => {};
  @Prop bodyTopAligned: boolean = false;
  @State private paneExtent: number = 0;
  @State private keyboardGap: number = 0;
  private paneBottom: number = 0;
  @State private atLargeDetent: boolean = false;
  @State private dragExtent: number = 0;
  @State private headingExtent: number = 0;
  /** 导航指示条高度（vp）。弹层容器延伸到屏幕底边，面板内容在此之上留白。 */
  @State private systemBottomInset: number = 0;
  @State private windowExtent: number = 0;
  private hostWindow?: window.Window;
  private mounted: boolean = false;
  private readonly onWindowSize = (size: window.Size): void => {
    this.windowExtent = this.getUIContext().px2vp(size.height);
  };
  private footerExtent: number = 0;
  private surfaceExtent: number = 0;
  private dragStartExtent: number = 0;
  @Builder
  private emptyContent() {}

  aboutToAppear(): void {
    this.mounted = true;
    window.getLastWindow(this.getUIContext().getHostContext()).then((win: window.Window): void => {
      if (!this.mounted) return;
      if (this.alignToKeyboardTop || this.cappedAtTwoThirds) this.hostWindow = win;
      if (this.cappedAtTwoThirds) {
        this.syncWindowExtent();
        win.on('windowSizeChange', this.onWindowSize);
      }
      const area = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.systemBottomInset = this.getUIContext().px2vp(area.bottomRect.height);
      this.syncKeyboardGap();
    }).catch((): void => {});
  }

  aboutToDisappear(): void {
    this.mounted = false;
    if (this.cappedAtTwoThirds) this.hostWindow?.off('windowSizeChange', this.onWindowSize);
    this.hostWindow = undefined;
  }

  private syncWindowExtent(): void {
    if (!this.cappedAtTwoThirds || this.hostWindow === undefined) return;
    const value = this.getUIContext().px2vp(this.hostWindow.getWindowProperties().windowRect.height);
    if (value !== this.windowExtent) this.windowExtent = value;
  }

  private syncKeyboardGap(): void {
    if (!this.alignToKeyboardTop || this.hostWindow === undefined) return;
    if (this.keyboardInset <= 0 || this.paneBottom <= 0) {
      this.keyboardGap = 0;
      return;
    }
    const rect = this.hostWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect;
    const keyboardTop = this.getUIContext().px2vp(rect.top);
    this.keyboardGap = rect.height > 0
      ? Math.max(0, Math.min(this.systemBottomInset, keyboardTop - this.paneBottom)) : 0;
  }

  private coversSystemBottom(): boolean {
    return this.extendSystemBottom && this.keyboardInset <= 0;
  }

  private maxExtent(): number {
    if (this.cappedAtTwoThirds) return workerSheetMaxHeight(this.paneExtent, this.windowExtent);
    return this.paneExtent > 0 ? Math.max(1, Math.floor(this.paneExtent * 0.92)) : 1;
  }

  private minimumExtent(): number {
    const reserved = this.hasFooter ? 22 + (this.ownHeader ? 0 : 44) + this.footerExtent
      + (this.coversSystemBottom() ? this.systemBottomInset : 0) : 96;
    return Math.min(Math.max(96, reserved), this.maxExtent());
  }

  private panelExtent(): string {
    if (this.dragExtent > 0) return `${Math.min(this.dragExtent, this.maxExtent()) / this.paneExtent * 100}%`;
    if (this.cappedAtTwoThirds) return '100%';
    if (this.atLargeDetent || this.detent === UiPaneSheetDetent.Large) return '92%';
    if (this.detent === UiPaneSheetDetent.Medium) return '55%';
    if (this.detent === UiPaneSheetDetent.Tall) return this.tallExtent();
    return 'auto';
  }

  private tallExtent(): string {
    return paneSheetTallExtent(this.paneExtent, this.fitContentExtent, PANE_SHEET_HANDLE_EXTENT
      + (this.ownHeader ? 0 : this.headingExtent) + (this.coversSystemBottom() ? this.systemBottomInset : 0));
  }

  private finishDrag(distance: number): void {
    this.dragExtent = 0;
    if (this.cappedAtTwoThirds) {
      if (distance >= PANE_SHEET_DISMISS_DISTANCE) this.onRequestClose();
      return;
    }
    if (distance <= -36 && this.canExpand && this.detent !== UiPaneSheetDetent.Large) {
      this.atLargeDetent = true;
    } else if (distance >= PANE_SHEET_DISMISS_DISTANCE) {
      if (this.atLargeDetent) this.atLargeDetent = false;
      else this.onRequestClose();
    }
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
      .gesture(PanGesture({ direction: PanDirection.Vertical, distance: 5 })
        .onActionStart(() => { this.dragStartExtent = this.surfaceExtent; })
        .onActionUpdate((event: GestureEvent) => {
          if (this.dragStartExtent <= 0) return;
          const max = this.canExpand ? this.maxExtent() : this.dragStartExtent;
          this.dragExtent = Math.max(this.minimumExtent(), Math.min(max, this.dragStartExtent - event.offsetY));
        })
        .onActionEnd((event: GestureEvent) => this.finishDrag(event.offsetY))
        .onActionCancel(() => { this.dragExtent = 0; }))

      if (!this.ownHeader) {
        Row({ space: 8 }) {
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
            .onClick(() => this.onRequestClose())
          }
        }
        .width('100%').padding({ left: 16, right: 12 })
        .onAreaChange((_old: Area, area: Area) => { this.headingExtent = Number(area.height); })
      }
      if (this.scrollBody) {
        Scroll() {
          Column() { this.content() }.width('100%')
        }
        .width('100%')
        .align(this.bodyTopAligned ? Alignment.TopStart : Alignment.Center)
        .layoutWeight(this.detent === UiPaneSheetDetent.Content && this.dragExtent === 0 &&
          !this.atLargeDetent ? 0 : 1)
      } else {
        Column() { this.content() }.width('100%').layoutWeight(1)
      }
      if (this.hasFooter) {
        Column() { this.footer() }.width('100%').flexShrink(0)
          .onAreaChange((_old: Area, area: Area) => { this.footerExtent = Number(area.height); })
      }
    }
    .width('100%')
    .height(this.panelExtent())
    .constraintSize({ maxHeight: this.maxExtent() })
    .attributeModifier(new SheetBase())
    .translate({ y: this.keyboardGap })
    .customProperty(UI_GLASS_SCOPE, true)
    .clip(false)
    // 固定/auto 高度的组件无法向下 expandSafeArea；改由外层 Stack 延伸到底边，面板贴底并为指示条留白。
    .padding({ bottom: this.coversSystemBottom() ? this.systemBottomInset : 0 })
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM],
      this.coversSystemBottom() ? [LayoutSafeAreaEdge.BOTTOM] : [])
    // Consume blank space without blocking the panel's descendants (e.g. Scroll and TextInput).
    .onTouch(() => {})
    .onAreaChange((_old: Area, area: Area) => { this.surfaceExtent = Number(area.height); })
    .transition(TransitionEffect.asymmetric(
      TransitionEffect.move(TransitionEdge.BOTTOM).animation({ duration: UI_MOTION_BASE, curve: UI_CURVE_ENTER }),
      TransitionEffect.move(TransitionEdge.BOTTOM).animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_EXIT })))
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row().width('100%').height('100%')
        .backgroundColor($r('app.color.overlay'))
        .scale({ y: paneSheetScrimScale(this.paneExtent, this.keyboardGap), centerY: 0 })
        .expandSafeArea([SafeAreaType.SYSTEM],
          this.extendSystemBottom && this.keyboardInset <= 0 ? [SafeAreaEdge.BOTTOM] : [])
        .accessibilityLevel('no')
        .onClick(() => this.onRequestClose())
        .transition(TransitionEffect.OPACITY.animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_ENTER }))
      if (this.paneExtent > 0 && (!this.cappedAtTwoThirds || this.windowExtent > 0)) {
        this.panelBody()
      }
    }
    .width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], this.coversSystemBottom() ? [SafeAreaEdge.BOTTOM] : [])
    .onAreaChange((_old: Area, area: Area) => {
      this.syncWindowExtent();
      const extent = Number(area.height);
      this.paneBottom = Number(area.globalPosition.y) + extent;
      this.syncKeyboardGap();
      if (extent > 0 && extent !== this.paneExtent) this.paneExtent = extent;
    })
    .onDisAppear(() => this.onDismissed())
  }
}
