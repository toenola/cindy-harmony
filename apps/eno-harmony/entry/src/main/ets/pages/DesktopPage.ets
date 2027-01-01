import { stackPageTransition } from '../components/common/StackPageTransition';
import { UiInlineError } from '../components/common/UiStatus';
import { UI_FONT_SECONDARY, UI_SPACE_PAGE } from '../components/UiKit';
import { SettingsHeader } from '../components/common/SettingsHeader';
import { UiActionButton, UiActionKind } from '../components/common/UiActions';
import { DesktopVideo } from '../core/device-link/DesktopVideo';
import { router } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppServices } from '../core/AppServices';
import { DesktopDisplay, DesktopSession, DesktopState } from '../core/device-link/DesktopSession';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { uiToast } from '../components/common/UiOverlay';

const PHASES: Record<string, Resource> = {
  'privacyStarting': $r('app.string.link162_privacyStarting'),
  'privacyUnsupported': $r('app.string.link165_privacyStartUnsupportedHint'),
  'privacyStartFailed': $r('app.string.link162_privacyStartFailed'),
  'privacyStartTimeout': $r('app.string.link162_privacyStartTimeout'),
  'privacyReconnect': $r('app.string.link162_privacyReconnect'),
  'reconnecting': $r('app.string.link162_reconnecting'),
  'connecting': $r('app.string.sys_connecting'),
  'disabled': $r('app.string.sys_disabled'),
  'update': $r('app.string.sys_update'),
  'capture': $r('app.string.sys_capture'),
  'missing': $r('app.string.sys_missing'),
  'expired': $r('app.string.sys_expired'),
  'busy': $r('app.string.sys_busy'),
  'permission': $r('app.string.sys_permission'),
  'revoked': $r('app.string.sys_revoked'),
  'lost': $r('app.string.sys_lost'),
  'waiting': $r('app.string.sys_waiting'),
  'idle': $r('app.string.sys_idle'),
  'disconnected': $r('app.string.sys_disconnected'),
  'offline': $r('app.string.sys_offline')
};
const VIDEO_ROUTES: string[] = ['auto', 'preferDirect', 'direct', 'relay'];
const VIDEO_ROUTE_LABELS: Resource[] = [$r('app.string.sys_route'), $r('app.string.v166_desktop_prefer_direct'),
  $r('app.string.v166_desktop_direct_only'), $r('app.string.sys_relay')];
const MINUTES: number[] = [0, 1, 5, 10, 15, 30];
const KEYS: string[] = ['Enter', 'Backspace', 'Escape', 'Tab', 'Space', 'Delete', 'ArrowLeft', 'ArrowUp', 'ArrowDown', 'ArrowRight'];

@Entry
@Component
struct DesktopPage {
  pageTransition() {
    stackPageTransition(true)
  }

  @State private view: DesktopState = new DesktopState();
  @State private draft: string = '';
  @State private idleIndex: number = 2;
  @State private zoom: number = 1;
  @State private panX: number = 0;
  @State private panY: number = 0;
  private startZoom: number = 1;
  private baseX: number = 0;
  private baseY: number = 0;
  private lastX: number = 0;
  private lastY: number = 0;
  private padWidth: number = 1;
  private padHeight: number = 1;
  private session?: DesktopSession;
  private video = new DesktopVideo();
  @State private quality: number = 0;
  @State private highRate: boolean = false;
  @State private sound: boolean = false;
  @State private routeIndex: number = 0;
  private remoteMac: boolean = false;
  private privacyKey: string = '';
  private active: boolean = false;
  private unsub: Array<() => void> = [];

  aboutToAppear(): void {
    const app = AppServices.instance;
    const device = (router.getParams() as Record<string, string>)?.['deviceId'];
    if (!device) { router.back(); return; }
    this.remoteMac = app.tasks.deviceList.find((row) => row.deviceId === device)?.platform === 'darwin';
    const epoch = app.auth.sessionEpoch;
    const route = RelayRoute.instance.generation;
    const current = (): boolean => epoch === app.auth.sessionEpoch && route === RelayRoute.instance.generation;
    this.active = true;
    this.session = new DesktopSession((message: Record<string, Object>, timeout: number, valid: () => boolean) => {
      return app.invokeOwnedModule(device, 'device-link:remote-desktop:v1', [message], timeout,
        (): boolean => current() && valid() && (message['op'] === 'stop' || (this.active && app.appInForeground)));
    }, (state: DesktopState): void => {
      if (!this.active) return;
      this.view = JSON.parse(JSON.stringify(state)) as DesktopState;
      if (!state.controlling) this.draft = '';
    });
    this.privacyKey = 'desktop.privacy.' + RelayRoute.instance.cacheScope(app.auth.cacheAccountId) + '.' + device;
    this.session.readPrivacy = async (): Promise<boolean> => (await app.privateClientStorage.get(this.privacyKey, 'on')) !== 'off';
    this.video.bind(this.session, device, () => app.auth.getAccessToken(),
      () => current() && this.active && app.appInForeground && !RelayRoute.instance.custom);
    this.session.onVideo = (config?: Record<string, Object>): void => this.video.configure(config);
    this.unsub.push(app.onModulePush((id: string, channel: string, payload: Object | undefined) => {
      if (channel === 'app-foreground' && payload === false) void this.session?.stop();
      if (id === device && channel === 'link-closed') void this.session?.stop('offline');
    }));
    this.unsub.push(app.auth.onChanged(() => { if (!current()) router.back(); }));
    this.unsub.push(app.onStatus((status: string) => { if (status !== 'online') void this.session?.stop(); }));
    void this.session.connect();
  }

  onPageHide(): void { void this.session?.stop(); }

  aboutToDisappear(): void {
    this.active = false;
    this.unsub.forEach((off: () => void) => off());
    void this.session?.stop();
  }

  private async clipboard(paste: boolean): Promise<void> {
    const session = this.session;
    if (!session) return;
    try {
      const board = pasteboard.getSystemPasteboard();
      if (paste) {
        const value = (await board.getData()).getPrimaryText();
        await session.clipboard(true, value);
      } else {
        const result = await session.clipboard(false);
        await board.setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, result));
      }
    } catch (_) {
      if (this.active) uiToast(this.getUIContext(), $r('app.string.sys_clipboard'));
    }
  }

  private updateVideo(): void {
    this.session?.configureVideo(['auto', 'saver', 'hd'][this.quality], this.highRate ? 60 : 30, this.sound,
      VIDEO_ROUTES[this.routeIndex]);
  }

  private async setPrivacy(value: boolean): Promise<void> {
    await this.session?.stop('privacyReconnect');
    await AppServices.instance.privateClientStorage.set(this.privacyKey, value ? 'on' : 'off');
  }

  @Builder
  mediaOptions() {
    Scroll() {
      Row({ space: 8 }) {
        Text(!this.view.streaming ? $r('app.string.sys_frames') : this.view.videoPath === 'relay' ? $r('app.string.sys_video_relay') :
          this.view.videoPath === 'direct' ? $r('app.string.sys_video_direct') : $r('app.string.sys_video')).fontColor($r('app.color.text_secondary'))
        if (this.view.windows) {
          Text($r('app.string.link162_privacyScreen'))
          Toggle({ type: ToggleType.Switch, isOn: this.view.privacy })
            .onChange((value: boolean) => { void this.setPrivacy(value); })
        }
        if (this.view.routing) {
          Select(VIDEO_ROUTE_LABELS.slice(0, this.view.turn || this.routeIndex === 3 ? 4 : 3)
            .map((value: Resource): SelectOption => ({ value })))
            .selected(this.routeIndex).value(VIDEO_ROUTE_LABELS[this.routeIndex])
            .onSelect((index: number) => {
              if (index === this.routeIndex) return;
              this.routeIndex = index;
              this.updateVideo();
            })
        }
        if (this.view.videoSettings) {
          Select([{ value: $r('app.string.sys_quality') }, { value: $r('app.string.sys_saver') }, { value: $r('app.string.sys_hd') }])
            .selected(this.quality).value([$r('app.string.sys_quality'), $r('app.string.sys_saver'), $r('app.string.sys_hd')][this.quality])
            .onSelect((index: number) => {
              if (index === this.quality) return;
              this.quality = index;
              this.updateVideo();
            })
          UiActionButton({ label: this.highRate ? '60 fps' : '30 fps', onAction: () => { this.highRate = !this.highRate; this.updateVideo(); } })
          if (this.view.systemAudio) {
            UiActionButton({ label: this.sound ? $r('app.string.sys_mute_sound') : $r('app.string.sys_sound'), onAction: () => { this.sound = !this.sound; this.updateVideo(); } })
          }
        }
      }
    }.width('100%').scrollable(ScrollDirection.Horizontal)
  }

  @Builder
  viewer() {
    Stack() {
      Web({ src: $rawfile('desktop/video.html'), controller: this.video.controller, incognitoMode: true })
        .javaScriptAccess(true).fileAccess(false).domStorageAccess(false).geolocationAccess(false)
        .onlineImageAccess(false).multiWindowAccess(false).mediaPlayGestureAccess(false)
        .javaScriptProxy({ object: this.video, name: 'CindyVideo', methodList: ['postMessage'], controller: this.video.controller })
        .onLoadIntercept((event: OnLoadInterceptEvent) => event.data.getRequestUrl() !== 'resource://rawfile/desktop/video.html')
        .onPermissionRequest((event: OnPermissionRequestEvent) => event.request.deny())
        .onPageEnd(() => this.video.loaded()).onRenderExited(() => this.video.exited())
        .width('100%').height('100%').hitTestBehavior(HitTestMode.None)
        .scale({ x: this.zoom, y: this.zoom }).translate({ x: this.panX, y: this.panY })
        .opacity(this.view.streaming ? 1 : 0)
      if (!this.view.streaming && this.view.jpeg) {
        Image(this.view.jpeg).width('100%').height('100%').objectFit(ImageFit.Contain)
          .scale({ x: this.zoom, y: this.zoom }).translate({ x: this.panX, y: this.panY })
      } else if (!this.view.streaming) {
        Column({ space: 12 }) {
          if (this.remoteMac && (this.view.phase === 'capture' || this.view.phase === 'permission')) {
            Text(this.view.phase === 'capture' ? $r('app.string.link165_screenRecordingHelp') :
              $r('app.string.link165_credentialAccessibilityRequired')).fontColor($r('app.color.text_secondary'))
          } else {
            Text(PHASES[this.view.phase] ?? '').fontColor($r('app.color.text_secondary'))
          }
          if (this.view.phase === 'privacyStartFailed' || this.view.phase === 'privacyStartTimeout') {
            Text($r('app.string.link165_privacyConnectWithoutHint')).fontColor($r('app.color.text_secondary'))
          }
          if (this.view.phase === 'privacyUnsupported' || this.view.phase === 'privacyStartFailed' || this.view.phase === 'privacyStartTimeout') {
            UiActionButton({ label: $r('app.string.link162_privacyDisable'), onAction: () => { void this.setPrivacy(false); } })
          }
          if (!['connecting', 'waiting', 'privacyStarting', 'reconnecting'].includes(this.view.phase)) {
            UiActionButton({ label: $r('app.string.sys_reconnect'), kind: UiActionKind.Primary, onAction: () => { void this.session?.connect(); } })
          }
        }
      }
    }.width('100%').layoutWeight(1).clip(true).backgroundColor($r('app.color.bg_chip'))
    .gesture(GestureGroup(GestureMode.Exclusive,
      PinchGesture().onActionStart(() => { this.startZoom = this.zoom; this.session?.touch(); })
        .onActionUpdate((event: GestureEvent) => {
          this.zoom = Math.max(1, Math.min(5, this.startZoom * event.scale));
          if (this.zoom === 1) { this.panX = 0; this.panY = 0; }
        }),
      PanGesture().onActionStart(() => { this.baseX = this.panX; this.baseY = this.panY; this.session?.touch(); })
        .onActionUpdate((event: GestureEvent) => {
          if (this.zoom > 1) { this.panX = this.baseX + event.offsetX; this.panY = this.baseY + event.offsetY; }
        }),
      TapGesture({ count: 2 }).onAction(() => { this.zoom = 1; this.panX = 0; this.panY = 0; })
    ))
  }

  @Builder
  touchpad() {
    Column({ space: 8 }) {
      Text($r('app.string.sys_touch'))
        .fontSize(13).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
        .width('100%').layoutWeight(1).backgroundColor($r('app.color.bg_card')).borderRadius(16)
        .onAreaChange((_old: Area, area: Area) => { this.padWidth = Number(area.width); this.padHeight = Number(area.height); })
        .gesture(GestureGroup(GestureMode.Exclusive,
          PanGesture({ fingers: 2 }).onActionStart(() => { this.lastY = 0; })
            .onActionUpdate((event: GestureEvent) => {
              this.session?.scroll(this.lastY - event.offsetY); this.lastY = event.offsetY;
            }),
          PanGesture({ fingers: 1 }).onActionStart(() => { this.lastX = 0; this.lastY = 0; })
            .onActionUpdate((event: GestureEvent) => {
              if (this.padWidth <= 0 || this.padHeight <= 0) return;
              this.session?.move((event.offsetX - this.lastX) / this.padWidth, (event.offsetY - this.lastY) / this.padHeight);
              this.lastX = event.offsetX; this.lastY = event.offsetY;
            }),
          TapGesture().onAction(() => { this.session?.click(0); })
        ))
      Scroll() {
        Row({ space: 8 }) {
          UiActionButton({ label: $r('app.string.sys_right'), onAction: () => this.session?.click(2) })
          ForEach(KEYS, (key: string) => {
            UiActionButton({ label: key, onAction: () => this.session?.key(key) })
          })
          if (this.view.clipboard) {
            UiActionButton({ label: $r('app.string.sys_copy'), onAction: () => { void this.clipboard(false); } })
            UiActionButton({ label: $r('app.string.sys_paste'), onAction: () => { void this.clipboard(true); } })
          }
        }
      }.scrollable(ScrollDirection.Horizontal).width('100%')
      Row({ space: 8 }) {
        TextInput({ text: this.draft, placeholder: $r('app.string.sys_placeholder') }).maxLength(4096).layoutWeight(1)
          .onChange((value: string) => { this.draft = value; })
        UiActionButton({ label: $r('app.string.sys_type'), kind: UiActionKind.Primary, actionEnabled: !!this.draft, onAction: () => { this.session?.text(this.draft); this.draft = ''; } })
      }
    }.width('100%').layoutWeight(1).enabled(!this.view.pending && !this.view.phase)
  }

  build() {
    Column({ space: 10 }) {
      SettingsHeader({ heading: this.view.display.name || $r('app.string.sys_desktop'), goBack: () => router.back() }) {
        if (this.view.displays.length) {
          UiActionButton({ label: this.view.controlling ? $r('app.string.sys_view') : $r('app.string.sys_control'), actionEnabled: this.view.canControl && !this.view.pending && !this.view.phase && !this.view.privacy, onAction: () => { void this.session?.toggleControl(); } })
        }
      }
      this.viewer()
      if (this.view.privacySupported && this.view.phase === 'privacyStarting') {
        Text($r('app.string.v166_desktop_privacy_hint')).fontSize(UI_FONT_SECONDARY)
          .fontColor($r('app.color.text_secondary')).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
      }
      if (this.view.displays.length) {
        Row({ space: 8 }) {
          Select(this.view.displays.map((item: DesktopDisplay): SelectOption => ({ value: item.name })))
            .value(this.view.display.name).layoutWeight(1)
            .onSelect((index: number) => {
              const display = this.view.displays[index];
              if (display.id !== this.view.display.id) {
                this.zoom = 1; this.panX = 0; this.panY = 0;
                void this.session?.connect(display.id);
              }
            })
          Select(MINUTES.map((n: number): SelectOption => ({ value: n ? $r('app.string.sys_minutes', n) : $r('app.string.sys_never') })))
            .selected(this.idleIndex).value(this.idleIndex ? $r('app.string.sys_minutes', MINUTES[this.idleIndex]) : $r('app.string.sys_never'))
            .onSelect((index: number) => {
              if (index === this.idleIndex) return;
              this.idleIndex = index;
              this.session?.touch(MINUTES[index]);
            })
        }.width('100%')
        this.mediaOptions()
        if (this.view.directFailure) {
          UiInlineError({ message: $r('app.string.v166_desktop_direct_failed'), actionLabel: $r('app.string.v166_desktop_switch_auto'),
            onAction: (): void => { this.routeIndex = 0; this.updateVideo(); } })
        }
        if (this.view.privacySupported) {
          Text(this.view.privacy ? $r('app.string.v166_desktop_privacy_active') : $r('app.string.v166_desktop_privacy_hint'))
            .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
            .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
        }
        if (this.view.controlling) { this.touchpad() }
        else if (!this.view.canControl) {
          Text($r('app.string.sys_readonly')).fontColor($r('app.color.text_secondary'))
        }
      }
    }.padding({ bottom: 12 }).width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
  }
}
