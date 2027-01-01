import { DiagramSlot, DiagramSlots } from '../core/messages/DiagramSlots';
import { UI_MOTION_FAST } from './common/UiSurfaceTokens';
import { UI_FONT_CAPTION } from './UiKit';
import { MermaidDiagramView } from './MermaidDiagramView';

const previews = new DiagramSlots(UI_MOTION_FAST);

@Component
export struct InlineMermaidPreview {
  @Prop source: string = '';
  @Prop @Watch('syncPreview') closed: boolean = false;
  @Prop @Watch('syncPreview') active: boolean = true;
  @Consume('diagramPageVisible') @Watch('syncPreview') pageVisible: boolean;
  @Consume('diagramPageHeight') @Watch('syncPreview') pageHeight: number;
  @State private mounted: boolean = false;
  private visible: boolean = false;
  private center: number = 0;
  private slot: DiagramSlot = previews.add((active: boolean): void => { this.mounted = active; });

  private syncPreview(): void {
    this.slot.update(this.active && this.pageVisible, this.closed, this.visible, Math.abs(this.center - this.pageHeight / 2));
  }

  aboutToDisappear(): void {
    this.visible = false;
    this.slot.dispose();
  }

  build() {
    Stack() {
      if (this.mounted) {
        MermaidDiagramView({ source: this.source })
      } else {
        Text($r('app.string.v135_mermaid_open')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
      }
    }
    .width('100%').height('100%')
    .accessibilityLevel('no-hide-descendants')
    .onAreaChange((_old: Area, area: Area): void => {
      this.center = Number(area.globalPosition.y) + Number(area.height) / 2;
      this.syncPreview();
    })
    .onVisibleAreaChange([0, 0.01, 1], (_visible: boolean, ratio: number): void => {
      this.visible = ratio > 0;
      this.syncPreview();
    })
  }
}
