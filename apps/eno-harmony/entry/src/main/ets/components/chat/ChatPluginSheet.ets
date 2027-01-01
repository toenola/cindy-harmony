import { harmonyV12String } from '../../core/HarmonyStrings';
import { util } from '@kit.ArkTS';
import { AppServices } from '../../core/AppServices';
import { ChatPlugins } from '../../core/chat/ChatPlugins';
import { ChatBlock, ChatMessage, ChatPending, ChatRoom, ChatSendBody, ChatThreadRow, chatMessageText } from '../../core/chat/ChatModels';
import { buildBotGroupPluginCard, chatTopicTitle, SharePlugin } from '../../core/chat/groupCards';
import { UiListGroup, UiListRow } from '../common/UiList';
import { UiActionButton } from '../common/UiActions';
import { UiWindowPaneSheet } from '../common/UiWindowPaneSheet';
import { UI_SPACE_PAGE, UI_SPACE_GROUP, UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
export struct ChatPluginSheet {
  @Prop target: SharePlugin | null = null;
  onPick: (item: SharePlugin) => void = (): void => {};
  close: () => void = (): void => {};
  @State private scope: string = 'public';
  @State private query: string = '';
  @State private cursor: string = '';
  @State private items: SharePlugin[] = [];
  @State private busy: boolean = false;
  @State private failed: boolean = false;
  @State private rooms: ChatRoom[] = [];
  @State private room?: ChatRoom = undefined;
  @State private roots: ChatMessage[] = [];
  @State private selected?: ChatMessage = undefined;
  @State private operation: string = '';
  private epoch: number = AppServices.instance.auth.sessionEpoch;
  private plugins: ChatPlugins = new ChatPlugins(AppServices.instance.auth);
  private request: number = 0;

  aboutToAppear(): void { void this.load(); }
  aboutToDisappear(): void { this.request++; }

  private async load(more: boolean = false): Promise<void> {
    const ticket = ++this.request;
    const app = AppServices.instance;
    this.busy = true;
    this.failed = false;
    if (!more) {
      this.cursor = '';
      this.items = [];
      this.roots = [];
    }
    try {
      if (!this.target) {
        const page = await this.plugins.catalog(this.scope, this.query, this.cursor);
        if (ticket !== this.request) return;
        this.items = this.items.concat(page.items);
        this.cursor = page.cursor;
      } else if (!this.room) {
        const store = await app.cloudChat.prepare();
        await store.ensureConversations();
        if (ticket === this.request && this.epoch === app.auth.sessionEpoch) {
          this.rooms = store.rooms.filter((r: ChatRoom): boolean => r.kind === 'group' && !r.archived && !r.dissolved_at);
        }
      } else {
        const page = await app.cloudChat.api?.topics(this.room.id, this.cursor);
        if (!page || ticket !== this.request || this.epoch !== app.auth.sessionEpoch) return;
        const rows: ChatMessage[] = [];
        page.threads.forEach((row: ChatThreadRow): void => {
          if (row.root && !row.root.deleted && !row.root.locked) rows.push(row.root);
        });
        this.roots = this.roots.concat(rows);
        this.cursor = page.hasMore ? page.nextBefore ?? '' : '';
      }
    } catch (_) {
      if (ticket === this.request) this.failed = true;
    } finally { if (ticket === this.request) this.busy = false; }
  }

  private async share(): Promise<void> {
    const app = AppServices.instance;
    const store = app.cloudChat.store;
    if (this.busy || !store || !this.target || !this.room || this.epoch !== app.auth.sessionEpoch) return;
    this.busy = true;
    this.failed = false;
    try {
      if (this.operation) await store.retry(this.operation);
      else {
        const body: ChatSendBody = { operationId: util.generateRandomUUID(), mentions: [], threadRootId: this.selected?.id,
          content: [buildBotGroupPluginCard(this.target.pluginId, this.target.scope, this.target.name,
          harmonyV12String(getContext(this), this.target.scope === 'organization' ? 'v171_organizationPlugins' : 'v171_pluginTitle')) as ChatBlock] };
        await store.sharePlugin(this.room.id, body);
        this.operation = body.operationId;
      }
      if (store.pending.some((p: ChatPending): boolean => p.body.operationId === this.operation)) this.failed = true;
      else this.close();
    } catch (_) { this.failed = true; }
    finally { this.busy = false; }
  }

  @Builder
  private groups() {
    if (this.room) {
      UiListRow({ label: this.room.name, checkedRow: !this.selected, rowEnabled: !this.operation && !this.busy,
        onRowClick: (): void => { this.selected = undefined; } })
      ForEach(this.roots, (root: ChatMessage) => {
        UiListRow({ label: chatTopicTitle(root) || chatMessageText(root) || $r('app.string.g2_topic'),
          rowEnabled: !this.operation && !this.busy, checkedRow: this.selected?.id === root.id,
          onRowClick: (): void => { this.selected = root; } })
      }, (root: ChatMessage): string => root.id)
    } else {
      ForEach(this.rooms, (room: ChatRoom) => {
        UiListRow({ label: room.name, showChevron: true, onRowClick: (): void => { this.room = room; void this.load(); } })
      }, (room: ChatRoom): string => room.id)
    }
  }

  @Builder
  private pluginsList() {
    UiListRow({ label: $r('app.string.v171_publicPlugins'), checkedRow: this.scope === 'public',
      onRowClick: (): void => { this.scope = 'public'; void this.load(); } })
    UiListRow({ label: $r('app.string.v171_organizationPlugins'), checkedRow: this.scope === 'organization',
      onRowClick: (): void => { this.scope = 'organization'; void this.load(); } })
    Search({ value: this.query, placeholder: this.scope === 'public' ? $r('app.string.v171_searchPlugins') :
      $r('app.string.v171_searchOrganizationPlugins') }).height(UI_TOUCH_TARGET_MIN)
      .onChange((q: string): void => { this.query = q; }).onSubmit((): void => { void this.load(); })
    ForEach(this.items, (item: SharePlugin) => {
      UiListRow({ label: item.name, detail: item.description, onRowClick: (): void => { this.onPick(item); this.close(); } })
    }, (item: SharePlugin): string => item.pluginId)
    if (!this.items.length && !this.busy && !this.failed) {
      UiListRow({ label: $r('app.string.v171_noPlugins') })
    }
  }

  @Builder
  private rows() {
    Column({ space: UI_SPACE_GROUP }) {
      UiListGroup({ heading: this.target?.name ?? '', headingHidden: !this.target, content: (): void => this.entries() })
      if (this.busy) {
        LoadingProgress().height(UI_TOUCH_TARGET_MIN)
      } else if (this.failed && !this.operation) {
        UiActionButton({ label: $r('app.string.vh_retry'), onAction: (): void => { void this.load(); } })
      } else if (this.cursor && !this.operation) {
        UiActionButton({ label: $r('app.string.g2_show_more'), onAction: (): void => { void this.load(true); } })
      }
    }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
  }

  @Builder
  private entries() {
    if (this.target) { this.groups() } else { this.pluginsList() }
  }

  @Builder
  private actions() {
    UiActionButton({ label: this.operation ? $r('app.string.vh_retry') : $r('app.string.v171_sendPlugin'),
      actionEnabled: !this.busy, onAction: (): void => { void this.share(); } })
  }

  build() {
    UiWindowPaneSheet({ heading: $r('app.string.v171_sendPlugin'), onRequestClose: this.close,
      content: (): void => this.rows(), hasFooter: !!this.room, footer: (): void => this.actions() })
  }
}
