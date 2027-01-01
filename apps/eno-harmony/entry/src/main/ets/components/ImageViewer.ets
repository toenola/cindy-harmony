import { uiWindowPaneSheetOptions } from './common/UiWindowPaneSheet';
import { DrawerGesture } from './common/TaskDrawer';
import { galleryDestination, galleryDrag } from '../core/messages/UserImageStrip';
import { GLASS_RIM_WIDTH } from './common/UiSurfaceTokens';
import { UiIconButton } from './common/UiActions';
import { uiAccessibleString } from './common/UiAccessibility';
import { UI_FONT_ACTION_SMALL, UI_RADIUS_CAPSULE, UI_SPACE_GROUP, UI_SPACE_PAGE, UI_SPACE_SECTION, uiAnimateFastState } from './UiKit';

const MAX_ZOOM: number = 4;
const DOUBLE_TAP_ZOOM: number = 2.5;
const DISMISS_DISTANCE: number = 120;

@Component
export struct ImageViewer {
  @Link sources: string[];
  @Link failures: boolean[];
  onPage: (index: number) => void = (): void => {};
  onRetry: (index: number) => void = (): void => {};
  @State imageIndex: number = 0;
  @State pageX: number = 0;
  onSave?: (index: number) => void;
  onClose: () => void = (): void => {};
  @State zoom: number = 1;
  @State panX: number = 0;
  @State panY: number = 0;
  @State dismissY: number = 0;
  @State chromeVisible: boolean = true;
  @State viewportW: number = 0;
  private viewportH: number = 0;
  private ratios: Map<number, number> = new Map<number, number>();
  private pinching: boolean = false;
  private ignorePan: boolean = false;
  private startZoom: number = 1;
  private anchorX: number = 0;
  private anchorY: number = 0;
  private panStartX: number = 0;
  private panStartY: number = 0;
  private dragAxis: string = '';

  private transformedAxis(value: number, horizontal: boolean, rubberBand: boolean): number {
    const viewport = horizontal ? this.viewportW : this.viewportH;
    const ratio = this.ratios.get(this.imageIndex);
    if (ratio === undefined || this.zoom <= 1) return 0;
    const height = Math.min(this.viewportW / ratio, this.viewportH);
    const content = (horizontal ? height * ratio : height) * this.zoom;
    const limit = Math.max(0, (content - viewport) / 2);
    const clamped = Math.max(-limit, Math.min(limit, value));
    if (!rubberBand || limit <= 0) return clamped;
    const excess = value - clamped;
    return clamped + excess / (3 + Math.abs(excess) / 4);
  }

  private reclamp(): void {
    this.panX = this.transformedAxis(this.panX, true, false);
    this.panY = this.transformedAxis(this.panY, false, false);
  }

  private settlePan(destination: number = this.imageIndex): void {
    uiAnimateFastState(this.getUIContext(), (): void => {
      if (this.imageIndex !== destination) {
        this.imageIndex = destination;
        if (!this.sources[destination]) this.onPage(destination);
        this.zoom = 1;
      }
      this.pageX = 0;
      this.dismissY = 0;
      this.reclamp();
    });
  }

  private updateViewport(area: Area): void {
    const w = Number(area.width);
    const h = Number(area.height);
    if (w <= 0 || h <= 0 || w === this.viewportW && h === this.viewportH) return;
    this.viewportW = w;
    this.viewportH = h;
    this.reclamp();
    this.dismissY = 0;
  }

  private startPinch(event: GestureEvent): void {
    this.pinching = true;
    this.ignorePan = true;
    this.dismissY = 0;
    this.pageX = 0;
    this.startZoom = this.zoom;
    this.anchorX = (event.pinchCenterX - this.viewportW / 2 - this.panX) / this.zoom;
    this.anchorY = (event.pinchCenterY - this.viewportH / 2 - this.panY) / this.zoom;
  }

  private updatePinch(event: GestureEvent): void {
    this.zoom = Math.max(1, Math.min(MAX_ZOOM, this.startZoom * event.scale));
    this.panX = this.transformedAxis(event.pinchCenterX - this.viewportW / 2 - this.anchorX * this.zoom, true, false);
    this.panY = this.transformedAxis(event.pinchCenterY - this.viewportH / 2 - this.anchorY * this.zoom, false, false);
  }

  private endPinch(): void {
    this.pinching = false;
    this.settlePan();
  }

  private startPan(): void {
    this.ignorePan = this.pinching;
    this.dragAxis = '';
    this.panStartX = this.panX;
    this.panStartY = this.panY;
  }

  private updatePan(event: GestureEvent): void {
    if (this.ignorePan || this.pinching) return;
    if (!this.dragAxis) {
      this.dragAxis = Math.abs(event.offsetY) > Math.abs(event.offsetX) ? 'vertical' : 'horizontal';
    }
    const targetX = this.panStartX + event.offsetX;
    this.panX = this.transformedAxis(targetX, true, false);
    this.panY = this.transformedAxis(this.panStartY + event.offsetY, false, true);
    if (this.dragAxis === 'horizontal') {
      this.pageX = galleryDrag(targetX - this.panX, this.imageIndex, this.sources.length, this.viewportW);
    } else if (this.zoom === 1) {
      this.dismissY = Math.max(0, event.offsetY);
    }
  }

  private endPan(event: GestureEvent): void {
    if (this.ignorePan || this.pinching) return;
    if (this.dismissY > 0 && (this.dismissY >= DISMISS_DISTANCE || event.velocityY >= 800)) {
      this.onClose();
      return;
    }
    this.settlePan(galleryDestination(this.pageX, this.imageIndex, this.sources.length, this.viewportW));
  }

  private neighbors(): number[] {
    return [this.imageIndex - 1, this.imageIndex, this.imageIndex + 1]
      .filter((index: number): boolean => index >= 0 && index < this.sources.length);
  }

  private doubleTap(event: GestureEvent): void {
    const finger = event.fingerList[0];
    if (finger === undefined || this.pinching || !this.ratios.has(this.imageIndex)) return;
    const focalX = finger.localX - this.viewportW / 2;
    const focalY = finger.localY - this.viewportH / 2;
    uiAnimateFastState(this.getUIContext(), (): void => {
      this.zoom = this.zoom > 1 ? 1 : DOUBLE_TAP_ZOOM;
      this.panX = this.transformedAxis(focalX * (1 - this.zoom), true, false);
      this.panY = this.transformedAxis(focalY * (1 - this.zoom), false, false);
    });
  }

  @Builder
  imageCanvas() {
    Stack() {
      ForEach(this.neighbors(), (index: number) => {
        Stack() {
          if (this.sources[index]) {
            Image(this.sources[index])
              .width('100%').height('100%').objectFit(ImageFit.Contain)
              .onComplete((event) => {
                if (event === undefined || event.width <= 0 || event.height <= 0) return;
                this.ratios.set(index, event.width / event.height);
                if (index === this.imageIndex) this.reclamp();
              })
              .scale({ x: index === this.imageIndex ? this.zoom : 1, y: index === this.imageIndex ? this.zoom : 1 })
              .translate({ x: index === this.imageIndex ? this.panX : 0,
                y: index === this.imageIndex ? this.panY + this.dismissY : 0 })
          } else if (!this.failures[index]) {
            LoadingProgress().color($r('app.color.chat_overlay_text')).width(UI_SPACE_SECTION).height(UI_SPACE_SECTION)
          }
        }
        .width('100%').height('100%').clip(true)
        .translate({ x: (index - this.imageIndex) * (this.viewportW + UI_SPACE_PAGE) + this.pageX })
        .hitTestBehavior(HitTestMode.None)
      }, (index: number): string => String(index))
    }
    .width('100%').height('100%')
    .clip(true)
    .onAreaChange((_previous: Area, area: Area): void => this.updateViewport(area))
    .gesture(GestureGroup(GestureMode.Parallel,
      PinchGesture({ fingers: 2 })
        .onActionStart((event: GestureEvent): void => this.startPinch(event))
        .onActionUpdate((event: GestureEvent): void => this.updatePinch(event))
        .onActionEnd((): void => this.endPinch())
        .onActionCancel((): void => this.endPinch()),
      PanGesture({ fingers: 1, direction: PanDirection.All, distance: 8 })
        .onActionStart((): void => this.startPan())
        .onActionUpdate((event: GestureEvent): void => this.updatePan(event))
        .onActionEnd((event: GestureEvent): void => this.endPan(event))
        .onActionCancel((): void => { if (!this.pinching) this.settlePan(); }),
      GestureGroup(GestureMode.Exclusive,
        TapGesture({ count: 2, distanceThreshold: 12 })
          .onAction((event: GestureEvent): void => this.doubleTap(event)),
        TapGesture({ count: 1, distanceThreshold: 7 })
          .onAction((): void => { if (!this.pinching) this.chromeVisible = !this.chromeVisible; })
      )
    ))
  }

  @Builder
  galleryButton(previous: boolean) {
    UiIconButton({
      glyph: previous ? $r('sys.symbol.chevron_left') : $r('sys.symbol.chevron_right'),
      label: uiAccessibleString(this.getUIContext(),
        previous ? $r('app.string.image_viewer_previous') : $r('app.string.image_viewer_next')),
      iconRole: 'onMedia',
      actionEnabled: previous ? this.imageIndex > 0 : this.imageIndex < this.sources.length - 1,
      onAction: () => this.settlePan(this.imageIndex + (previous ? -1 : 1)),
    })
  }

  @Builder
  viewer() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column().width('100%').height('100%')
        .backgroundColor($r('app.color.chat_overlay_surface'))
        .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
          [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
        .opacity(Math.max(0.08, 1 - this.dismissY / (DISMISS_DISTANCE * 2)))
        .hitTestBehavior(HitTestMode.None)
      this.imageCanvas()
      if (this.failures[this.imageIndex] && !this.sources[this.imageIndex]) {
        UiIconButton({ glyph: $r('sys.symbol.arrow_clockwise'), iconRole: 'onMedia',
          label: uiAccessibleString(this.getUIContext(), $r('app.string.relay_retry')),
          onAction: () => this.onRetry(this.imageIndex) })
          .position({ x: '50%', y: '50%' }).markAnchor({ x: '50%', y: '50%' })
      }
      if (this.chromeVisible) {
        UiIconButton({
          glyph: $r('sys.symbol.xmark'),
          label: uiAccessibleString(this.getUIContext(), $r('app.string.v131_close')),
          iconRole: 'onMedia',
          onAction: () => this.onClose(),
        })
          .backgroundColor($r('app.color.chat_overlay_surface'))
          .borderRadius(UI_RADIUS_CAPSULE)
          .position({ left: UI_SPACE_GROUP, top: UI_SPACE_GROUP })

        if (this.onSave) {
          UiIconButton({
            glyph: $r('sys.symbol.arrow_down_to_line'),
            label: uiAccessibleString(this.getUIContext(), $r('app.string.v171_saveToPhone')),
            iconRole: 'onMedia',
            onAction: () => this.onSave?.(this.imageIndex),
          })
            .backgroundColor($r('app.color.chat_overlay_surface'))
            .borderRadius(UI_RADIUS_CAPSULE)
            .position({ right: UI_SPACE_GROUP, top: UI_SPACE_GROUP })
        }
        if (this.sources.length > 1) {
          Row() {
            Row() {
              this.galleryButton(true)
              Text(`${this.imageIndex + 1} / ${this.sources.length}`)
                .fontSize(UI_FONT_ACTION_SMALL).fontFamily('monospace')
                .fontColor($r('app.color.chat_overlay_text'))
              this.galleryButton(false)
            }
            .backgroundColor($r('app.color.chat_overlay_surface'))
            .border({ radius: UI_RADIUS_CAPSULE, width: GLASS_RIM_WIDTH, color: $r('app.color.glass_l3_control_rim_top') })
          }
          .width('100%').justifyContent(FlexAlign.Center)
          .hitTestBehavior(HitTestMode.Transparent)
          .position({ left: 0, bottom: UI_SPACE_PAGE })
        }
      }
    }
    .width('100%').height('100%')
    .onTouch((event: TouchEvent): void => DrawerGesture.reserve(event))
  }

  build() {
    Column().width('100%').height('100%').hitTestBehavior(HitTestMode.None)
      .bindContentCover(true, this.viewer(), uiWindowPaneSheetOptions((): void => this.onClose()))
  }
}
