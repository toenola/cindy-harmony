import { harmonyV12String } from '../../../core/HarmonyStrings';
import { HomeGroupRow } from '../../../core/chat/HomeGroupRows';
import { TeammateRosterEntry } from '../../../core/tasks/TeammateRoster';
import { BotGroupDuoAvatar } from '../../companions/BotGroupDuoAvatar';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_ACTION_SMALL, UI_FONT_BODY, UI_FONT_SECONDARY, UI_FONT_TITLE_S,
  UI_ICON_SIZE_COMPACT, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../../UiKit';
import { uiAccessibleString } from '../../common/UiAccessibility';
import { GlassListDivider } from '../../common/GlassListDivider';
import { UiCard, UiListGroup, UiListRow } from '../../common/UiList';
import { uiMenuOptions } from '../../common/UiOverlay';
import { UiSegmented } from '../../common/UiSegmented';
import { glassTint, LocalControl, surfaceContentOpacity } from '../../common/UiSurfaceModifiers';
import { GROUP_SETTINGS_AVATAR, GROUP_SETTINGS_CAMERA_BADGE, GROUP_SETTINGS_ROW_DIVIDER, SHEET_GLASS_LEVEL,
  UI_CONVERSATION_SEGMENT_MAX_WIDTH, UI_RADIUS_PILL } from '../../common/UiSurfaceTokens';
import { GroupMembersTab } from './GroupMembersTab';
import { GroupChoice, GroupChoiceRow, GroupPersonRow } from './GroupSettingsRows';
import { GroupMembership, GroupSettingsComputer, GroupSettingsData, GroupSettingsInput, GroupSettingsMember, groupAccessLabel,
  groupMembership, groupOwnBots, groupSelf } from './GroupSettingsModel';

const NOTIFICATION_CHOICES: GroupChoice[] = [
  { id: 'all', label: $r('app.string.group169_notify_all') },
  { id: 'mentions', label: $r('app.string.group169_notify_mentions') },
  { id: 'none', label: $r('app.string.group169_notify_none') },
];

@Component
struct GroupSettingsHero {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Require @Prop data: GroupSettingsData;
  @Prop busy: boolean = false;
  @State private pictureMenu: boolean = false;
  @State private inviteMenu: boolean = false;
  onPicture: (reset: boolean) => void = (): void => {};
  onInviteFriends: () => void = (): void => {};
  onInviteBots: () => void = (): void => {};

  private mark(): HomeGroupRow {
    const row = new HomeGroupRow();
    row.title = this.data.name;
    row.picture = this.data.picture;
    row.deviceId = this.data.deviceId;
    row.members = this.data.members.map((member: GroupSettingsMember): TeammateRosterEntry => member.avatar);
    return row;
  }

  private summary(): string {
    const context = getContext(this);
    const count = harmonyV12String(context, 'g1_member_count', String(this.data.members.length));
    const self = groupSelf(this.data);
    if (!self || !this.data.serverBacked) return count;
    const role = self.role === 'owner' ? 'group169_you_owner' : self.role === 'admin' ? 'group169_you_admin' : 'group169_you_member';
    return count + ' · ' + harmonyV12String(context, role);
  }

  private pictureEditable(): boolean {
    return this.data.writable && this.data.support.picture;
  }

  private botsHint(): Resource {
    if (this.data.canInviteBots) return $r('app.string.group169_invite_bots_hint');
    return groupSelf(this.data)?.external ? $r('app.string.group169_invite_bots_locked_external') : $r('app.string.group169_invite_bots_locked');
  }

  @Builder
  private pictureOptions() {
    Menu() {
      MenuItem({ content: $r('app.string.group169_change_picture') })
        .onClick((): void => { this.pictureMenu = false; this.onPicture(false); })
      if (this.data.picture) {
        MenuItem({ content: $r('app.string.group169_reset_picture') })
          .onClick((): void => { this.pictureMenu = false; this.onPicture(true); })
      }
    }
  }

  @Builder
  private inviteItem(title: Resource, hint: Resource, itemEnabled: boolean) {
    Column({ space: UI_SPACE_TIGHT }) {
      Text(title).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
      Text(hint).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
    }
    .alignItems(HorizontalAlign.Start).opacity(surfaceContentOpacity(itemEnabled))
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
  }

  @Builder
  private inviteOptions() {
    Menu() {
      if (this.data.support.inviteFriends) {
        MenuItem(this.inviteItem($r('app.string.group169_invite_friends'), this.data.canInviteFriends ?
          $r('app.string.group169_invite_friends_hint') : $r('app.string.group169_invite_friends_locked'), this.data.canInviteFriends))
          .enabled(this.data.canInviteFriends)
          .onClick((): void => { this.inviteMenu = false; this.onInviteFriends(); })
      }
      if (this.data.support.inviteBots) {
        MenuItem(this.inviteItem($r('app.string.group169_invite_bots'), this.botsHint(), this.data.canInviteBots))
          .enabled(this.data.canInviteBots)
          .onClick((): void => { this.inviteMenu = false; this.onInviteBots(); })
      }
    }
  }

  @Builder
  private picture() {
    BotGroupDuoAvatar({ group: this.mark(), diameter: GROUP_SETTINGS_AVATAR, online: this.data.online })
  }

  build() {
    Row({ space: UI_SPACE_GROUP }) {
      if (this.pictureEditable()) {
        Button({ type: ButtonType.Normal }) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            this.picture()
            Stack() {
              SymbolGlyph($r('sys.symbol.camera_fill')).fontSize(UI_SPACE_GROUP).fontColor([$r('app.color.text_secondary')])
            }.width(GROUP_SETTINGS_CAMERA_BADGE).height(GROUP_SETTINGS_CAMERA_BADGE).borderRadius(UI_RADIUS_PILL)
              .backgroundColor($r('app.color.bg_card')).border({ width: 1, color: $r('app.color.border') })
          }.width(GROUP_SETTINGS_AVATAR).height(GROUP_SETTINGS_AVATAR)
        }
        .buttonStyle(ButtonStyleMode.TEXTUAL).backgroundColor(Color.Transparent).padding(0)
        .width(GROUP_SETTINGS_AVATAR).height(GROUP_SETTINGS_AVATAR).enabled(!this.busy)
        .accessibilityText(uiAccessibleString(this.getUIContext(), $r('app.string.group169_change_picture')))
        .onClick((): void => { this.pictureMenu = true; })
        .bindMenu(this.pictureMenu, this.pictureOptions(), uiMenuOptions((): void => { this.pictureMenu = false; }))
      } else {
        this.picture()
      }
      Column({ space: UI_SPACE_TIGHT }) {
        Text(this.data.name).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          .width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.summary()).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          .width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      if (this.data.support.inviteFriends || this.data.support.inviteBots) {
        Button({ type: ButtonType.Normal }) {
          Row({ space: UI_SPACE_TIGHT }) {
            SymbolGlyph($r('sys.symbol.person_badge_plus')).fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_primary')])
            Text($r('app.string.group169_invite')).fontSize(UI_FONT_ACTION_SMALL).fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary')).maxLines(1)
          }
        }
        .buttonStyle(ButtonStyleMode.TEXTUAL).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
        .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP }).flexShrink(0).enabled(!this.busy)
        .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode), true))
        .onClick((): void => { this.inviteMenu = true; })
        .bindMenu(this.inviteMenu, this.inviteOptions(), uiMenuOptions((): void => { this.inviteMenu = false; }, Placement.BottomRight))
      }
    }.width('100%')
  }
}

@Component
export struct GroupSettingsHome {
  @Require @Prop data: GroupSettingsData;
  @Prop busy: boolean = false;
  @Prop tab: number = 0;
  onTab: (index: number) => void = (): void => {};
  onOpen: (page: string, memberId: string) => void = (): void => {};
  onAct: (type: string, input: GroupSettingsInput) => void = (): void => {};
  onPicture: (reset: boolean) => void = (): void => {};
  onInviteFriends: () => void = (): void => {};
  onLifecycle: (action: string) => void = (): void => {};
  onRole: (member: GroupSettingsMember) => void = (): void => {};
  onTransfer: (member: GroupSettingsMember) => void = (): void => {};
  onRemove: (member: GroupSettingsMember) => void = (): void => {};

  private membership(): GroupMembership { return groupMembership(this.data.members, this.data.serverBacked); }
  private profile(): boolean { return this.data.support.profile && !this.data.dissolved; }
  private computers(): boolean { return this.data.support.computers && !this.data.dissolved; }
  private notifications(): boolean { return this.data.support.notifications && !this.data.dissolved; }
  private selfEditable(): boolean { return this.data.online && !this.data.archived && !this.busy; }

  private notificationHint(): Resource | undefined {
    if (!this.notifications()) return undefined;
    return this.data.notificationMode === 'none' ? $r('app.string.group169_notify_none_hint') :
      this.data.notificationMode === 'mentions' ? $r('app.string.group169_notify_mentions_hint') : $r('app.string.group169_notify_all_hint');
  }

  private notificationLabel(): ResourceStr {
    return NOTIFICATION_CHOICES.find((choice: GroupChoice): boolean => choice.id === this.data.notificationMode)?.label ?? '';
  }

  private computerLabel(): ResourceStr {
    return this.data.computers.find((row: GroupSettingsComputer): boolean => row.id === this.data.computerId)?.name
      ?? $r('app.string.group169_choose_computer');
  }

  private leaveHint(membership: GroupMembership): Resource {
    if (membership.mustDissolve) return $r('app.string.group169_leave_dissolve_hint');
    if (membership.mustTransfer) return $r('app.string.group169_transfer_leave_hint');
    return groupOwnBots(this.data).length ? $r('app.string.group169_leave_hint') : $r('app.string.group169_leave_hint_alone');
  }

  private leaves(): boolean {
    const membership = this.membership();
    return this.data.support.leave && (membership.canLeave || membership.mustTransfer);
  }

  private dissolves(): boolean {
    return this.data.support.dissolve && this.data.owner;
  }

  @Builder
  private closedNotice(note: Resource) {
    UiCard() {
      Text(note).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_secondary'))
    }
  }

  @Builder
  private about() {
    if (this.data.topic.trim() || this.data.description.trim() || (this.data.writable && this.data.support.about)) {
      UiListGroup({ heading: $r('app.string.group169_about'),
        toggleLabel: this.data.writable && this.data.support.about ? (this.data.topic.trim() || this.data.description.trim() ?
          $r('app.string.group169_edit') : $r('app.string.group169_add')) : undefined,
        onToggle: (): void => { if (!this.busy) this.onOpen('edit', ''); } }) {
        Column({ space: UI_SPACE_TIGHT }) {
          if (this.data.topic.trim()) {
            Text(this.data.topic.trim()).fontSize(UI_FONT_BODY).fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice)
          }
          if (this.data.description.trim()) {
            Text(this.data.description.trim()).fontSize(UI_FONT_SECONDARY)
              .fontColor($r('app.color.text_secondary')).copyOption(CopyOptions.LocalDevice)
          }
          if (!this.data.topic.trim() && !this.data.description.trim()) {
            Text($r('app.string.group169_about_empty')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_PAGE)
      }
    }
  }

  @Builder
  private mine() {
    if (this.profile() || this.computers() || this.notifications()) {
      UiListGroup({ heading: $r('app.string.group169_me'), footer: this.notificationHint() }) {
        if (this.profile()) {
          GroupPersonRow({ label: $r('app.string.group169_my_profile'), value: groupSelf(this.data)?.name ?? '',
            avatar: groupSelf(this.data)!.avatar, online: this.data.online, trailing: 'chevron', rowEnabled: !this.busy,
            onRowClick: (): void => this.onOpen('profile', '') })
        }
        if (this.profile() && (this.computers() || this.notifications())) { GlassListDivider({ start: UI_SPACE_PAGE }) }
        if (this.computers()) {
          GroupChoiceRow({ label: $r('app.string.group169_computer'), value: this.computerLabel(), current: this.data.computerId,
            options: this.data.computers.map((row: GroupSettingsComputer): GroupChoice => ({ id: row.id, label: row.name })),
            rowEnabled: this.selfEditable() && this.data.computers.length > 0,
            onChoose: (id: string): void => this.onAct('assistantDevice', { 'deviceId': id }) })
        }
        if (this.computers() && this.notifications()) { GlassListDivider({ start: UI_SPACE_PAGE }) }
        if (this.notifications()) {
          GroupChoiceRow({ label: $r('app.string.group169_notifications'), value: this.notificationLabel(),
            current: this.data.notificationInherited ? '' : this.data.notificationMode, options: NOTIFICATION_CHOICES,
            rowEnabled: this.selfEditable(), onChoose: (id: string): void => this.onAct('notifications', { 'mode': id }) })
        }
      }
    }
  }

  @Builder
  private companions() {
    if (this.data.support.ownBots && !this.data.archived && !this.data.dissolved && groupOwnBots(this.data).length > 0) {
      UiListGroup({ heading: $r('app.string.group169_my_bots'), footer: $r('app.string.group169_my_bots_hint') }) {
        ForEach(groupOwnBots(this.data), (member: GroupSettingsMember, index: number) => {
          if (index > 0) { GlassListDivider({ start: GROUP_SETTINGS_ROW_DIVIDER }) }
          GroupPersonRow({ label: member.name, value: groupAccessLabel(member), avatar: member.avatar, online: this.data.online,
            dimmed: member.paused, trailing: 'chevron', rowEnabled: !this.busy,
            onRowClick: (): void => this.onOpen('companion', member.id) })
        }, (member: GroupSettingsMember, index: number): string => [index, member.id, member.name, member.access, member.paused, member.avatar.avatarValue].join(':'))
      }
    }
  }

  @Builder
  private management() {
    if (this.data.manager) {
      UiListGroup({ heading: '', headingHidden: true, footer: $r('app.string.group169_manage_hint') }) {
        UiListRow({ label: $r('app.string.group169_manage'), showChevron: true, rowEnabled: !this.busy,
          onRowClick: (): void => this.onOpen('manage', '') })
        if (this.data.support.joinControl && !this.data.archived) {
          GlassListDivider({ start: UI_SPACE_PAGE })
          UiListRow({ label: $r('app.string.group169_join_requests'), showChevron: true, rowEnabled: this.data.online && !this.busy,
            value: (this.data.joinPolicy?.pendingCount ?? 0) > 0 ? String(this.data.joinPolicy?.pendingCount) : undefined,
            onRowClick: (): void => this.onOpen('joinRequests', '') })
        }
      }
    }
  }

  @Builder
  private departure() {
    if (!this.data.dissolved && (this.leaves() || this.dissolves())) {
      UiListGroup({ heading: '', headingHidden: true, footer: this.leaveHint(this.membership()) }) {
        if (this.leaves()) {
          UiListRow({ label: $r('app.string.group169_leave'), destructive: true, showChevron: this.membership().mustTransfer,
            rowEnabled: this.data.online && !this.busy,
            onRowClick: (): void => {
              if (this.membership().mustTransfer) this.onOpen('transferLeave', '');
              else this.onLifecycle('leave');
            } })
        }
        if (this.leaves() && this.dissolves()) { GlassListDivider({ start: UI_SPACE_PAGE }) }
        if (this.dissolves()) {
          UiListRow({ label: this.membership().mustDissolve ? $r('app.string.group169_leave_dissolve') : $r('app.string.group169_dissolve'),
            destructive: true, rowEnabled: this.data.online && !this.busy,
            onRowClick: (): void => this.onLifecycle(this.membership().mustDissolve ? 'leaveAndDissolve' : 'dissolve') })
        }
      }
    }
  }

  build() {
    Column({ space: UI_SPACE_PAGE }) {
      GroupSettingsHero({ data: this.data, busy: this.busy || !this.data.online,
        onPicture: (reset: boolean): void => this.onPicture(reset),
        onInviteFriends: (): void => this.onInviteFriends(), onInviteBots: (): void => this.onOpen('inviteBots', '') })
      Column() {
        UiSegmented({ labels: [$r('app.string.group169_tab_settings'),
          uiAccessibleString(this.getUIContext(), $r('app.string.group169_members')) + ' ' + this.data.members.length],
          selectedIndex: this.tab, onSelectionChange: (index: number): void => this.onTab(index) })
      }.width('100%').constraintSize({ maxWidth: UI_CONVERSATION_SEGMENT_MAX_WIDTH })
      if (this.tab === 1) {
        GroupMembersTab({ data: this.data, busy: this.busy,
          onAccess: (member: GroupSettingsMember): void => this.onOpen('companion', member.id),
          onRole: (member: GroupSettingsMember): void => this.onRole(member),
          onTransfer: (member: GroupSettingsMember): void => this.onTransfer(member),
          onRemove: (member: GroupSettingsMember): void => this.onRemove(member) })
      } else {
        if (this.data.dissolved) { this.closedNotice($r('app.string.group169_dissolved')) }
        else if (this.data.archived) { this.closedNotice($r('app.string.group169_archived')) }
        this.about()
        this.mine()
        this.companions()
        this.management()
        this.departure()
      }
    }.width('100%')
  }
}
