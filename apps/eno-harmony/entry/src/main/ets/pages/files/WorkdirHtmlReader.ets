import { webview } from '@kit.ArkWeb';
import { WorkdirHtmlSnapshot, WorkdirHtmlAsset, snapshotPath } from '../../core/files/WorkdirHtmlSnapshot';
import { HTML_SNAPSHOT_CSP } from '../../core/settings/display';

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
      Row({ space: 12 }) {
        Button($r('app.string.display_back')).enabled(this.back && !this.failed).onClick(() => this.controller.backward())
        Button($r('app.string.display_refresh')).onClick(() => this.reload())
      }.width('100%').padding(8)
      if (this.failed) {
        Text($r('app.string.display_html_error')).fontColor($r('app.color.text_secondary'))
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
