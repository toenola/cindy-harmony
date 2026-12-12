import { UiActionButton, UiActionKind } from '../../components/common/UiActions';
import { uiToast } from '../../components/common/UiOverlay';
import { UI_FONT_BODY, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from '../../components/UiKit';
import { LengthMetricsUnit, window } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';

class InkPoint {
  x: number = 0;
  y: number = 0;
}

@Component
export struct WorkdirAnnotation {
  source: image.PixelMap | null = null;
  @Prop pixelWidth: number = 0;
  @Prop pixelHeight: number = 0;
  savedInk: string = '';
  replacingImage: boolean = false;
  submitLabel: ResourceStr = $r('app.string.v160_detail_ink_add');
  attach: (bytes: ArrayBuffer, ink: string) => boolean = (_bytes: ArrayBuffer): boolean => false;
  cancel: () => void = (): void => {};
  @State private busy: boolean = false;
  @State private bottomInset: number = 0;
  @State private hasInk: boolean = false;
  private canvas: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private strokes: InkPoint[][] = [];
  private stroke: InkPoint[] | null = null;
  private viewportWidth: number = 0;
  private viewportHeight: number = 0;
  private live: boolean = true;

  aboutToAppear(): void {
    window.getLastWindow(this.getUIContext().getHostContext()).then((win: window.Window) => {
      const area = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      if (this.live) this.bottomInset = this.getUIContext().px2vp(area.bottomRect.height);
    }).catch(() => {});
    if (!this.savedInk) return;
    try {
      const strokes = JSON.parse(this.savedInk) as InkPoint[][];
      if (!Array.isArray(strokes) || !strokes.every((stroke: InkPoint[]) => Array.isArray(stroke) &&
        stroke.every((point: InkPoint) => Number.isFinite(point?.x) && Number.isFinite(point?.y)))) return;
      this.strokes = strokes;
      this.hasInk = strokes.length > 0;
    } catch (_) { return; }
  }

  aboutToDisappear(): void { this.live = false; }

  private fitted(): number[] {
    const scale = Math.min(this.viewportWidth / Math.max(1, this.pixelWidth), this.viewportHeight / Math.max(1, this.pixelHeight));
    const w = this.pixelWidth * scale;
    const h = this.pixelHeight * scale;
    return [(this.viewportWidth - w) / 2, (this.viewportHeight - h) / 2, w, h];
  }

  private draw(context: CanvasRenderer, left: number, top: number, w: number, h: number): void {
    context.strokeStyle = '#ec4747';
    context.lineWidth = Math.max(2, Math.min(w, h) * 0.012);
    context.lineCap = 'round';
    context.lineJoin = 'round';
    for (const stroke of this.strokes) {
      if (stroke.length === 0) continue;
      context.beginPath();
      context.moveTo(left + stroke[0].x * w, top + stroke[0].y * h);
      if (stroke.length === 1) context.lineTo(left + stroke[0].x * w + 0.1, top + stroke[0].y * h);
      for (let i = 1; i < stroke.length; i++) context.lineTo(left + stroke[i].x * w, top + stroke[i].y * h);
      context.stroke();
    }
  }

  private redraw(): void {
    this.canvas.clearRect(0, 0, this.viewportWidth, this.viewportHeight);
    const box = this.fitted();
    this.draw(this.canvas, box[0], box[1], box[2], box[3]);
  }

  private touch(event: TouchEvent): void {
    if (this.busy) return;
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.stroke = null; return; }
    const touch = event.touches[0];
    if (!touch || event.touches.length !== 1) return;
    const box = this.fitted();
    if (box[2] <= 0 || box[3] <= 0) return;
    const point = new InkPoint();
    point.x = (touch.x - box[0]) / box[2];
    point.y = (touch.y - box[1]) / box[3];
    if (point.x < 0 || point.x > 1 || point.y < 0 || point.y > 1) return;
    if (event.type === TouchType.Down && this.strokes.length < 128) {
      this.stroke = [];
      this.strokes.push(this.stroke);
    }
    if (!this.stroke || this.stroke.length >= 1024) return;
    this.stroke.push(point);
    this.hasInk = true;
    this.redraw();
  }

  private async finish(): Promise<void> {
    if (!this.source || (!this.hasInk && !this.savedInk) || this.busy) return;
    this.busy = true;
    const packer = image.createImagePacker();
    let merged: image.PixelMap | null = null;
    try {
      const output = new OffscreenCanvasRenderingContext2D(this.pixelWidth, this.pixelHeight,
        new RenderingContextSettings(true), LengthMetricsUnit.PX);
      output.drawImage(this.source, 0, 0, this.pixelWidth, this.pixelHeight);
      this.draw(output, 0, 0, this.pixelWidth, this.pixelHeight);
      merged = output.getPixelMap(0, 0, this.pixelWidth, this.pixelHeight);
      const bytes = await packer.packing(merged, { format: 'image/jpeg', quality: 92 });
      if (this.live && !this.attach(bytes, JSON.stringify(this.strokes))) {
        uiToast(this.getUIContext(), this.replacingImage ? $r('app.string.v160_detail_ink_failed') : $r('app.string.v160_detail_ink_attach'));
      }
    } catch (_error) {
      if (this.live) uiToast(this.getUIContext(), $r('app.string.v160_detail_ink_failed'));
    } finally {
      if (merged) void merged.release();
      void packer.release();
      if (this.live) this.busy = false;
    }
  }

  build() {
    Column() {
      Row({ space: UI_SPACE_INLINE }) {
        Button($r('app.string.v160_detail_ink_cancel')).buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(UI_FONT_BODY).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
          .enabled(!this.busy).onClick(() => this.cancel())
        Text($r('app.string.v160_detail_ink_title')).layoutWeight(1).textAlign(TextAlign.Center)
          .fontSize(UI_FONT_BODY).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).maxLines(1)
        UiActionButton({ label: this.busy ? $r('app.string.v160_detail_ink_busy') : this.submitLabel, kind: UiActionKind.Primary,
          actionEnabled: !this.busy && (this.hasInk || !!this.savedInk), onAction: () => void this.finish() })
      }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
      Stack() {
        if (this.source !== null) {
          Image(this.source).objectFit(ImageFit.Contain).width('100%').height('100%')
        }
        Canvas(this.canvas).width('100%').height('100%')
          .onReady((): void => this.redraw())
          .onAreaChange((_old: Area, area: Area): void => {
            this.viewportWidth = Number(area.width);
            this.viewportHeight = Number(area.height);
            this.redraw();
          })
          .onTouch((event: TouchEvent): void => this.touch(event))
      }.width('100%').layoutWeight(1)
      Row({ space: UI_SPACE_INLINE }) {
        SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize(22).fontColor([$r('app.color.danger')])
        UiActionButton({ label: $r('app.string.v160_detail_ink_undo'), actionEnabled: !this.busy && this.hasInk, onAction: (): void => {
          this.strokes.pop();
          this.hasInk = this.strokes.length > 0;
          this.redraw();
        } })
      }.width('100%').justifyContent(FlexAlign.Center)
      .padding({ top: UI_SPACE_INLINE, bottom: this.bottomInset + UI_SPACE_INLINE })
    }.width('100%').height('100%')
  }
}
