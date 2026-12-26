import { UiInlineError } from '../../components/common/UiStatus';
import { PdfView, pdfService, pdfViewManager } from '@kit.PDFKit';
import { common } from '@kit.AbilityKit';
import { WorkdirDownload } from '../../core/files/WorkdirDownload';

@Component
export struct WorkdirPdf {
  @Prop url: string = '';
  @State private hint: string = '正在读取 PDF…';
  private controller: pdfViewManager.PdfController = new pdfViewManager.PdfController();
  private live: boolean = false;
  private download?: WorkdirDownload;

  aboutToAppear(): void {
    this.live = true;
    void this.load();
  }

  aboutToDisappear(): void {
    this.live = false;
    this.release();
  }

  private release(): void {
    try { this.controller.releaseDocument(); } catch (_error) {}
    this.download?.state.cancel();
    this.download = undefined;
  }

  private async load(): Promise<void> {
    const download = new WorkdirDownload(this.getUIContext().getHostContext() as common.UIAbilityContext);
    this.download = download;
    try {
      await download.receive(this.url, (): boolean => this.live, (): void => {});
      if (!this.live) return;
      const result = await this.controller.loadDocument(download.path);
      if (!this.live) { this.release(); return; }
      this.hint = result === pdfService.ParseResult.PARSE_SUCCESS ? '' : '无法预览此 PDF';
    } catch (error) {
      if (!this.live) return;
      this.hint = error instanceof Error && error.message === 'DOWNLOAD_LIMIT'
        ? 'PDF 超过预览大小，可以导出或分享' : '无法预览此 PDF';
    }
  }

  build() {
    Stack() {
      PdfView({ controller: this.controller, pageLayout: pdfService.PageLayout.LAYOUT_SINGLE,
        showScroll: true, isContinuous: true, pageFit: pdfService.PageFit.FIT_WIDTH })
        .width('100%').height('100%')
      if (this.hint) {
        UiInlineError({ message: this.hint })
      }
    }.width('100%').height('100%')
  }
}
