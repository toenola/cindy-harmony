import { util } from '@kit.ArkTS';
import { sanitizeSvgFence, SvgFenceResult } from '../core/messages/SvgFence';
import { UI_FONT_CAPTION, UI_RADIUS_CONTAINER, UI_TOUCH_TARGET_MIN } from './UiKit';

const SVG_FENCE_MAX_HEIGHT = 480;
const SVG_FENCE_FALLBACK_HEIGHT = 220;

@Component
export struct SvgFenceBlock {
  @Prop @Watch('resetSource') source: string = '';
  @Prop closed: boolean = false;
  @Prop codeFontSize: string = '14fp';
  onCopy: (source: string) => void = (_source: string): void => {};
  @State showSource: boolean = false;
  @State imageFailed: boolean = false;
  private resultSource: string = '';
  private result: SvgFenceResult = new SvgFenceResult();
  private dataUriSource: string = '';
  private dataUri: string = '';

  private resetSource(): void {
    this.showSource = false;
    this.imageFailed = false;
  }

  private sanitized(): SvgFenceResult {
    if (this.resultSource !== this.source) {
      this.resultSource = this.source;
      this.result = this.closed ? sanitizeSvgFence(this.source) : new SvgFenceResult();
    }
    return this.result;
  }

  private imageSource(): string {
    const svg = this.sanitized().svg;
    if (this.dataUriSource !== svg) {
      this.dataUriSource = svg;
      const bytes = new util.TextEncoder().encodeInto(svg);
      this.dataUri = 'data:image/svg+xml;base64,' + new util.Base64Helper().encodeToStringSync(bytes);
    }
    return this.dataUri;
  }

  private drawable(): boolean {
    return this.closed && this.sanitized().ok && !this.imageFailed;
  }

  private imageAspectRatio(): number {
    const result = this.sanitized();
    return result.width > 0 && result.height > 0 ? result.width / result.height : 0;
  }

  build() {
    Column({ space: 4 }) {
      if (this.drawable() && !this.showSource) {
        Stack() {
          if (this.imageAspectRatio() > 0) {
            Image(this.imageSource())
              .objectFit(ImageFit.Contain)
              .width('100%')
              .aspectRatio(this.imageAspectRatio())
              .constraintSize({ maxHeight: SVG_FENCE_MAX_HEIGHT })
              .draggable(false)
              .onError((): void => { this.imageFailed = true; })
          } else {
            Image(this.imageSource())
              .objectFit(ImageFit.Contain)
              .width('100%')
              .height(SVG_FENCE_FALLBACK_HEIGHT)
              .draggable(false)
              .onError((): void => { this.imageFailed = true; })
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: this.sanitized().width > 0 ? Math.max(this.sanitized().width, 64) + 16 : '100%' })
        .padding(8)
        .backgroundColor($r('app.color.svg_fence_canvas'))
        .border({ width: 1, color: $r('app.color.border') })
        .borderRadius(UI_RADIUS_CONTAINER)
        .clip(true)
        .accessibilityText($r('app.string.v152_svg_image'))
      } else {
        Text(this.source)
          .wordBreak(WordBreak.BREAK_ALL)
          .fontSize(this.codeFontSize)
          .fontFamily('monospace')
          .copyOption(CopyOptions.LocalDevice)
          .fontColor($r('app.color.code_text'))
          .padding(10)
          .backgroundColor($r('app.color.bg_code'))
          .border({ width: 1, color: $r('app.color.border') })
          .borderRadius(UI_RADIUS_CONTAINER)
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      if (this.closed && (!this.sanitized().ok || this.imageFailed)) {
        Text($r('app.string.v152_svg_unsupported'))
          .fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.text_tertiary'))
      } else if (this.drawable() && !this.showSource && this.sanitized().lossy) {
        Text($r('app.string.v152_svg_lossy'))
          .fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.text_tertiary'))
      }
      if (this.drawable()) {
        Row({ space: 16 }) {
          this.action(this.showSource ? $r('app.string.v152_svg_view_image') : $r('app.string.v152_svg_view_source'),
            (): void => { this.showSource = !this.showSource; })
          this.action($r('app.string.v152_svg_copy'), (): void => this.onCopy(this.source))
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 2, bottom: 2 })
  }

  @Builder
  action(label: Resource, onAction: () => void) {
    Text(label)
      .fontSize(UI_FONT_CAPTION)
      .fontColor($r('app.color.text_secondary'))
      .constraintSize({ minHeight: 28 })
      .responseRegion({ x: -8, y: -8, width: '100%', height: UI_TOUCH_TARGET_MIN })
      .onClick(onAction)
  }
}
