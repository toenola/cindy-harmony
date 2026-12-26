import { AppServices } from '../core/AppServices';
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { PluginHeights } from '../core/plugin-view/PluginHeights';
import { PluginLink, pluginPageDigest, pluginTaskTarget } from '../core/plugin-view/PluginLink';
import { InvokeSignal } from '../core/device-link/portable/index';
import { PluginView, PluginViewState } from '../core/plugin-view/view';
import { TaskSourceTarget } from '../core/messages/MessageSourcePresentation';
import { readStr, recordOrEmpty } from '../core/tasks/TaskModels';
import { UI_FONT_SECONDARY } from './UiKit';
import { UI_RADIUS_CONTENT } from './common/UiSurfaceTokens';

const DEFAULT_HEIGHT: number = 320;
const LOADING_HEIGHT: number = 80;

class ProxyBridge {
  deliver: (raw: string) => void = () => {};
  postMessage(raw: string): void { this.deliver(raw); }
}

@Component
export struct PluginViewCard {
  device: string = '';
  session: string = '';
  client: string = '';
  title: string = '';
  fallback: string = '';
  @Prop @Watch('visibilityChanged') active: boolean = false;
  navigate: (target: TaskSourceTarget) => void = () => {};
  @StorageProp('cindyLanguage') @Watch('themeChanged') language: string = 'zh-CN';
  @StorageProp('cindyColorMode') @Watch('themeChanged') colorMode: number = -1;
  @State private proxy: string = '';
  @State private measured: number = DEFAULT_HEIGHT;
  @State private unmeasured: boolean = true;
  @State private loading: boolean = false;
  initialHeight: number = 0;
  @State private failure: string = '';
  private bridge: ProxyBridge = new ProxyBridge();
  private controller: webview.WebviewController = new webview.WebviewController();
  private view?: PluginView;
  private link?: PluginLink;
  private visible: boolean = false;
  private frameWidth: number = 0;
  private unsubscribe?: () => void;
  private unsubscribeHeights?: () => void;

  aboutToAppear(): void {
    this.measured = this.initialHeight || DEFAULT_HEIGHT;
    this.unsubscribeHeights = PluginHeights.instance.subscribe((): void => this.view?.adoptRememberedHeight());
    this.unsubscribe = AppServices.instance.onModulePush((_peer: string, channel: string, payload: Object | undefined): void => {
      if (channel !== 'app-foreground') return;
      if (payload === true) this.visibilityChanged();
      else this.stop();
    });
    this.visibilityChanged();
  }

  aboutToDisappear(): void {
    this.unsubscribe?.();
    this.unsubscribe = undefined;
    this.unsubscribeHeights?.();
    this.unsubscribeHeights = undefined;
    this.visible = false;
    this.stop();
  }

  private themeChanged(): void {
    this.view?.context(this.colorMode === 0 ? 'dark' : 'light', this.language);
  }

  private stop(): void {
    const link = this.link;
    this.link = undefined;
    this.proxy = '';
    this.loading = false;
    this.bridge.deliver = () => {};
    this.view?.close();
    this.view = undefined;
    link?.close();
  }

  private visibilityChanged(): void {
    if (!this.active || !this.visible || !AppServices.instance.appInForeground) this.stop();
    else if (!this.link) void this.open();
  }

  private keyboardVisible(): boolean {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    return context.windowStage.getMainWindowSync()
      .getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect.height > 0;
  }

  private present(state: PluginViewState): void {
    this.loading = state.loading;
    this.measured = state.height;
    this.unmeasured = state.unmeasured;
  }

  private async open(): Promise<void> {
    const link = new PluginLink();
    this.link = link;
    this.failure = '';
    const fail = (update: boolean = false): void => {
      if (this.link !== link) return;
      this.stop();
      this.failure = update ? '请更新电脑端或系统 Web 内核后查看插件' : '应用加载失败。请检查连接后重新加载。';
    };
    try {
      if (!canIUse('SystemCapability.Web.Webview.Core')) { fail(true); return; }
      const proxy = 'https://' + util.generateRandomUUID() + '.invalid/proxy.html';
      const origin = 'https://' + util.generateRandomUUID() + '.invalid';
      const current = (): boolean => this.link === link && link.current();
      const owner = AppServices.instance.catalogOwnerScope;
      const view = new PluginView(owner, this.device, this.session, this.client, util.generateRandomUUID(),
        (input: Object, timeout?: number, signal?: InvokeSignal): Promise<Object | undefined> => {
          const op = readStr(recordOrEmpty(input), 'op');
          if (!current() && op !== 'teardown' && op !== 'cancel-open') return Promise.reject(new Error('LINK_NOT_OPEN'));
          return link.invoke('maker:mcp-apps:v1', [this.session, input], timeout, signal);
        }, (script: string): void => {
          if (current()) this.controller.runJavaScript(script).catch(() => fail(true));
        }, (update: boolean) => fail(update), (state: PluginViewState): void => {
          if (this.link === link) this.present(state);
        }, (url: string): void => {
          const target = pluginTaskTarget(url, this.device);
          if (target && current()) this.navigate(target);
        }, {
          ownerCurrent: (): boolean => AppServices.instance.catalogOwnerScope === owner,
          digest: pluginPageDigest,
          keyboardVisible: (): boolean => this.keyboardVisible(),
          heights: PluginHeights.instance.open(this.getUIContext().getHostContext() as common.Context,
            AppServices.instance.usageCardOwner),
          declaredHeight: this.initialHeight
        });
      this.view = view;
      this.present({ loading: true, height: this.initialHeight || DEFAULT_HEIGHT, unmeasured: true });
      view.setWidth(this.frameWidth);
      await link.start(this.device, true, () => fail());
      if (this.link !== link) return;
      await view.open(proxy, origin, this.colorMode === 0 ? 'dark' : 'light', this.language);
      if (!current()) return;
      this.bridge.deliver = (raw: string): void => { if (current()) view.receive(raw); };
      this.proxy = proxy;
    } catch (error) {
      fail(/UPDATE_REQUIRED|CHANNEL_NOT_ALLOWED|UNSUPPORTED/.test(String(error)));
    }
  }

  private webFailed(): void {
    if (!this.proxy) return;
    this.stop();
    this.failure = '应用加载失败。请检查连接后重新加载。';
  }

  private intercept(request: WebResourceRequest): WebResourceResponse {
    const raw = request.getRequestUrl();
    const asset = this.link?.current() && (request.isMainFrame() === (raw === this.proxy))
      ? this.view?.file(raw) : undefined;
    const response = new WebResourceResponse();
    response.setResponseCode(asset ? 200 : 403);
    response.setReasonMessage(asset ? 'OK' : 'Forbidden');
    response.setResponseMimeType(asset?.mime ?? 'text/plain');
    response.setResponseHeader([{ headerKey: 'Content-Security-Policy', headerValue: asset?.policy ?? "default-src 'none'" },
      { headerKey: 'Cache-Control', headerValue: 'no-store' },
      { headerKey: 'Permissions-Policy', headerValue: 'camera=(), microphone=(), geolocation=(), clipboard-read=(), clipboard-write=()' },
      { headerKey: 'X-Content-Type-Options', headerValue: 'nosniff' }]);
    if (asset?.bytes) response.setResponseData(asset.bytes);
    else response.setResponseData(asset?.body ?? '');
    response.setResponseIsReady(true);
    return response;
  }

  build() {
    Column({ space: 8 }) {
      Text(this.title).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      if (this.failure) {
        Text(this.failure).fontColor($r('app.color.text_secondary'))
        if (this.fallback) { Text(this.fallback).fontColor($r('app.color.text_primary')) }
      } else {
        Stack({ alignContent: Alignment.TopStart }) {
          if (this.proxy) {
            Web({ src: this.proxy, controller: this.controller, incognitoMode: true })
              .javaScriptAccess(true).fileAccess(false).blockNetwork(true).multiWindowAccess(false)
              .geolocationAccess(false).domStorageAccess(true)
              .javaScriptProxy({ object: this.bridge, name: 'ReactNativeWebView', methodList: ['postMessage'], controller: this.controller })
              .onShowFileSelector((event: OnShowFileSelectorEvent): boolean => {
                event.result.handleFileList([]);
                return true;
              })
              .onRenderExited(() => this.webFailed())
              .onErrorReceive((event: OnErrorReceiveEvent): void => {
                if (event.request.isMainFrame() && event.request.getRequestUrl() === this.proxy) this.webFailed();
              })
              .onPermissionRequest((event: OnPermissionRequestEvent): void => event.request.deny())
              .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
                const raw = event.data.getRequestUrl();
                return !this.link?.current() || (event.data.isMainFrame() ? raw !== this.proxy
                  : raw === this.proxy || this.view?.file(raw)?.mime !== 'text/html');
              })
              .onInterceptRequest((event: OnInterceptRequestEvent): WebResourceResponse => this.intercept(event.request))
              .width('100%').height(this.measured)
          }
          if (this.loading) {
            Row({ space: 8 }) {
              LoadingProgress().width(20).height(20).color($r('app.color.text_secondary'))
              Text($r('app.string.v170_plugin_view_loading')).fontSize(UI_FONT_SECONDARY)
                .fontColor($r('app.color.text_secondary'))
            }
            .width('100%').height('100%').justifyContent(FlexAlign.Center)
            .backgroundColor($r('app.color.bg_card'))
            .hitTestBehavior(HitTestMode.Transparent)
          }
        }
        .width('100%').height(!this.initialHeight && this.unmeasured ? LOADING_HEIGHT : this.measured)
        .borderRadius(UI_RADIUS_CONTENT).clip(true)
        .onSizeChange((_previous: SizeOptions, size: SizeOptions): void => {
          this.frameWidth = Number(size.width);
          this.view?.setWidth(this.frameWidth);
        })
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
      .onVisibleAreaChange([0], (visible: boolean): void => {
        this.visible = visible;
        this.visibilityChanged();
      })
  }
}
