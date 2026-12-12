import { DesktopVideo } from '../core/device-link/DesktopVideo';
import { router } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppServices } from '../core/AppServices';
import { DesktopDisplay, DesktopSession, DesktopState } from '../core/device-link/DesktopSession';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { uiToast } from '../components/common/UiOverlay';

const MINUTES: number[] = [0, 1, 5, 10, 15, 30];
const KEYS: string[] = ['Enter', 'Backspace', 'Escape', 'Tab', 'Space', 'Delete', 'ArrowLeft', 'ArrowUp', 'ArrowDown', 'ArrowRight'];

@Entry
@Component
struct DesktopPage {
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
  private active: boolean = false;
  private unsub: Array<() => void> = [];

  aboutToAppear(): void {
    const app = AppServices.instance;
    const device = (router.getParams() as Record<string, string>)['deviceId'];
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
    this.video.bind(this.session, device, () => app.auth.getAccessToken(),
      () => current() && this.active && app.appInForeground && !RelayRoute.instance.custom);
    this.session.onVideo = (config?: Record<string, Object>): void => this.video.configure(config);
    this.unsub.push(app.onModulePush((id: string, channel: string, payload: Object | undefined) => {
      if (channel === 'app-foreground' && payload === false) void this.session?.stop();
      if (id === device && channel === 'link-closed') void this.session?.stop('电脑连接已断开');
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
      if (this.active) uiToast(this.getUIContext(), '无法传送剪贴板，请检查文本内容和权限');
    }
  }

  private updateVideo(): void {
    this.session?.configureVideo(['auto', 'saver', 'hd'][this.quality], this.highRate ? 60 : 30, this.sound,
      ['auto', 'direct', 'relay'][this.routeIndex]);
  }

  @Builder
  mediaOptions() {
    Scroll() {
      Row({ space: 8 }) {
        Text(!this.view.streaming ? '按帧' : this.view.videoPath === 'relay' ? '视频中转' :
          this.view.videoPath === 'direct' ? '视频直连' : '视频').fontColor($r('app.color.text_secondary'))
        if (this.view.routing) {
          Select(this.view.turn || this.routeIndex === 2 ?
            [{ value: '自动选路' }, { value: '直连' }, { value: '中转' }] :
            [{ value: '自动选路' }, { value: '直连' }])
            .selected(this.routeIndex).value(['自动选路', '直连', '中转'][this.routeIndex])
            .onSelect((index: number) => { this.routeIndex = index; this.updateVideo(); })
        }
        if (this.view.videoSettings) {
          Select([{ value: '自动画质' }, { value: '省流' }, { value: '高清' }])
            .selected(this.quality).value(['自动画质', '省流', '高清'][this.quality])
            .onSelect((index: number) => { this.quality = index; this.updateVideo(); })
          Button(this.highRate ? '60 fps' : '30 fps').onClick(() => { this.highRate = !this.highRate; this.updateVideo(); })
          if (this.view.systemAudio) {
            Button(this.sound ? '关闭声音' : '开启声音').onClick(() => { this.sound = !this.sound; this.updateVideo(); })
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
          Text(this.view.phase).fontColor($r('app.color.text_secondary'))
          if (this.view.phase !== '正在连接' && this.view.phase !== '等待画面') {
            Button('重新连接').onClick(() => { void this.session?.connect(); })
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
      Text('滑动移动指针 · 轻点左键 · 双指滚动')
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
              this.session?.move((event.offsetX - this.lastX) / this.padWidth, (event.offsetY - this.lastY) / this.padHeight);
              this.lastX = event.offsetX; this.lastY = event.offsetY;
            }),
          TapGesture().onAction(() => { this.session?.click(0); })
        ))
      Scroll() {
        Row({ space: 8 }) {
          Button('右键').onClick(() => this.session?.click(2))
          ForEach(KEYS, (key: string) => {
            Button(key).onClick(() => this.session?.key(key))
          })
          if (this.view.clipboard) {
            Button('复制到手机').onClick(() => { void this.clipboard(false); })
            Button('粘贴到电脑').onClick(() => { void this.clipboard(true); })
          }
        }
      }.scrollable(ScrollDirection.Horizontal).width('100%')
      Row({ space: 8 }) {
        TextInput({ text: this.draft, placeholder: '输入到电脑' }).maxLength(4096).layoutWeight(1)
          .onChange((value: string) => { this.draft = value; })
        Button('输入').enabled(!!this.draft).onClick(() => { this.session?.text(this.draft); this.draft = ''; })
      }
    }.width('100%').layoutWeight(1).enabled(!this.view.pending)
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Button('退出').onClick(() => router.back())
        Text(this.view.display.name || '远程桌面').layoutWeight(1).maxLines(1).fontColor($r('app.color.text_primary'))
        if (this.view.displays.length) {
          Button(this.view.controlling ? '仅查看' : '开启控制').enabled(this.view.canControl && !this.view.pending)
            .onClick(() => { void this.session?.toggleControl(); })
        }
      }.width('100%')
      this.viewer()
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
          Select(MINUTES.map((n: number): SelectOption => ({ value: n ? '空闲 ' + n + ' 分钟' : '不自动断开' })))
            .selected(this.idleIndex).value(this.idleIndex ? '空闲 ' + MINUTES[this.idleIndex] + ' 分钟' : '不自动断开')
            .onSelect((index: number) => { this.idleIndex = index; this.session?.touch(MINUTES[index]); })
        }.width('100%')
        this.mediaOptions()
        if (this.view.controlling) { this.touchpad() }
        else if (!this.view.canControl) {
          Text('仅查看，请在电脑上确认输入控制权限').fontColor($r('app.color.text_secondary'))
        }
      }
    }.padding(12).width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
  }
}
