const REMOTE_SIGNAL_BRAND_UNITS = 12.5;
const REMOTE_SIGNAL_VIEW_UNITS = 16;

export function remoteSignalExtent(glyph: number): number {
  return glyph / REMOTE_SIGNAL_BRAND_UNITS * REMOTE_SIGNAL_VIEW_UNITS;
}

@Component
export struct RemoteSourceSignal {
  @Prop glyph: number = 20;
  @Prop inverse: boolean = false;

  private ink(): ResourceColor {
    return this.inverse ? $r('app.color.chat_cta_text') : $r('app.color.text_secondary');
  }

  build() {
    Shape() {
      Path().commands('M12 1.4A2.6 2.6 0 0 1 14.6 4')
        .fill(Color.Transparent).stroke(this.ink()).strokeWidth(1.4).strokeLineCap(LineCapStyle.Round)
      Path().commands('M11.65 3.4A0.95 0.95 0 1 0 13.55 3.4A0.95 0.95 0 1 0 11.65 3.4Z')
        .fill(this.ink()).strokeWidth(0)
    }
    .viewPort({ x: 0, y: 0, width: REMOTE_SIGNAL_VIEW_UNITS, height: REMOTE_SIGNAL_VIEW_UNITS })
    .width(remoteSignalExtent(this.glyph))
    .height(remoteSignalExtent(this.glyph))
    .hitTestBehavior(HitTestMode.Transparent)
    .accessibilityLevel('no')
  }
}
