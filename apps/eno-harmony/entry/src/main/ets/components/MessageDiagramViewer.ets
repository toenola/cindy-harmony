import { MermaidDiagramView } from './MermaidDiagramView';
import { DrawerGesture } from './common/TaskDrawer';
import { uiFontSize, uiOverlayTransition } from './UiKit';

@Component
export struct MessageDiagramViewer {
  @Prop source: string = '';
  onClose: () => void = () => {};

  build() {
    Column() {
      Row() {
        Text($r('app.string.v135_mermaid_title'))
          .fontSize(uiFontSize(15)).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).layoutWeight(1)
        Button() {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(uiFontSize(16))
            .fontColor([$r('app.color.text_primary')])
        }
        .type(ButtonType.Circle)
        .width(44)
        .height(44)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.v135_mermaid_close'))
        .onClick(() => {
          this.onClose();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 4 })
      MermaidDiagramView({ source: this.source, zoomable: true, deferSource: true })
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_page'))
    .onTouch((event: TouchEvent): void => DrawerGesture.reserve(event))
    .transition(uiOverlayTransition())
  }
}
