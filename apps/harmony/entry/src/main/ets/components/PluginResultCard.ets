import { AppServices } from '../core/AppServices';
import { PluginLink, pluginTaskTarget } from '../core/plugin-view/PluginLink';
import { PluginActions, PluginAction } from '../core/plugin-view/view';
import { TaskSourceTarget } from '../core/messages/MessageSourcePresentation';

@Component
export struct PluginResultCard {
  device: string = '';
  session: string = '';
  callId: string = '';
  @Prop @Watch('reload') active: boolean = false;
  navigate: (target: TaskSourceTarget) => void = () => {};
  external: (url: string) => void = () => {};
  @State private rows: PluginAction[] = [];
  @State private content: string = '';
  @State private notice: string = '';
  @State private sending: boolean = false;
  private actions?: PluginActions;
  private link?: PluginLink;

  private unsubscribe?: () => void;

  aboutToAppear(): void {
    this.unsubscribe = AppServices.instance.onModulePush((_peer: string, channel: string, payload: Object | undefined): void => {
      if (channel !== 'app-foreground') return;
      if (payload === true) this.reload();
      else this.stop();
    });
    this.reload();
  }

  aboutToDisappear(): void {
    this.unsubscribe?.();
    this.unsubscribe = undefined;
    this.stop();
  }

  private stop(): void {
    this.actions?.close();
    this.actions = undefined;
    this.link?.close();
    this.link = undefined;
    this.rows = [];
    this.content = '';
    this.notice = '';
    this.sending = false;
  }

  private reload(): void {
    this.stop();
    if (!this.active || !AppServices.instance.appInForeground) return;
    const link = new PluginLink();
    this.link = link;
    void this.load(link);
  }

  private async load(link: PluginLink): Promise<void> {
    try {
      await link.start(this.device, false, (): void => { if (this.link === link) this.stop(); });
      if (this.link !== link) return;
      this.actions = new PluginActions(this.session, this.callId,
        (channel: string, input: Object): Promise<Object | undefined> => link.invoke(channel, [input]),
        (message: string): void => { if (this.link === link && link.current()) this.notice = message; });
      const card = await this.actions.load();
      if (this.link !== link || !card) return;
      this.rows = card.items;
      this.content = card.text;
    } catch (_) {
      if (this.link === link) this.notice = '插件卡片暂时不可用';
    }
  }

  private async select(row: PluginAction): Promise<void> {
    const link = this.link;
    if (!link?.current() || this.sending || row.disabled) return;
    if (row.url) {
      const target = pluginTaskTarget(row.url, this.device);
      if (target) this.navigate(target);
      else if (/^https?:\/\//i.test(row.url)) this.external(row.url);
      return;
    }
    this.sending = true;
    try {
      await this.actions?.select(row.id);
    } catch (_) {
      if (this.link === link) this.notice = '无法确认插件操作结果';
    } finally {
      if (this.link === link) this.sending = false;
    }
  }

  build() {
    Column({ space: 8 }) {
      if (this.content) { Text(this.content).fontColor($r('app.color.text_primary')) }
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.rows, (row: PluginAction) => {
          Button(row.label).buttonStyle(ButtonStyleMode.TEXTUAL)
            .enabled(!row.disabled && !this.sending).onClick(() => { void this.select(row); })
        }, (row: PluginAction): string => JSON.stringify(row))
      }
      if (this.notice) { Text(this.notice).fontColor($r('app.color.text_secondary')) }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
