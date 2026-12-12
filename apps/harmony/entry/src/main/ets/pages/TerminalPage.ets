import { router, FrameCallback } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppServices } from '../core/AppServices';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { TerminalLine, TerminalSpan, TerminalFrame, TerminalSession, shortcut, terminal } from '../core/device-link/portable/terminal';
import { uiToast } from '../components/common/UiOverlay';

const TONES: Record<string, string> = { 'default': '#EBEFF4', 'muted': '#9DA8B8', 'red': '#FF8787', 'green': '#80DBA2',
  'yellow': '#FFD66B', 'blue': '#89B9FF', 'magenta': '#E4A3FC', 'cyan': '#85E4E2' };
const ERRORS: Record<string, string> = { 'disabled': '请在电脑端启用远程终端', 'remote-control-disabled': '远程控制未开启',
  'upgrade-required': '请更新电脑端', 'limit': '电脑端终端会话数量已达上限', 'offline': '连接已断开',
  'revoked': '远程控制授权已撤销', 'too-large': '单次输入不能超过 16 KiB', 'idle-timeout': '会话空闲超时',
  'closed': '终端已关闭', 'host-shutdown': '电脑端已退出', 'generic': '终端请求失败' };
const KEYS: string[] = ['ctrlC', 'tab', 'esc', 'up', 'down', 'left', 'right', 'backspace', 'clear'];
const LABELS: string[] = ['Ctrl+C', 'Tab', 'Esc', '↑', '↓', '←', '→', '⌫', 'Ctrl+L'];


@Entry
@Component
struct TerminalPage {
  @State private frame: TerminalFrame = { phase: 'connecting', error: '', title: '', lines: [], truncated: false, exit: '' };
  @State private draft: string = '';
  @State private secure: boolean = false;
  @State private ctrl: boolean = false;
  private scroll: Scroller = new Scroller();
  private follow: boolean = true;
  private device: string = '';
  private shell: string = 'auto';
  private session?: TerminalSession;
  private unsub: Array<() => void> = [];
  private active: boolean = false;

  aboutToAppear(): void {
    const app = AppServices.instance;
    const params = router.getParams() as Record<string, string>;
    this.device = params['deviceId'];
    this.shell = params['shell'] || 'auto';
    const epoch = app.auth.sessionEpoch;
    const route = RelayRoute.instance.generation;
    this.active = true;
    const current = (): boolean => app.auth.sessionEpoch === epoch && RelayRoute.instance.generation === route;
    this.session = terminal((input: Record<string, Object>): Promise<Object | undefined> => {
      const close = input['op'] === 'close';
      return app.invokeOwnedModule(this.device, 'device-link:remote-terminal:v1', [input],
        input['op'] === 'open' ? 15000 : 8000, () => (this.active || close) && current());
    }, (frame: TerminalFrame): void => {
      if (!this.active) return;
      this.frame = frame;
      if (this.follow) this.getUIContext().postFrameCallback(new TailFrame(this.scroll));
    });
    this.unsub.push(app.onModulePush((id: string, channel: string, data: Object | undefined): void => {
      if (!current() || id !== this.device) return;
      if (channel === 'device-link:remote-terminal:event' && data) this.session?.push(data);
      if (channel === 'link-closed') this.session?.disconnect(data === 'ACCESS_REVOKED' ? 'revoked' : 'offline');
    }));
    this.unsub.push(app.onStatus((status: string): void => {
      if (!current()) return;
      if (status === 'online') this.session?.resume();
      else this.session?.disconnect('offline');
    }));
    this.unsub.push(app.auth.onChanged(() => { if (!current()) router.back(); }));
    void this.session.connect(this.shell, false);
  }

  aboutToDisappear(): void {
    this.active = false;
    this.unsub.forEach((off: () => void) => off());
    this.session?.close();
    this.draft = '';
  }

  private sendKey(key: string): void {
    const text = key === 'ctrlC' ? '' : this.draft;
    if (this.session?.write(text + shortcut(key))) {
      this.draft = '';
      this.ctrl = false;
      this.secure = false;
    }
  }

  private changeDraft(text: string): void {
    if (this.ctrl && text.length === this.draft.length + 1 && text.startsWith(this.draft)) {
      const key = text.slice(-1);
      if (shortcut(key)) {
        this.sendKey(key.toUpperCase() === 'C' ? 'ctrlC' : key);
        return;
      }
    }
    this.draft = text;
  }

  private async pasteInput(): Promise<void> {
    try {
      const value = (await pasteboard.getSystemPasteboard().getData()).getPrimaryText();
      if (this.active && value && this.session?.write(this.draft + value)) this.draft = '';
    } catch (_) { uiToast(this.getUIContext(), '无法读取剪贴板'); }
  }

  build() {
    Navigation() {
      Column({ space: 8 }) {
        Text(this.frame.title || '远程终端').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.frame.error) { Text(ERRORS[this.frame.error]).fontColor($r('app.color.danger')) }
        if (this.frame.truncated) { Text($r('app.string.acct_truncated')) }
        if (this.frame.phase === 'connecting') { Text($r('app.string.acct_common_settings_providers_pill_connecting')) }
        if (this.frame.phase === 'exited') { Text('进程已退出  ' + this.frame.exit) }
        List({ scroller: this.scroll }) {
          ForEach(this.frame.lines, (line: TerminalLine) => {
            ListItem() {
              Text() {
                ForEach(line.spans, (span: TerminalSpan) => {
                  Span(span.text).fontColor(span.inverse ? '#12161D' : TONES[span.tone])
                    .fontWeight(span.bold ? FontWeight.Bold : FontWeight.Normal)
                    .fontStyle(span.italic ? FontStyle.Italic : FontStyle.Normal)
                    .decoration({ type: span.underline ? TextDecorationType.Underline : TextDecorationType.None })
                    .textBackgroundStyle({ color: span.inverse ? TONES[span.tone] : Color.Transparent })
                }, (span: TerminalSpan, i: number): string => String(i) + JSON.stringify(span))
              }.fontFamily('monospace').fontSize(14).lineHeight(18).constraintSize({ minHeight: 18 })
            }
          }, (line: TerminalLine): string => JSON.stringify(line))
        }.layoutWeight(1).width('100%').padding(8).backgroundColor('#12161D').borderRadius(12)
          .onScrollIndex((first: number, last: number) => { this.follow = last >= this.frame.lines.length - 1; })
          .onAreaChange((before: Area, area: Area) => this.session?.resize(Number(area.width) - 16, Number(area.height) - 16))
        if (this.frame.phase === 'running') {
          Scroll() {
            Row({ space: 6 }) {
              Button(this.ctrl ? 'Ctrl ✓' : 'Ctrl').onClick(() => { this.ctrl = !this.ctrl; })
              ForEach(KEYS, (key: string, i: number) => {
                Button(LABELS[i]).onClick(() => this.sendKey(key))
              }, (key: string): string => key)
              PasteButton().onClick((event: ClickEvent, result: PasteButtonOnClickResult) => {
                if (result === PasteButtonOnClickResult.SUCCESS) void this.pasteInput();
              })
              Button($r('app.string.acct_remoteTerminal_keys_clear')).onClick(() => this.session?.clear())
              Button($r('app.string.acct_terminal_close')).onClick(() => { this.session?.close(); this.draft = ''; })
            }
          }.scrollable(ScrollDirection.Horizontal).width('100%')
          Row({ space: 6 }) {
            Button(this.secure ? '显示' : '隐藏').onClick(() => { this.secure = !this.secure; })
            TextInput({ text: this.draft, placeholder: $r('app.string.acct_terminal_input') }).layoutWeight(1)
              .type(this.secure ? InputType.Password : InputType.Normal).enableAutoFill(false)
              .onChange((v: string) => this.changeDraft(v)).onSubmit(() => this.sendKey('enter'))
            Button($r('app.string.acct_enter')).onClick(() => this.sendKey('enter'))
          }
        } else if (this.frame.phase !== 'connecting') {
          Button(this.frame.phase === 'exited' ? '重新启动' : '重新连接')
            .onClick(() => { void this.session?.connect(this.shell, this.frame.phase === 'exited'); })
        }
      }.padding(12).width('100%').height('100%')
    }.title($r('app.string.acct_remoteTerminal_title')).titleMode(NavigationTitleMode.Mini).mode(NavigationMode.Stack)
  }
}

class TailFrame extends FrameCallback {
  private list: Scroller;
  constructor(list: Scroller) { super(); this.list = list; }
  onFrame(frameTime: number): void { this.list.scrollEdge(Edge.Bottom); }
}
