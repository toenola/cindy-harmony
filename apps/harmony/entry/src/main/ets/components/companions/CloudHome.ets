import { common } from '@kit.AbilityKit';
import { AppServices } from '../../core/AppServices';
import { ChatActor, ChatBlock, ChatMessage, chatMessageText, mergeChatMessages } from '../../core/chat/ChatModels';
import { DlInvokeOptions } from '../../core/device-link/DlClient';
import { PresenceSnapshot } from '../../core/device-link/DlProtocol';
import { readNum, recordOrEmpty } from '../../core/tasks/TaskModels';
import { unwrapInvokeResult } from '../../core/tasks/TaskStore';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { WallpaperLayer, WallpaperControl } from '../WallpaperLayer';
import { wallpaperKey } from '../../core/settings/WallpaperStore';
import { uiSheetOptions } from '../common/UiOverlay';

interface Target { deviceId: string; name: string; online: boolean; outdated?: boolean }
interface MoveResult { ok: boolean; code?: string; oversizedSkill?: Object }

@Component
export struct CloudHomeControl {
  @Prop botId: string;
  @Prop deviceId: string;
  @Prop cloudOnly: boolean = false;
  @Prop @Watch('delayGuide') stalled: boolean = false;
  @Prop guide: boolean = false;
  @Prop available: boolean = true;
  onArrived: (row: TeammateRosterEntry) => void = () => {};
  @State shown: boolean = false;
  @State prompted: boolean = false;
  private timer: number = -1;
  aboutToAppear(): void { this.delayGuide(); }
  aboutToDisappear(): void { clearTimeout(this.timer); }
  private delayGuide(): void {
    clearTimeout(this.timer);
    this.prompted = false;
    if (this.guide && this.stalled) this.timer = setTimeout(() => { this.prompted = true; }, 15000);
  }
  @Builder
  panel() {
    HomeTargets({ botId: this.botId, deviceId: this.deviceId, cloudOnly: this.cloudOnly,
      onArrived: (row: TeammateRosterEntry) => { this.shown = false; this.onArrived(row); } })
  }
  build() {
    if (this.shown || (this.available && (!this.guide || this.prompted))) {
      Button($r('app.string.vh_home')).onClick(() => { this.shown = true; })
        .bindSheet($$this.shown, this.panel(), uiSheetOptions($r('app.string.vh_home'), () => { this.shown = false; }, SheetSize.LARGE))
    }
  }
}

@Component
struct HomeTargets {
  botId: string = '';
  deviceId: string = '';
  cloudOnly: boolean = false;
  onArrived: (row: TeammateRosterEntry) => void = () => {};
  private app: AppServices = AppServices.instance;
  private epoch: number = AppServices.instance.auth.sessionEpoch;
  private actor?: ChatActor;
  private timer: number = -1;
  private closed: boolean = false;
  @State targets: Target[] = [];
  @State selected: Target | null = null;
  @State busy: boolean = false;
  @State phase: string = '';
  @State note: ResourceStr = '';
  aboutToAppear(): void { void this.load(); }
  aboutToDisappear(): void { this.closed = true; clearTimeout(this.timer); }
  private current(): boolean { return !this.closed && this.app.auth.sessionEpoch === this.epoch; }
  private async call(kind: string, args: Object[] = []): Promise<Object | undefined> {
    await this.app.openLink(this.deviceId);
    if (!this.current()) throw new Error('owner');
    const req = new DlInvokeOptions();
    req.channel = 'maker:companion-cloud:' + kind;
    req.args = args;
    if (kind === 'hand-over') req.timeoutMs = 420000;
    return unwrapInvokeResult(await this.app.client.invoke(this.deviceId, req));
  }
  private async load(): Promise<void> {
    this.busy = true;
    try {
      const store = await this.app.cloudChat.prepare();
      this.actor = store.actors.find((a: ChatActor) => a.externalId === this.botId && a.homeDeviceId === this.deviceId);
      const devices = this.app.tasks.deviceList;
      const self = await this.app.auth.ensureDeviceId();
      if (this.cloudOnly) {
        if (!this.actor) { this.note = $r('app.string.vh_conflict'); return; }
        this.targets = devices.filter((d: PresenceSnapshot) => d.deviceId !== self && d.online && d.remoteControlEnabled && d.deviceId !== this.deviceId &&
          !['android','ios','harmony','harmonyos'].includes(d.platform.toLowerCase())).map((d: PresenceSnapshot): Target =>
            ({ deviceId: d.deviceId, name: d.selfName || d.deviceName, online: d.online }));
      } else {
        const version = readNum(recordOrEmpty(await this.call('caps')), 'companionCloud', 0);
        if (version < 2) { this.note = version ? $r('app.string.vh_upgrade') : $r('app.string.vh_unreachable'); return; }
        const targets = await this.call('targets') as Target[];
        this.targets = targets.filter((t: Target) => t.online && t.deviceId !== this.deviceId &&
          t.deviceId !== self);
      }
      if (!this.targets.length) this.note = $r('app.string.vh_empty');
    } catch { this.note = $r('app.string.vh_unreachable'); }
    finally { this.busy = false; }
  }
  private async move(mode: string = ''): Promise<void> {
    if (!this.current() || !this.selected || this.busy) return;
    const target = this.selected.deviceId;
    this.busy = true;
    this.note = '';
    this.phase = '';
    try {
      if (this.cloudOnly) {
        const api = this.app.cloudChat.api;
        const actor = this.app.cloudChat.store?.actors.find((a: ChatActor) => a.id === this.actor?.id);
        if (!api || !actor || actor.homeDeviceId !== this.deviceId) { this.note = $r('app.string.vh_conflict'); return; }
        await api.moveHome(actor, target);
      } else {
        const args: Object[] = [this.botId, target];
        if (mode) { const option: Record<string, Object> = {}; option['whenBusy'] = mode; args.push(option); }
        const result = await this.call('hand-over', args) as MoveResult;
        if (!result.ok) {
          if (result.code === 'BUSY' && !mode) this.phase = 'busy';
          else this.note = result.oversizedSkill ? $r('app.string.vh_skill') : result.code === 'HOME_CONFLICT' ?
            $r('app.string.vh_conflict') : $r('app.string.vh_error');
          return;
        }
      }
      this.startWait();
    } catch {
      if (!this.current()) return;
      const store = this.app.cloudChat.store;
      await store?.loadConversations().catch((): void => {});
      const home = store?.actors.find((a: ChatActor) => a.externalId === this.botId)?.homeDeviceId;
      if (home === target) this.startWait();
      else this.note = home && home !== this.deviceId ? $r('app.string.vh_conflict') : $r('app.string.vh_error');
    } finally { this.busy = false; }
  }
  private startWait(): void {
    this.phase = 'waiting';
    void this.check(Date.now() + 90000);
  }
  private async check(until: number): Promise<void> {
    if (!this.current()) return;
    const device = this.selected!.deviceId;
    try {
      await this.app.cloudChat.store?.loadConversations();
      if (!this.current()) return;
      const row = (await this.app.teammateRoster.list(device)).find((r: TeammateRosterEntry) => r.id === this.botId);
      if (row && this.current()) { this.onArrived(row); return; }
    } catch {}
    if (Date.now() >= until) this.phase = 'timeout';
    else if (this.current()) this.timer = setTimeout(() => { void this.check(until); }, 5000);
  }
  build() {
    Scroll() {
      Column({ space: 14 }) {
        if (this.busy) { LoadingProgress().width(32) }
        if (this.note) { Text(this.note) }
        if (this.phase === 'waiting' || this.phase === 'timeout') {
          Text($r('app.string.vh_waiting'))
          if (this.phase === 'timeout') { Button($r('app.string.vh_continue')).onClick(() => this.startWait()) }
        } else if (this.selected) {
          Text(this.selected.name || this.selected.deviceId)
          if (this.selected.outdated) { Text($r('app.string.vh_limited')) }
          if (this.phase === 'busy') {
            Button($r('app.string.vh_wait')).onClick(() => { void this.move('wait'); })
            Button($r('app.string.vh_stop')).onClick(() => { void this.move('stop'); })
          } else {
            Button($r('app.string.vh_confirm')).onClick(() => { void this.move(); })
          }
          Button($r('app.string.vh_cancel')).onClick(() => { this.selected = null; this.phase = ''; })
        } else {
          ForEach(this.targets, (item: Target) => {
            Button(item.name || item.deviceId).onClick(() => { this.selected = item; })
          }, (item: Target) => JSON.stringify([item.deviceId, item.name, item.outdated]))
        }
      }.enabled(!this.busy).width('100%').padding(16)
    }
  }
}

@Component
export struct CloudHistory {
  actorId: string = '';
  onArrived: (row: TeammateRosterEntry) => void = () => {};
  @State actor: ChatActor | null = null;
  @State rows: ChatMessage[] = [];
  @State busy: boolean = false;
  @State failed: boolean = false;
  @State more: boolean = false;
  private scroller: Scroller = new Scroller();
  private firstPage: boolean = true;
  private before: string = '';
  private room: string = '';
  aboutToAppear(): void { void this.load(); }
  private textFor(msg: ChatMessage): string {
    const raw = chatMessageText(msg);
    if (msg.authorId !== this.actorId) return raw.trim();
    return raw.split(/(\x60\x60\x60[\s\S]*?(?:\x60\x60\x60|$)|\x60[^\x60\n]*\x60)/)
      .map((part: string, index: number) => index % 2 ? part :
        part.replace(/!\[[^\]\n]*\]\((?:cindy-media|xdt-image|xdt-video|file):\/\/[^)\s]*\)/gi, '')).join('').trim();
  }
  private async openMedia(id: string): Promise<void> {
    const cloud = AppServices.instance.cloudChat;
    const owner = cloud.store;
    try {
      const media = await cloud.api!.media(this.room, id);
      if (owner !== cloud.store) return;
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await context.startAbility({ action: 'ohos.want.action.viewData', uri: media.url, type: media.type });
    } catch { this.failed = true; }
  }
  private async load(): Promise<void> {
    this.busy = true;
    this.failed = false;
    try {
      const cloud = AppServices.instance.cloudChat;
      const store = await cloud.prepare();
      this.actor = store.actors.find((a: ChatActor) => a.id === this.actorId) ?? null;
      const api = cloud.api;
      if (!this.actor || !api) {
        this.rows = [];
        this.failed = true;
        return;
      }
      if (!this.room) this.room = await api.companionRoom(this.actorId, this.actor.name);
      if (cloud.store !== store) return;
      const items = await api.messages(this.room, '', this.before);
      if (cloud.store !== store) return;
      this.rows = mergeChatMessages(this.rows, items).filter((msg: ChatMessage) =>
        !msg.deleted && !msg.threadRootId && msg.origin !== 'system' &&
        (!!this.textFor(msg) || msg.content.some((block: ChatBlock) => !!block.mediaId)))
        .sort((a: ChatMessage, b: ChatMessage) => (Date.parse(a.createdAt) - Date.parse(b.createdAt)) || 0);
      this.more = items.length === 100;
      if (this.more) this.before = items[items.length - 1].seq;
    } catch { this.failed = true; }
    finally { this.busy = false; }
  }
  build() {
    Stack() {
      if (this.actor) { WallpaperLayer({ buddyKey: wallpaperKey(this.actor.externalId) }) }
      Column({ space: 10 }) {
        if (this.actor) {
          Text(this.actor.name).fontSize(18)
          WallpaperControl({ buddyKey: wallpaperKey(this.actor.externalId) })
          if (this.actor.homeDeviceId) {
            CloudHomeControl({ cloudOnly: true, botId: this.actor.externalId, deviceId: this.actor.homeDeviceId, onArrived: this.onArrived })
          }
        }
        if (this.busy) { LoadingProgress().width(32) }
        else if (this.failed || this.more) {
          Button(this.failed ? $r('app.string.vh_retry') : $r('app.string.vh_earlier')).onClick(() => { void this.load(); })
        }
        List({ space: 12, scroller: this.scroller }) {
          ForEach(this.rows, (msg: ChatMessage) => {
            ListItem() {
              Column({ space: 4 }) {
                Text(msg.author.name).fontSize(13).fontColor($r('app.color.text_secondary'))
                if (this.textFor(msg)) { Text(this.textFor(msg)).copyOption(CopyOptions.LocalDevice) }
                ForEach(msg.content.filter((block: ChatBlock) => !!block.mediaId), (block: ChatBlock) => {
                  Button($r('app.string.vh_media_open')).onClick(() => { void this.openMedia(block.mediaId!); })
                }, (block: ChatBlock, index: number) => JSON.stringify([block.mediaId, index]))
              }.alignItems(HorizontalAlign.Start)
            }
          }, (msg: ChatMessage) => JSON.stringify([msg.id, msg.revision]))
        }.layoutWeight(1).width('100%').onAreaChange(() => {
          if (this.firstPage && this.rows.length) {
            this.firstPage = false;
            this.scroller.scrollEdge(Edge.Bottom);
          }
        })
      }.padding(16).height('100%')
    }
  }
}
