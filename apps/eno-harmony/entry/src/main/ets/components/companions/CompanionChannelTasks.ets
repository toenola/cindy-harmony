import { RemoteSession, sessionListActivityAt } from '../../core/tasks/TaskModels';
import { GlassCard } from '../common/GlassCard';
import { AppServices } from '../../core/AppServices';
import { COMPANION_CHANNEL_INVOKE, COMPANION_CHANNEL_LANES, COMPANION_CHANNEL_LIST,
  CompanionChannelConnection, CompanionChannelLane, companionChannelConnections, companionChannelLanes,
  companionChannelRequest, companionChannelResult, companionChannelsRequireUpdate,
  companionChannelsSupported } from '../../core/tasks/CompanionChannelReads';
import { UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_PAGE } from '../UiKit';
import { UiCard, UiListRow } from '../common/UiList';

class StandaloneChannel extends CompanionChannelConnection {
  sessions: RemoteSession[] = [];
}

@Component
export struct CompanionChannelTasks {
  @Require @Prop @Watch('changeIdentity') deviceId: string = '';
  @Require @Prop @Watch('changeIdentity') botId: string = '';
  @Require @Prop deviceName: string = '';
  @Require @Prop @Watch('changeOnline') online: boolean = false;
  @Require onOpenTask: (deviceId: string, sessionId: string) => void = (): void => {};
  @State private rows: CompanionChannelConnection[] = [];
  @State private lanes: CompanionChannelLane[] = [];
  @State private expanded: string = '';
  @State private state: string = 'loading';
  @State private laneState: string = 'loading';
  private listRevision: number = 0;
  private laneRevision: number = 0;
  private supported: boolean = false;
  private unsubscribe?: () => void;

  aboutToAppear(): void {
    this.unsubscribe = AppServices.instance.onModulePush((_device: string, channel: string, payload: Object | undefined): void => {
      if (channel !== 'app-foreground') return;
      if (payload === true) void this.reload();
      else this.invalidate();
    });
    void this.reload();
  }

  aboutToDisappear(): void {
    this.unsubscribe?.();
    this.unsubscribe = undefined;
    this.invalidate();
  }

  private invalidate(): void {
    ++this.listRevision;
    ++this.laneRevision;
  }

  private changeIdentity(): void {
    this.invalidate();
    this.supported = false;
    this.rows = [];
    this.lanes = [];
    this.expanded = '';
    this.state = 'loading';
    void this.reload();
  }

  private changeOnline(): void {
    this.invalidate();
    if (this.online) void this.reload();
  }

  private async reload(): Promise<void> {
    if (!this.online || this.unsubscribe === undefined || !AppServices.instance.appInForeground) return;
    const revision = ++this.listRevision;
    const current = (): boolean => revision === this.listRevision;
    if (this.supported && this.expanded && !this.expanded.startsWith('channel:')) void this.loadLanes();
    let checkingCaps = true;
    try {
      const app = AppServices.instance;
      const caps = companionChannelResult(await app.invokeOwnedModule(this.deviceId, COMPANION_CHANNEL_INVOKE,
        companionChannelRequest('caps'), undefined, current));
      if (!current()) return;
      this.supported = companionChannelsSupported(caps);
      if (!this.supported) {
        if (caps['ok'] === true) {
          this.rows = [];
          this.state = 'unsupported';
        } else if (caps['ok'] === false) {
          this.state = 'failed';
        }
        return;
      }

      checkingCaps = false;
      const list = companionChannelResult(await app.invokeOwnedModule(this.deviceId, COMPANION_CHANNEL_INVOKE,
        companionChannelRequest(COMPANION_CHANNEL_LIST, this.botId), undefined, current));
      if (!current()) return;
      this.rows = companionChannelConnections(list, this.botId);
      this.state = list['ok'] === false ? 'failed' : 'loaded';
    } catch (error) {
      if (!current()) return;
      if (checkingCaps && companionChannelsRequireUpdate(error as Error)) {
        this.supported = false;
        this.rows = [];
        this.state = 'unsupported';
      } else {
        this.state = 'failed';
      }
    }
  }

  private toggle(connectionId: string): void {
    ++this.laneRevision;
    this.lanes = [];
    this.laneState = 'loading';
    this.expanded = this.expanded === connectionId ? '' : connectionId;
    if (this.expanded) void this.loadLanes();
  }

  private async loadLanes(): Promise<void> {
    if (!this.online || !this.supported || !this.expanded) return;
    const revision = ++this.laneRevision;
    const current = (): boolean => revision === this.laneRevision;
    try {
      const result = companionChannelResult(await AppServices.instance.invokeOwnedModule(this.deviceId, COMPANION_CHANNEL_INVOKE,
        companionChannelRequest(COMPANION_CHANNEL_LANES, this.botId, this.expanded), undefined, current));
      if (!current()) return;
      this.lanes = companionChannelLanes(result);
      this.laneState = result['ok'] === false ? 'failed' : 'loaded';
    } catch (_error) {
      if (current()) this.laneState = 'failed';
    }
  }

  private standalone(): StandaloneChannel[] {
    const connected = new Set(this.rows.map((row: CompanionChannelConnection): string => row.channel.trim().toLowerCase()));
    const groups = new Map<string, StandaloneChannel>();
    const sessions = AppServices.instance.tasks.getSessions(this.deviceId).filter((row: RemoteSession): boolean =>
      row.companionRole === 'channel' && row.status === 'active' && row.companionId === this.botId)
      .sort((a: RemoteSession, b: RemoteSession): number => Date.parse(sessionListActivityAt(b)) - Date.parse(sessionListActivityAt(a)));
    for (const row of sessions) {
      const key = row.companionChannel.trim().toLowerCase() || 'other';
      if (connected.has(key)) continue;
      const group = groups.get(key) ?? new StandaloneChannel();
      group.channel = key;
      group.sessions.push(row);
      groups.set(key, group);
    }
    return Array.from(groups.values());
  }

  private connectionLabel(connection: CompanionChannelConnection): string {
    const platform = connection.service === 'lark' ? 'lark' : connection.channel;
    let label = platform;
    if (platform === 'feishu' || platform === 'wecom' || platform === 'dingtalk') {
      const resources = this.getUIContext().getHostContext()?.resourceManager;
      const resource = platform === 'feishu' ? $r('app.string.companion_platform_feishu')
        : platform === 'wecom' ? $r('app.string.companion_platform_wecom') : $r('app.string.companion_platform_dingtalk');
      label = resources?.getStringSync(resource.id) ?? platform;
    } else if (platform === 'lark') label = 'Lark';
    else if (platform === 'discord') label = 'Discord';
    else if (platform === 'telegram') label = 'Telegram';
    return connection.username ? `${label} · ${connection.username}` : label;
  }

  @Builder
  private note(label: ResourceStr) {
    Text(label).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      .width('100%').padding(UI_SPACE_PAGE)
  }

  @Builder
  private laneList() {
    if (this.laneState === 'failed') {
      this.note($r('app.string.companion_profile_read_failed'))
      UiListRow({ label: $r('app.string.v151_memory_retry'), onRowClick: (): void => { void this.loadLanes(); } })
    } else if (this.laneState === 'loading') {
      this.note($r('app.string.v151_memory_loading'))
    } else if (this.lanes.length === 0) {
      this.note($r('app.string.companion_channel_tasks_empty'))
    } else {
      ForEach(this.lanes, (lane: CompanionChannelLane) => {
        UiListRow({ label: lane.name || $r('app.string.companion_open_task'), showChevron: true,
          onRowClick: (): void => this.onOpenTask(this.deviceId, lane.sessionId) })
      }, (lane: CompanionChannelLane): string => `${lane.sessionId}:${lane.name}`)
    }
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      if (!this.online) {
        GlassCard() { this.note($r('app.string.companion_host_offline')) }
      } else {
        if (this.state === 'unsupported' || this.state === 'failed' || this.state === 'loading' || (!this.rows.length && !this.standalone().length)) {
          GlassCard() {
            if (this.state === 'unsupported') {
              this.note($r('app.string.companion_channel_host_upgrade', this.deviceName))
            } else if (this.state === 'failed') {
              this.note($r('app.string.companion_profile_read_failed'))
              UiListRow({ label: $r('app.string.v151_memory_retry'), onRowClick: (): void => { void this.reload(); } })
            } else if (this.state === 'loading') {
              this.note($r('app.string.v151_memory_loading'))
            } else {
              this.note($r('app.string.companion_channels_empty'))
            }
          }
        }
        ForEach(this.rows, (connection: CompanionChannelConnection) => {
          UiCard({ inset: 0 }) {
            UiListRow({ label: this.connectionLabel(connection), showChevron: this.expanded !== connection.id,
              actionHint: this.expanded === connection.id ? $r('app.string.companion_collapse_channels')
                : $r('app.string.companion_expand_channels'), onRowClick: (): void => this.toggle(connection.id) })
            if (this.expanded === connection.id) {
              this.laneList()
            }
          }
        }, (connection: CompanionChannelConnection): string => JSON.stringify(connection))
      }
      if (!this.online || this.state !== 'loading') {
        ForEach(this.standalone(), (group: StandaloneChannel) => {
          GlassCard() {
            UiListRow({ label: group.channel === 'other' ? $r('app.string.companion_channels_title') : this.connectionLabel(group),
              onRowClick: (): void => { this.expanded = this.expanded === 'channel:' + group.channel ? '' : 'channel:' + group.channel; } })
            if (this.expanded === 'channel:' + group.channel) {
              ForEach(group.sessions, (row: RemoteSession) => {
                UiListRow({ label: row.title || $r('app.string.companion_open_task'), showChevron: true,
                  onRowClick: (): void => this.onOpenTask(this.deviceId, row.id) })
              }, (row: RemoteSession): string => row.id)
            }
          }
        }, (group: StandaloneChannel): string => JSON.stringify([group.channel, group.sessions.map((s: RemoteSession) => [s.id, s.title])]))
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }
}
