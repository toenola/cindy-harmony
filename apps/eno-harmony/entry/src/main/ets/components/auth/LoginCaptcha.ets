import { url } from '@kit.ArkTS';
import { webview } from '@kit.ArkWeb';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { AppConfig } from '../../AppConfig';
import { captchaNavigation, captchaResponse, captchaUrl } from '../../core/auth/LoginFlow';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { UI_FONT_BODY, UI_SPACE_GROUP, UI_SPACE_INLINE } from '../UiKit';

function challengePermission(): string {
  const endpoint = url.URL.parseURL(AppConfig.authApiBaseUrl);
  const rule: Record<string, string> = {
    'scheme': endpoint.protocol.slice(0, -1), 'host': endpoint.hostname,
    'port': endpoint.port, 'path': '/captcha/turnstile'
  };
  const permission: Record<string, Record<string, string>[]> = { 'urlPermissionList': [rule] };
  const policy: Record<string, Object> = { 'javascriptProxyPermission': permission };
  return JSON.stringify(policy);
}

class ChallengeBridge {
  postMessage: (raw: string) => void = () => {};
}

@Component
struct ChallengePage {
  @Prop url: string;
  finish: (token: string) => void = () => {};
  private bridge: ChallengeBridge = new ChallengeBridge();
  private controller: webview.WebviewController = new webview.WebviewController();
  private timeout: number = -1;
  private permission: string = challengePermission();

  aboutToAppear(): void {
    this.timeout = setTimeout(() => this.complete(''), 120000);
    this.bridge.postMessage = (raw: string): void => {
      const token = captchaResponse(raw);
      if (token !== undefined) this.complete(token);
    };
  }

  aboutToDisappear(): void {
    clearTimeout(this.timeout);
    this.timeout = -1;
    this.bridge.postMessage = () => {};
  }

  private complete(token: string): void {
    if (this.timeout < 0) return;
    clearTimeout(this.timeout);
    this.timeout = -1;
    this.finish(token);
  }

  build() {
    Web({ src: this.url, controller: this.controller, incognitoMode: true })
      .fileAccess(false).multiWindowAccess(false).geolocationAccess(false).javaScriptAccess(true)
      .javaScriptProxy({ object: this.bridge, name: 'ReactNativeWebView', methodList: ['postMessage'],
        controller: this.controller, permission: this.permission })
      .onShowFileSelector((event: OnShowFileSelectorEvent): boolean => {
        event.result.handleFileList([]);
        return true;
      })
      .onPermissionRequest((event: OnPermissionRequestEvent): void => event.request.deny())
      .onLoadIntercept((event: OnLoadInterceptEvent): boolean =>
        !captchaNavigation(event.data.getRequestUrl(), event.data.isMainFrame()))
      .onRenderExited(() => this.complete(''))
      .onErrorReceive((event: OnErrorReceiveEvent): void => {
        if (event.request.isMainFrame()) this.complete('');
      })
      .onHttpErrorReceive((event: OnHttpErrorReceiveEvent): void => {
        if (event.request.isMainFrame()) this.complete('');
      })
      .width('100%').height(280)
  }
}

@Component
export struct LoginCaptcha {
  @Prop kind: string;
  finish: (token: string) => void = () => {};
  @StorageProp('cindyColorMode') mode: number = -1;
  @State private failed: boolean = false;

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.failed) {
        Text($r('app.string.acct_captcha')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).width('100%')
      } else {
        ForEach([captchaUrl(this.kind, this.mode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK)], (url: string) => {
          ChallengePage({ url: url, finish: (token: string) => {
            if (token) this.finish(token);
            else this.failed = true;
          } })
        }, (url: string): string => url)
      }
      Row({ space: UI_SPACE_INLINE }) {
        UiActionButton({ label: $r('app.string.acct_automations_actions_cancel'), onAction: () => this.finish('') })
        if (this.failed) {
          UiActionButton({ label: $r('app.string.acct_automations_actions_retry'), kind: UiActionKind.Primary,
            onAction: () => { this.failed = false; } })
        }
      }.width('100%').justifyContent(FlexAlign.End)
    }.width('100%').padding(UI_SPACE_GROUP)
  }
}
