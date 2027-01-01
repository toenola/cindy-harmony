import { stackPageTransition } from '../components/common/StackPageTransition';
import { SettingsHeader } from '../components/common/SettingsHeader';
import { UiActionButton, UiActionKind } from '../components/common/UiActions';
import { harmonyV12String } from '../core/HarmonyStrings';
import { router, FrameCallback } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { AppServices } from '../core/AppServices';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { TerminalLine, TerminalSpan, TerminalFrame, TerminalSession, shortcut, terminal } from '../core/device-link/portable/terminal';
import { uiConfirm, uiConfirmCopy, uiToast } from '../components/common/UiOverlay';

const TONES: Record<string, string> = { 'default': '#EBEFF4', 'muted': '#9DA8B8', 'red': '#FF8787', 'green': '#80DBA2',
  'yellow': '#FFD66B', 'blue': '#89B9FF', 'magenta': '#E4A3FC', 'cyan': '#85E4E2' };
const ERRORS: Record<string, string> = { 'disabled': 'v160_terminal_disabled', 'remote-control-disabled': 'v160_terminal_control',
  'upgrade-required': 'v160_terminal_upgrade', 'limit': 'v160_terminal_limit', 'offline': 'v160_terminal_offline',
  'revoked': 'v160_terminal_revoked', 'too-large': 'v160_terminal_large', 'idle-timeout': 'v160_terminal_timeout',
  'closed': 'v160_terminal_closed', 'host-shutdown': 'v160_terminal_shutdown', 'generic': 'v160_terminal_error' };
const KEYS: string[] = ['ctrlC', 'tab', 'esc', 'up', 'down', 'left', 'right', 'backspace', 'clear'];
const LABELS: string[] = ['Ctrl+C', 'Tab', 'Esc', '↑', '↓', '←', '→', '⌫', 'Ctrl+L'];


@Entry
@Component
struct TerminalPage {
  pageTransition() {
    stackPageTransition(true)
  }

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
    }, harmonyV12String(getContext(this), 'v171_closedIdle'));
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
    if (key !== 'ctrlC' && /[\r\n]/.test(this.draft)) {
      void this.sendDraft(this.draft, shortcut(key));
      return;
    }
    if (this.session?.write((key === 'ctrlC' ? '' : this.draft) + shortcut(key))) {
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

  private async sendDraft(text: string, key: string): Promise<void> {
    const pending = this.draft;
    const sent = await this.session?.sendDraft(text, key, this.secure, async (preview: string): Promise<boolean> => {
      const accepted = await uiConfirm(this.getUIContext(), uiConfirmCopy($r('app.string.v171_confirmMultiline'),
        preview, $r('app.string.v171_terminal_send'), $r('app.string.v160_action_cancel')));
      return accepted && this.active && pending === this.draft;
    });
    if (sent && key.length > 0) this.secure = false;
    if (sent && pending === this.draft) {
      this.draft = '';
      this.ctrl = false;
    }
  }

  private async pasteInput(): Promise<void> {
    const epoch = this.session?.inputEpoch();
    const pending = this.draft;
    try {
      const value = (await pasteboard.getSystemPasteboard().getData()).getPrimaryText();
      if (this.active && value && pending === this.draft && epoch === this.session?.inputEpoch()) {
        await this.sendDraft(pending + value, '');
      }
    } catch (_) { uiToast(this.getUIContext(), harmonyV12String(getContext(this), 'v160_terminal_clipboard')); }
  }

  build() {
    Column() {
      SettingsHeader({ heading: $r('app.string.acct_remoteTerminal_title'), goBack: () => router.back() })
      Column({ space: 8 }) {
        Text(this.frame.title || harmonyV12String(getContext(this), 'v160_terminal_title')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.frame.error) { Text(harmonyV12String(getContext(this), ERRORS[this.frame.error])).fontColor($r('app.color.danger')) }
        if (this.frame.truncated) { Text($r('app.string.acct_truncated')) }
        if (this.frame.phase === 'connecting') { Text($r('app.string.acct_common_settings_providers_pill_connecting')) }
        if (this.frame.phase === 'exited') { Text(harmonyV12String(getContext(this), 'v160_terminal_exit') + this.frame.exit) }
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
              UiActionButton({ label: this.ctrl ? 'Ctrl ✓' : 'Ctrl', onAction: () => { this.ctrl = !this.ctrl; } })
              ForEach(KEYS, (key: string, i: number) => {
                UiActionButton({ label: LABELS[i], onAction: () => this.sendKey(key) })
              }, (key: string): string => key)
              PasteButton().onClick((event: ClickEvent, result: PasteButtonOnClickResult) => {
                if (result === PasteButtonOnClickResult.SUCCESS) void this.pasteInput();
              })
              UiActionButton({ label: $r('app.string.acct_remoteTerminal_keys_clear'), onAction: () => this.session?.clear() })
              UiActionButton({ label: $r('app.string.acct_terminal_close'), kind: UiActionKind.Danger, onAction: () => { this.session?.close(); this.draft = ''; } })
            }
          }.scrollable(ScrollDirection.Horizontal).width('100%')
          Row({ space: 6 }) {
            UiActionButton({ label: this.secure ? harmonyV12String(getContext(this), 'v160_terminal_show') : harmonyV12String(getContext(this), 'v160_terminal_hide'), onAction: () => { this.secure = !this.secure; } })
            TextInput({ text: this.draft, placeholder: $r('app.string.acct_terminal_input') }).layoutWeight(1)
              .type(this.secure ? InputType.Password : InputType.Normal).enableAutoFill(false)
              .onChange((v: string) => this.changeDraft(v)).onSubmit(() => this.sendKey('enter'))
            UiActionButton({ label: $r('app.string.acct_enter'), kind: UiActionKind.Primary, onAction: () => this.sendKey('enter') })
          }
        } else if (this.frame.phase !== 'connecting') {
          UiActionButton({ label: this.frame.phase === 'exited' ? harmonyV12String(getContext(this), 'v160_terminal_restart') : harmonyV12String(getContext(this), 'v160_terminal_reconnect'), kind: UiActionKind.Primary, onAction: () => { void this.session?.connect(this.shell, this.frame.phase === 'exited'); } })
        }
      }.padding(12).width('100%').layoutWeight(1)
    }.width('100%').height('100%')
    .backgroundColor($r('app.color.bg_page'))
  }
}

class TailFrame extends FrameCallback {
  private list: Scroller;
  constructor(list: Scroller) { super(); this.list = list; }
  onFrame(frameTime: number): void { this.list.scrollEdge(Edge.Bottom); }
}
