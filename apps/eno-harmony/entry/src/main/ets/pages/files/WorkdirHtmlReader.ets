import { webview } from '@kit.ArkWeb';
import { WorkdirHtmlSnapshot, WorkdirHtmlAsset, snapshotPath } from '../../core/files/WorkdirHtmlSnapshot';
import { HTML_SNAPSHOT_CSP } from '../../core/settings/display';
import { UiIconButton } from '../../components/common/UiActions';
import { uiAccessibleString } from '../../components/common/UiAccessibility';
import { UI_FONT_SECONDARY, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT } from '../../components/UiKit';

@Component
export struct WorkdirHtmlReader {
  snapshot: WorkdirHtmlSnapshot = new WorkdirHtmlSnapshot('', '', async () => undefined, async () => new ArrayBuffer(0), () => false);
  reload: () => void = () => {};
  @State private failed: boolean = false;
  @State private back: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();

  aboutToDisappear(): void { this.snapshot.close(); }

  private complete(response: WebResourceResponse, asset?: WorkdirHtmlAsset): void {
    response.setResponseCode(asset ? 200 : 404);
    response.setReasonMessage(asset ? 'OK' : 'Not Found');
    response.setResponseMimeType(asset?.mime ?? 'text/plain');
    if (!asset?.bytes) response.setResponseEncoding('utf-8');
    response.setResponseHeader([
      { headerKey: 'Content-Security-Policy', headerValue: HTML_SNAPSHOT_CSP + '; sandbox allow-scripts allow-same-origin' },
      { headerKey: 'X-Content-Type-Options', headerValue: 'nosniff' },
      { headerKey: 'Cache-Control', headerValue: 'no-store' },
      { headerKey: 'Referrer-Policy', headerValue: 'no-referrer' }
    ]);
    if (asset?.bytes) response.setResponseData(asset.bytes);
    else response.setResponseData(asset?.body ?? '');
    response.setResponseIsReady(true);
  }

  private intercept(request: WebResourceRequest): WebResourceResponse {
    const response = new WebResourceResponse();
    if (request.getRequestMethod() !== 'GET') {
      this.complete(response);
      return response;
    }
    response.setResponseIsReady(false);
    const main = request.isMainFrame();
    this.snapshot.resource(request.getRequestUrl(), main).then((asset: WorkdirHtmlAsset): void => {
      this.complete(response, this.snapshot.active() ? asset : undefined);
    }).catch((): void => {
      if (main && this.snapshot.active()) this.failed = true;
      this.complete(response);
    });
    return response;
  }

  build() {
    Column() {
      Row({ space: UI_SPACE_TIGHT }) {
        UiIconButton({ glyph: $r('sys.symbol.arrow_left'), label: uiAccessibleString(this.getUIContext(), $r('app.string.display_back')),
          actionEnabled: this.back && !this.failed, onAction: () => this.controller.backward() })
        UiIconButton({ glyph: $r('sys.symbol.arrow_clockwise'), label: uiAccessibleString(this.getUIContext(), $r('app.string.display_refresh')),
          onAction: () => this.reload() })
      }.width('100%').padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
      if (this.failed) {
        Text($r('app.string.display_html_error')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          .width('100%').padding(UI_SPACE_PAGE)
      } else {
        Web({ src: this.snapshot.entry, controller: this.controller, incognitoMode: true })
          .javaScriptAccess(true).fileAccess(false).blockNetwork(true).domStorageAccess(false)
          .multiWindowAccess(false).geolocationAccess(false).enableNativeEmbedMode(false)
          .onPermissionRequest((event: OnPermissionRequestEvent): void => event.request.deny())
          .onShowFileSelector((event: OnShowFileSelectorEvent): boolean => {
            event.result.handleFileList([]);
            return true;
          })
          .onLoadIntercept((event: OnLoadInterceptEvent): boolean =>
            !this.snapshot.active() || !event.data.isMainFrame() ||
              !snapshotPath(this.snapshot.origin, event.data.getRequestUrl(), true))
          .onInterceptRequest((event: OnInterceptRequestEvent): WebResourceResponse => this.intercept(event.request))
          .onPageEnd(() => { this.back = this.controller.accessBackward(); })
          .onErrorReceive((e: OnErrorReceiveEvent) => { if (e.request.isMainFrame()) this.failed = true; })
          .onRenderExited(() => { this.failed = true; })
          .width('100%').layoutWeight(1)
      }
    }.width('100%').height('100%')
  }
}
