import { markInkFilter } from '../common/MarkInk';

const REMOTE_SIGNAL_BRAND_UNITS = 12.5;
const REMOTE_SIGNAL_VIEW_UNITS = 16;

export function remoteSignalExtent(glyph: number): number {
  return glyph / REMOTE_SIGNAL_BRAND_UNITS * REMOTE_SIGNAL_VIEW_UNITS;
}

@Component
export struct RemoteSourceSignal {
  @Prop glyph: number = 20;
  @Prop inverse: boolean = false;

  build() {
    Image($r('app.media.remote_source_signal'))
      .width(remoteSignalExtent(this.glyph))
      .height(remoteSignalExtent(this.glyph))
      .objectFit(ImageFit.Fill)
      .colorFilter(markInkFilter(this.getUIContext().getHostContext(),
        this.inverse ? $r('app.color.chat_cta_text') : $r('app.color.text_secondary')))
      .hitTestBehavior(HitTestMode.Transparent)
      .accessibilityLevel('no')
  }
}
