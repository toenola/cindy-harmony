import { AppServices } from '../core/AppServices';
import { SubagentConversationState, SubagentConversationStore, SubagentConversationRow, SubagentEntry } from '../core/messages/SubagentConversation';
import { uiFontSize, uiLineHeight, UI_RADIUS_CONTROL } from './UiKit';

@Component
export struct SubagentConversationPanel {
  @BuilderParam renderMessage: (text: string, key: string) => void;
  deviceId: string = '';
  sessionId: string = '';
  provider: string = '';
  alias: string = '';
  onCapability: (full: boolean) => void = () => {};
  @State state: SubagentConversationState = new SubagentConversationState();
  @State expanded: string[] = [];
  @State technical: boolean = false;
  private store?: SubagentConversationStore;
  private timer: number = -1;
  private unsubscribe?: () => void;
  private pollGeneration: number = 0;
  private alive: boolean = false;
  private epoch: number = 0;
  aboutToAppear(): void {
    this.alive = true;
    const services = AppServices.instance;
    const epoch = services.auth.sessionEpoch;
    this.epoch = epoch;
    this.store = new SubagentConversationStore(async (channel: string, args: Object[]): Promise<Object | undefined> => {
      if (!this.alive || !services.appInForeground || services.auth.sessionEpoch !== epoch) throw new Error('OWNER_CHANGED');
      return services.invokeOwnedModule(this.deviceId, channel, args);
    }, this.sessionId, this.provider, this.alias, (state: SubagentConversationState): void => {
      if (!this.alive || services.auth.sessionEpoch !== epoch) return;
      this.state = state; this.onCapability(state.full);
    });
    this.unsubscribe = services.onModulePush((_device: string, channel: string, _payload: Object | undefined): void => {
      if (channel === 'app-foreground') {
        clearTimeout(this.timer); this.pollGeneration++;
        if (services.appInForeground) void this.poll(this.pollGeneration);
        else this.store?.cancel();
      }
    });
    void this.poll();
  }
  aboutToDisappear(): void {
    this.alive = false; clearTimeout(this.timer); this.store?.cancel(); this.unsubscribe?.();
  }
  private async poll(generation: number = this.pollGeneration): Promise<void> {
    if (!this.alive || !AppServices.instance.appInForeground || AppServices.instance.auth.sessionEpoch !== this.epoch) return;
    await this.store?.refresh();
    if (this.alive && generation === this.pollGeneration && AppServices.instance.appInForeground
      && AppServices.instance.auth.sessionEpoch === this.epoch && this.state.full && this.state.running) {
      this.timer = setTimeout((): void => { void this.poll(generation); }, this.provider === 'pi' ? 1000 : 5000);
    }
  }
  @Builder
  prose(text: string, fromParent: boolean = false) {
    Column() {
      this.renderMessage(text, this.alias + ':' + text)
    }.width('100%').padding(fromParent ? 12 : 0)
      .backgroundColor(fromParent ? $r('app.color.bg_chip') : Color.Transparent).borderRadius(UI_RADIUS_CONTROL)
  }
  @Builder
  toolText(text: string) {
    Text(text).fontSize(uiFontSize(13)).lineHeight(uiLineHeight(20)).fontFamily('monospace')
      .fontColor($r('app.color.text_secondary')).copyOption(CopyOptions.LocalDevice).width('100%')
  }
  build() {
    Column({ space: 12 }) {
      if (this.state.error) {
        Text(this.state.error).fontSize(uiFontSize(13)).fontColor($r('app.color.danger')).width('100%')
        Button($r('app.string.v142_subagent_retry')).onClick(() => { void this.store?.refresh(); })
      }
      if (this.state.full) {
        ForEach(this.state.assignment ? [this.state.assignment] : [], (text: string) => { this.prose(text, true) }, (text: string) => text)
        ForEach(this.state.rows, (row: SubagentConversationRow) => {
          if (row.childTitle) {
            Text(row.childTitle).fontSize(uiFontSize(12)).fontColor($r('app.color.text_secondary')).width('100%')
          }
          if (row.role !== 'tool') { this.prose(row.content, row.role === 'parent') }
          else {
            Column({ space: 6 }) {
              Text((row.isError ? '! ' : (row.done ? '✓ ' : '… ')) + (row.content || this.getUIContext().getHostContext()?.resourceManager.getStringSync($r('app.string.v142_subagent_tool').id)))
                .fontSize(uiFontSize(13)).fontColor(row.isError ? $r('app.color.danger') : $r('app.color.text_secondary'))
                .width('100%').constraintSize({ minHeight: 44 })
                .onClick(() => { this.expanded = this.expanded.includes(row.id) ? this.expanded.filter((id: string): boolean => id !== row.id) : this.expanded.concat([row.id]); })
              if (this.expanded.includes(row.id)) {
                if (row.input) { this.toolText(row.input) }
                if (row.result) { this.toolText(row.result) }
              }
            }.width('100%')
          }
        }, (row: SubagentConversationRow) => JSON.stringify([row.id, row.content, row.input, row.result, row.isError, row.done, row.childTitle]))
        ForEach(this.state.result ? [this.state.result] : [], (text: string) => { this.prose(text) }, (text: string) => text)
        if (this.state.hasMore) {
          Button($r('app.string.v142_subagent_more')).enabled(!this.state.loading)
            .onClick(() => { void this.store?.refresh(); })
        }
        if (this.state.system.length > 0) {
          Button($r('app.string.v142_subagent_technical')).onClick(() => { this.technical = !this.technical; })
          if (this.technical) {
            ForEach(this.state.system, (entry: SubagentEntry) => { this.prose(entry.content) }, (entry: SubagentEntry) => entry.id + entry.content)
          }
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
