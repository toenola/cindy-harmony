import { TeammateAvatar } from '../TeammateAvatar';
import { HomeGroupRow } from '../../core/chat/HomeGroupRows';
import { BotGroupDuoAvatar } from '../companions/BotGroupDuoAvatar';
import { HomeGroupBadge } from '../companions/HomeGroupBadge';
import { uiToast } from '../common/UiOverlay';
import { conversationPins, PIN_REVISION } from '../../core/chat/ConversationPins';
import { UiEmptyState } from '../common/UiStatus';
import { UI_FONT_BODY, UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_FONT_CAPTION, UI_SPACE_TIGHT, UI_SPACE_INLINE, UI_SPACE_GROUP, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { ChatActor, ChatRoom } from '../../core/chat/ChatModels';
import { ChatStrings } from '../../core/chat/ChatStrings';
import { ChatConversationSummary } from '../../core/chat/ChatConversationSummary';
import { ChatListRow, chatListRows } from '../../core/chat/ChatListPresentation';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { UI_RADIUS_CONTROL, UI_RADIUS_PILL } from '../UiKit';

const CHAT_AVATAR_DIAMETER = UI_TOUCH_TARGET_MIN;

@Component
export struct ChatConversationList {
  @StorageProp(PIN_REVISION) pinRevision: number = 0;
  @Prop showEmpty: boolean = false;
  @Prop homeDirectory: boolean = false;
  @Prop groupOnlineDevices: string[] = [];
  @Prop groups: HomeGroupRow[] = [];
  @Prop directoryKeys: string[] = [];
  @Prop directoryCompanions: Map<string, TeammateRosterEntry> = new Map();
  onOpenHomeGroup: (group: HomeGroupRow) => void = (_group: HomeGroupRow): void => {};
  @Prop rooms: ChatRoom[] = [];
  @Prop actors: ChatActor[] = [];
  @Prop localCompanions: TeammateRosterEntry[] = [];
  @Prop summaries: ChatConversationSummary[] = [];
  @Prop labels: ChatStrings = new ChatStrings();
  @State private query: string = '';
  deviceName: (deviceId: string) => string = (_id: string): string => '';
  onOpenGroup: (id: string) => void = (_id: string): void => {};
  onOpenCompanion: (actor: ChatActor) => void = (_actor: ChatActor): void => {};
  onLocalCompanion: (entry: TeammateRosterEntry) => void = (_entry: TeammateRosterEntry): void => {};
  onVisibleGroups: (ids: string[]) => void = (_ids: string[]): void => {};
  private open(row: ChatListRow): void {
    if (row.kind === 'group') { this.onOpenGroup(row.id); return; }
    if (row.kind === 'local') { const local = this.localCompanions.find((e: TeammateRosterEntry): boolean => e.id === row.id && e.deviceId === row.deviceId); if (local) this.onLocalCompanion(local); return; }
    const actor = this.actors.find((a: ChatActor): boolean => a.id === row.id); if (actor) this.onOpenCompanion(actor);
  }
  private companion(row: ChatListRow): TeammateRosterEntry | undefined {
    return this.localCompanions.find((item: TeammateRosterEntry): boolean => item.id === row.id && item.deviceId === row.deviceId);
  }
  private pinId(row: ChatListRow): string {
    return row.kind === 'companion' ? this.actors.find((a: ChatActor): boolean => a.id === row.id)?.externalId || row.id : row.id;
  }
  private pinned(row: ChatListRow): number {
    return this.pinRevision >= 0 ? conversationPins.time(this.pinId(row), row.deviceId, this.companion(row)) : 0;
  }
  @Builder
  pinMenu(row: ChatListRow) {
    Menu() {
      MenuItem({ content: this.pinned(row) ? $r('app.string.link162_unpin') : $r('app.string.link162_pin') })
        .onClick(() => {
          void conversationPins.toggle(this.pinId(row), row.deviceId, this.companion(row)).catch((): void => {
            uiToast(this.getUIContext(), $r('app.string.link162_pinFailed'));
          });
        })
    }
  }
  private visibleRows(): ChatListRow[] {
    if (this.homeDirectory) return [];
    return chatListRows(this.actors, this.rooms, this.summaries, this.query, this.localCompanions)
      .sort((a: ChatListRow, b: ChatListRow): number => this.pinned(b) - this.pinned(a));
  }

  private matches(title: string, subtitle: string): boolean {
    return (title + ' ' + subtitle).normalize('NFKC').toLowerCase().includes(this.query.normalize('NFKC').trim().toLowerCase());
  }

  private visibleDirectoryKeys(): string[] {
    return this.directoryKeys.filter((key: string): boolean => {
      const companion = this.directoryCompanions.get(key);
      if (companion) return this.matches(companion.name, '');
      const group = this.groups.find((row: HomeGroupRow): boolean => row.key() === key);
      return !!group && this.matches(group.title, group.subtitle);
    });
  }

  @Builder
  directoryCompanion(row: TeammateRosterEntry) {
    if (this.matches(row.name, '')) {
      Row({ space: UI_SPACE_GROUP }) {
        TeammateAvatar({ teammate: row, diameter: CHAT_AVATAR_DIAMETER })
        Text(row.name).fontSize(UI_FONT_LIST_TITLE).fontColor($r('app.color.text_primary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding(UI_SPACE_PAGE)
        .focusable(true).onClick(() => this.onLocalCompanion(row))
    }
  }

  build() {
    Column({ space: UI_SPACE_INLINE }) {
      TextInput({ text: this.query, placeholder: this.labels.search })
        .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).placeholderColor($r('app.color.text_placeholder'))
        .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_CONTROL)
        .margin({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }).constraintSize({ maxWidth: '100%' })
        .onChange((value: string): void => { this.query = value; })
      List() {
        if (this.showEmpty && this.visibleRows().length === 0) {
          ListItem() { UiEmptyState({ heading: this.labels.empty }) }
        }
        if (this.homeDirectory) {
          ForEach(this.visibleDirectoryKeys(), (key: string) => {
            ListItem() {
              if (this.directoryCompanions.has(key)) {
                this.directoryCompanion(this.directoryCompanions.get(key) as TeammateRosterEntry)
              } else {
                HomeGroupListRow({ group: this.groups.find((row: HomeGroupRow): boolean => row.key() === key) as HomeGroupRow,
                  identities: this.localCompanions, groupOnlineDevices: this.groupOnlineDevices, onOpen: this.onOpenHomeGroup })
              }
            }
          }, (key: string): string => key)
        }
        ForEach(this.visibleRows(), (row: ChatListRow) => {
          ListItem() {
            Row({ space: UI_SPACE_GROUP }) {
              if (/^https:\/\/[^/]*[^@]\//.test(row.avatar) && !/^https:\/\/[^/]*@/.test(row.avatar)) {
                Image(row.avatar).width(CHAT_AVATAR_DIAMETER).height(CHAT_AVATAR_DIAMETER).borderRadius(CHAT_AVATAR_DIAMETER / 2).objectFit(ImageFit.Cover).flexShrink(0)
              } else {
                Text(Array.from(row.title)[0] ?? '').fontSize(UI_FONT_LIST_TITLE).maxFontScale(1.15).maxLines(1).accessibilityLevel('no').fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
                  .width(CHAT_AVATAR_DIAMETER).height(CHAT_AVATAR_DIAMETER).textAlign(TextAlign.Center).borderRadius(CHAT_AVATAR_DIAMETER / 2).backgroundColor($r('app.color.bg_chip')).flexShrink(0)
              }
              Column({ space: UI_SPACE_TIGHT }) {
                Text(row.title).fontSize(UI_FONT_LIST_TITLE).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(row.summary || (row.deviceId ? this.deviceName(row.deviceId) || this.labels.cloud : this.labels.cloud))
                  .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              if (this.pinned(row)) { Text($r('app.string.link162_pinned')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.accent')) }
              if (row.hasUnread) {
                if (row.unread > 0) {
                  Text(String(row.unread)).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.chat_cta_text')).backgroundColor($r('app.color.chat_cta'))
                    .borderRadius(UI_RADIUS_PILL).padding({ left: 6, right: 6 }).constraintSize({ minWidth: UI_SPACE_PAGE }).constraintSize({ minHeight: UI_SPACE_PAGE }).textAlign(TextAlign.Center)
                } else {
                  Circle().width(UI_SPACE_INLINE).height(UI_SPACE_INLINE).fill($r('app.color.accent'))
                }
              }
            }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_GROUP, bottom: UI_SPACE_GROUP }).constraintSize({ minHeight: CHAT_AVATAR_DIAMETER + 2 * UI_SPACE_GROUP })
            .bindContextMenu(this.pinMenu(row), ResponseType.LongPress)
            .alignItems(VerticalAlign.Center).focusable(true).onClick((): void => this.open(row))
          }.onVisibleAreaChange([0, 0.5], (visible: boolean, ratio: number): void => { if (visible && ratio >= 0.5 && row.kind === 'group') this.onVisibleGroups([row.id]); })
        }, (row: ChatListRow): string => row.key + ':' + this.pinned(row))
      }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
      .divider({ strokeWidth: 0.5, color: $r('app.color.border'), startMargin: 72, endMargin: 16 })
    }.width('100%').height('100%').backgroundColor(Color.Transparent)
  }
}

@Component
export struct HomeGroupListRow {
  @Prop groupOnlineDevices: string[] = [];
  @Prop group: HomeGroupRow = new HomeGroupRow();
  @Prop identities: TeammateRosterEntry[] = [];
  onOpen: (group: HomeGroupRow) => void = (_group: HomeGroupRow): void => {};

  build() {
    Row({ space: UI_SPACE_GROUP }) {
      BotGroupDuoAvatar({ group: this.group, identities: this.identities,
        online: !this.group.deviceId || this.groupOnlineDevices.includes(this.group.deviceId) })
      Column({ space: UI_SPACE_TIGHT }) {
        Text(this.group.title).fontSize(UI_FONT_LIST_TITLE).fontColor($r('app.color.text_primary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.group.subtitle) {
          Text(this.group.subtitle).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      HomeGroupBadge({ group: this.group })
    }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
      .focusable(true).onClick(() => this.onOpen(this.group))
  }
}
