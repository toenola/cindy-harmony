import { PiChild, piActions } from '../core/messages/SubagentConversation';
import { safeErrorMessage, recordOrEmpty, readStr, readNum } from '../core/tasks/TaskModels';
import { UiActionButton } from './common/UiActions';
import { UiListRow } from './common/UiList';
import { AppServices } from '../core/AppServices';
import { SubagentConversationState, SubagentConversationStore, SubagentConversationRow, SubagentEntry } from '../core/messages/SubagentConversation';
import { uiFontSize, uiLineHeight, UI_FONT_SECONDARY, UI_RADIUS_CONTROL, UI_SPACE_GROUP } from './UiKit';

@Component
export struct SubagentConversationPanel {
  @BuilderParam renderMessage: (text: string, key: string, streaming: boolean) => void;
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
  @State private child: string = '';
  @State private draft: string = '';
  @State private sending: boolean = false;
  @State private notice: string = '';
  private drafts: Map<string, string> = new Map();
  private alive: boolean = false;

  private childrenList(): PiChild[] {
    return (this.state.run['children'] as PiChild[]) ?? [];
  }

  private chosen(): PiChild | undefined {
    return this.childrenList().find((entry: PiChild) => entry.id === this.child);
  }

  private pickChild(id: string): void {
    this.child = id;
    this.draft = this.drafts.get(id) ?? '';
    this.notice = '';
  }

  private visibleRows(): SubagentConversationRow[] {
    const aliases = this.chosen()?.identityAliases ?? [];
    return this.state.rows.filter((row: SubagentConversationRow): boolean => !this.child || !row.childId
      || row.childId === this.child || aliases.includes(row.childId));
  }

  private actions(): string[] {
    if (this.child && !this.chosen()) return [];
    const parent = AppServices.instance.tasks.findSessionById(this.sessionId, this.deviceId);
    return piActions(this.state.run, this.chosen(), parent?.agentKind === 'pi');
  }

  private async control(action: string): Promise<void> {
    const app = AppServices.instance;
    const current = (): boolean => this.alive && app.appInForeground && this.epoch === app.auth.sessionEpoch;
    if (!current() || this.sending || !this.actions().includes(action) || (action !== 'stop' && !this.draft.trim())) return;
    const run = this.state.run;
    const arg: Record<string, Object> = { 'sessionId': this.sessionId, 'action': action,
      'taskId': run['parentToolUseId'] ?? run['logicalAgentId'] };
    if (this.child) arg['childId'] = this.child;
    if (action !== 'stop') arg['message'] = this.draft.trim();
    this.sending = true;
    this.notice = '';
    try {
      const reply = recordOrEmpty(await app.invokeOwnedModule(this.deviceId, 'maker:pi-subagent:control', [arg], undefined, current));
      if (!current()) return;
      if (reply['ok'] !== true || readNum(reply, 'controlled', 0) <= 0) throw new Error(this.taskCopy('v160_task_no_target'));
      if (action !== 'stop') { this.draft = ''; this.drafts.delete(this.child); }
      await this.store?.refresh();
    } catch (error) {
      const message = safeErrorMessage(error);
      if (current()) this.notice = message.includes('CHANNEL_NOT_ALLOWED') ? this.taskCopy('v160_task_upgrade_pi')
        : action === 'stop' && /INVOKE_TIMEOUT|BACKPRESSURE|LINK_NOT_OPEN|PEER_RESET|NOT_CONNECTED|DEVICE_OFFLINE|DEVICE_LINK_TIMEOUT|DEVICE_LINK_BUSY|DbClient not ready/.test(message)
          ? this.taskCopy('v160_task_stop_error') : message;
    } finally { this.sending = false; }
  }

  @Builder
  controls() {
    Flex({ wrap: FlexWrap.Wrap }) {
      UiActionButton({ label: this.child ? this.taskCopy('v160_task_overview') : this.taskCopy('v160_task_selected_overview'), actionEnabled: !this.sending, onAction: () => this.pickChild('') })
      ForEach(this.childrenList(), (entry: PiChild) => {
        UiActionButton({ label: (this.child === entry.id ? '✓ ' : '') + (entry.title || entry.id),
          actionEnabled: !this.sending, onAction: () => this.pickChild(entry.id) })
      }, (entry: PiChild) => JSON.stringify(entry))
      UiActionButton({ label: this.taskCopy('v160_task_refresh'), actionEnabled: !this.state.loading, onAction: () => { void this.store?.refresh(); } })
    }
    if (this.notice) { Text(this.notice).fontColor($r('app.color.warn')) }
    if (this.actions().some((action: string): boolean => action !== 'stop')) {
      TextArea({ text: this.draft, placeholder: this.taskCopy('v160_task_message') }).enabled(!this.sending)
        .onChange((text: string) => { this.drafts.set(this.child, text); this.draft = text; })
    }
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.actions(), (action: string) => {
        UiActionButton({ label: action === 'steer' ? this.taskCopy('v160_task_steer') : action === 'follow_up' ? this.taskCopy('v160_task_follow') : action === 'resume' ? this.taskCopy('v160_task_restore') : this.taskCopy('v160_task_stop'),
          actionEnabled: !this.sending && (action === 'stop' || !!this.draft.trim()), onAction: () => { void this.control(action); } })
      }, (action: string) => action)
    }
  }
  private epoch: number = 0;
  private taskCopy(key: string): string {
    return this.getUIContext().getHostContext()!.resourceManager.getStringByNameSync(key);
  }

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
      this.renderMessage(text, this.alias + ':' + text, !fromParent && this.state.running)
    }.width('100%').padding(fromParent ? 12 : 0)
      .backgroundColor(fromParent ? $r('app.color.bg_chip') : Color.Transparent).borderRadius(UI_RADIUS_CONTROL)
  }
  @Builder
  toolText(text: string) {
    Text(text).fontSize(uiFontSize(13)).lineHeight(uiLineHeight(20)).fontFamily('monospace')
      .fontColor($r('app.color.text_secondary')).copyOption(CopyOptions.LocalDevice).width('100%')
  }
  build() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.state.error) {
        Text(this.state.error).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.danger')).width('100%')
        UiActionButton({ label: $r('app.string.v142_subagent_retry'), onAction: () => { void this.store?.refresh(); } })
      }
      if (this.state.full) {
        if (this.provider === 'pi' && !AppServices.instance.isSharedTaskPeer(this.deviceId)) {
          this.controls()
          if (this.chosen()?.task) { this.prose(this.chosen()?.task ?? '', true) }
          ForEach(this.chosen()?.output ? [this.chosen()?.output ?? ''] : [], (text: string) => { this.prose(text) }, (text: string) => JSON.stringify([text, this.state.running]))
        }
        ForEach(!this.child && this.state.assignment ? [this.state.assignment] : [], (text: string) => { this.prose(text, true) }, (text: string) => text)
        ForEach(this.visibleRows(), (row: SubagentConversationRow) => {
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
        }, (row: SubagentConversationRow) => JSON.stringify([row.id, row.content, row.input, row.result, row.isError, row.done, row.childTitle, this.state.running]))
        ForEach(!this.child && this.state.result ? [this.state.result] : [], (text: string) => { this.prose(text) }, (text: string) => JSON.stringify([text, this.state.running]))
        if (this.state.hasMore) {
          UiActionButton({ label: $r('app.string.v142_subagent_more'), actionEnabled: !this.state.loading,
            onAction: () => { void this.store?.refresh(); } })
        }
        if (this.state.system.length > 0) {
          UiListRow({ label: $r('app.string.v142_subagent_technical'), switchValue: this.technical,
            onRowClick: () => { this.technical = !this.technical; } })
          if (this.technical) {
            ForEach(this.state.system, (entry: SubagentEntry) => { this.prose(entry.content) }, (entry: SubagentEntry) => JSON.stringify([entry.id, entry.content, this.state.running]))
          }
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
