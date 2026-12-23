import { uiAccessibleString } from '../common/UiAccessibility';
import { ChatJoinSettings } from './ChatJoinSettings';
import { ChatJoinRequestsPanel } from './ChatJoinRequestsPanel';
import { ChatJoinRequestPage, cloudJoinPolicy } from '../../core/chat/ChatJoinControl';
import { UiPaneSheet } from '../common/UiPaneSheet';
import { chatStrings } from '../../core/chat/ChatStrings';
import { UiListGroup, UiListRow } from '../common/UiList';
import { GlassListDivider } from '../common/GlassListDivider';
import { ChatSlowmode } from './ChatSlowmode';
import { chatDisplayName } from '../../core/chat/ChatModels';
import { UI_FONT_BODY, UI_ICON_SIZE_STANDARD, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { UiActionButton, UiActionKind, UiIconButton } from '../common/UiActions';
import { UiInlineError } from '../common/UiStatus';
import { uiConfirm, uiConfirmCopy } from '../common/UiOverlay';
import { ChatStore } from '../../core/chat/ChatStore';
import { ChatRead, ChatMember, ChatActor, ChatHttpError, ChatJoinDecision, chatManager } from '../../core/chat/ChatModels';
import { ChatInviteShares } from '../../core/chat/ChatInvitationStore';
import { chatActionStrings, chatErrorText, chatDestructiveText, chatRevokeInviteText } from '../../core/chat/ChatStrings';
import { util } from '@kit.ArkTS';
import { pasteboard } from '@kit.BasicServicesKit';

export function confirmGroupSettingsDiscard(context: UIContext): Promise<boolean> {
  return uiConfirm(context, uiConfirmCopy($r('app.string.v140_companion_create_unsaved_title'),
    $r('app.string.v140_companion_create_unsaved_body'), $r('app.string.v140_companion_create_discard'),
    $r('app.string.v140_companion_create_cancel'), true));
}

@Component
export struct ChatSettingsPanel {
  store: ChatStore | null = null;
  shares: ChatInviteShares | null = null;
  pickAvatar: (() => Promise<string>) | null = null;
  confirm: ((title: string, body: string) => Promise<boolean>) | null = null;
  @Prop locale: string = 'zh-CN';
  @Prop keyboardInset: number = 0;
  onClose: () => void = (): void => {};
  registerClose: (handler: (() => void) | undefined) => void = (): void => {};
  @Prop nameLabel: string = '';
  @Prop saveLabel: string = '';
  @Prop archiveLabel: string = '';
  @Prop restoreLabel: string = '';
  @State private name: string = '';
  @State private nickname: string = '';
  @State private error: string = '';
  @State private busy: boolean = false;
  @State private version: number = 0;
  @State private invite: string = '';
  @State private joinRequestsOpen: boolean = false;
  private confirmingClose: boolean = false;
  private off: (() => void) | null = null;
  private operations: Map<string, string> = new Map();
  private inviteOperation: string = '';
  private revokeOperation: string = '';
  aboutToAppear(): void {
    this.name = this.store?.page?.snapshot.room.name ?? '';
    this.nickname = this.store?.page?.snapshot.members.find((m: ChatMember): boolean => m.id === this.store?.me?.actor.id)?.nickname ?? '';
    this.registerClose((): void => { void this.requestClose(); });
    this.off = this.store?.onChanged((): void => { this.version++; }) ?? null;
  }
  aboutToDisappear(): void {
    this.registerClose(undefined);
    this.off?.();
    this.off = null;
  }

  private async requestClose(): Promise<void> {
    if (this.busy || this.confirmingClose) return;
    if (this.showJoinRequests()) { this.joinRequestsOpen = false; return; }
    if (this.profileChanged()) {
      this.confirmingClose = true;
      const discard = await confirmGroupSettingsDiscard(this.getUIContext());
      this.confirmingClose = false;
      if (!discard) return;
    }
    this.onClose();
  }
  private manager(): boolean { const page = this.store?.page, self = this.store?.me?.actor.id; return !!page && !!self && !!chatManager(page.snapshot, self); }
  private owner(): boolean { const page = this.store?.page, self = this.store?.me?.actor.id; return !!page && !!self && chatManager(page.snapshot, self)?.role === 'owner'; }
  private editable(): boolean { return this.manager() && !this.store?.page?.snapshot.room.archived && !this.store?.page?.snapshot.room.dissolved_at; }
  private own(member: ChatMember): boolean { return member.kind === 'bot' && member.ownerActorId === this.store?.me?.actor.id && !member.assistant; }
  private role(role: string): string { const s = chatActionStrings(this.locale); return role === 'owner' ? s.owner : role === 'admin' ? s.admin : s.member; }
  private async act(type: string, input: Record<string, Object | null>, destructive: boolean = false): Promise<void> {
    try { await this.runAction(type, input, destructive); }
    catch (error) {
      this.error = error instanceof ChatHttpError && error.code === 'ORG_POLICY_LOCKED' ? error.code :
        error instanceof Error ? error.message : 'CHAT_UNAVAILABLE';
    }
  }
  private async runAction(type: string, input: Record<string, Object | null>, destructive: boolean = false): Promise<void> {
    const store = this.store; if (!store || this.busy) return;
    const page = store.page; this.busy = true;
    try {
      if (destructive && (!this.confirm || !await this.confirm(chatActionStrings(this.locale).confirm, chatDestructiveText(this.locale, type, page?.snapshot.room.name ?? '')))) return;
      if (page?.snapshot.room.id !== store.page?.snapshot.room.id) return;
      const key = JSON.stringify([type, input]); let operation = this.operations.get(key);
      if (!operation) { operation = util.generateRandomUUID(); this.operations.set(key, operation); }
      await store.manage(type, input, operation); this.operations.delete(key); this.error = '';
    } finally { this.busy = false; }
  }
  private async saveName(): Promise<void> { const input: Record<string, Object> = {}; input['name'] = this.name.trim(); await this.act('update', input); }
  private async saveNickname(): Promise<void> { const input: Record<string, Object | null> = {}; input['nickname'] = this.nickname.trim() || null; await this.act('nickname', input); }
  private async simple(type: string): Promise<void> { const input: Record<string, Object> = {}; await this.act(type, input, type === 'leave' || type === 'dissolve'); }
  private async member(member: ChatMember, action: string): Promise<void> {
    const input: Record<string, Object> = {}; input['actorId'] = member.id; input['action'] = action;
    if (action === 'role') input['role'] = member.role === 'admin' ? 'member' : 'admin';
    await this.act('member', input, action === 'remove');
  }
  private async transfer(member: ChatMember): Promise<void> { const input: Record<string, Object> = {}; input['actorId'] = member.id; await this.act('transfer', input, true); }
  private async addBot(actor: ChatActor): Promise<void> { const input: Record<string, Object> = {}; input['actorId'] = actor.id; input['action'] = 'invite'; await this.act('member', input); }
  private async notifications(mode: string): Promise<void> { const input: Record<string, Object> = {}; input['mode'] = mode; await this.act('notifications', input); }
  private async access(member: ChatMember, value: string): Promise<void> {
    const input: Record<string, Object> = {}; input['actorId'] = member.id; input['access'] = value; input['expectedRevision'] = member.accessRevision ?? -1; await this.act('botAccess', input);
  }
  private async toggle(key: string, value: boolean): Promise<void> { const input: Record<string, Object> = {}; input[key] = value; await this.act('update', input); }
  private async avatar(group: boolean = false): Promise<void> {
    if (!this.pickAvatar || this.busy) return;
    try { const avatar = await this.pickAvatar(); if (!avatar) return; const input: Record<string, Object> = {}; input['avatar'] = avatar; await this.act(group ? 'update' : 'avatar', input); }
    catch (_) { this.error = 'PROFILE_AVATAR_UPLOAD_FAILED'; }
  }
  private async createInvite(): Promise<void> {
    if (!this.store || !this.shares || this.busy) return; this.busy = true;
    try { this.inviteOperation = this.inviteOperation || util.generateRandomUUID(); this.invite = await this.store.inviteLink(this.shares, this.inviteOperation); this.error = ''; }
    catch (e) { this.error = e instanceof Error ? e.message : 'CHAT_UNAVAILABLE'; } finally { this.busy = false; }
  }
  private async revokeInvite():Promise<void>{
    const store=this.store,shares=this.shares,link=this.invite;if(!store||!shares||!link||this.busy||!this.confirm)return;
    this.busy=true;
    try{if(!await this.confirm(chatActionStrings(this.locale).confirm,chatRevokeInviteText(this.locale)))return;
      this.revokeOperation=this.revokeOperation||util.generateRandomUUID();await store.revokeInvite(shares,link,this.revokeOperation);
      this.invite='';this.inviteOperation='';this.revokeOperation='';this.error='';
    }catch(e){this.error=e instanceof Error?e.message:'CHAT_UNAVAILABLE';}finally{this.busy=false;}
  }
  private publicInvite(): boolean { return this.invite.includes('/g/'); }
  private legacyMemberInvites(): boolean {
    return this.store?.supportsJoinControl() !== true && this.store?.capability('groupMemberInvites') === true;
  }
  private updateJoinPolicy(input: Record<string, Object>): void {
    void this.act('update', input);
  }
  private async decideJoinRequest(requestId: string, decision: ChatJoinDecision): Promise<void> {
    await this.runAction('decideJoinRequest', { 'requestId': requestId, 'decision': decision });
  }
  private async copyInvite(): Promise<void> { if (this.invite) await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.invite)); }
  private notificationSelected(mode: string): boolean {
    const reads = this.store?.page?.snapshot.reads;
    if (reads === undefined) return mode === 'all';
    const main = reads.find((read: ChatRead): boolean => read.thread_key === 'main');
    const current = main?.muted ? 'none' : main?.notification_scope ?? 'all';
    return current === mode;
  }

  private profileChanged(): boolean {
    const page = this.store?.page;
    if (!page || page.snapshot.room.archived || page.snapshot.room.dissolved_at) return false;
    const original = page.snapshot.members.find((m: ChatMember): boolean => m.id === this.store?.me?.actor.id)?.nickname ?? '';
    return (this.editable() && this.name.trim() !== page.snapshot.room.name) || this.nickname.trim() !== original;
  }

  private async saveProfile(): Promise<void> {
    const page = this.store?.page;
    if (!page) return;
    const original = page.snapshot.members.find((m: ChatMember): boolean => m.id === this.store?.me?.actor.id)?.nickname ?? '';
    if (this.editable() && this.name.trim() && this.name.trim() !== page.snapshot.room.name) {
      await this.saveName();
      if (this.error) return;
    }
    if (this.nickname.trim() !== original) await this.saveNickname();
  }

  private showJoinRequests(): boolean {
    return this.joinRequestsOpen && this.version >= 0 && this.editable() && this.store?.supportsJoinControl() === true;
  }

  @Builder
  profileActions() {
    if (this.busy) {
      LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD)
        .accessibilityText($r('app.string.task_detail_saving'))
    } else if (this.showJoinRequests()) {
      UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: uiAccessibleString(this.getUIContext(), $r('app.string.v139_home_back')),
        onAction: (): void => { this.joinRequestsOpen = false; } })
    } else if (this.version >= 0 && this.profileChanged()) {
      UiActionButton({ label: this.saveLabel || chatActionStrings(this.locale).save, compact: true,
        kind: UiActionKind.Primary, actionEnabled: !this.editable() || !!this.name.trim(),
        onAction: (): void => { void this.saveProfile(); } })
    }
  }

  build() {
    Column() {
      UiPaneSheet({ heading: this.showJoinRequests() ? $r('app.string.v166_join_requests') : chatStrings(this.locale).settings,
        keyboardInset: this.keyboardInset, onRequestClose: (): void => { void this.requestClose(); },
        headerAction: (): void => this.profileActions(), content: (): void => this.sheetBody() })
    }.width('100%').height('100%').padding({ bottom: this.keyboardInset })
  }

  @Builder
  private memberRows(member: ChatMember) {
    UiListRow({ label: chatDisplayName(this.store!.page!.snapshot, member.id, member.nickname || member.name),
      value: this.role(member.role) })
    if (this.editable() && this.owner() && member.role !== 'owner') {
      GlassListDivider({ start: UI_SPACE_PAGE })
      UiListRow({ label: this.role(member.role === 'admin' ? 'member' : 'admin'), rowEnabled: !this.busy,
        onRowClick: (): void => { void this.member(member, 'role'); } })
    }
    if (this.own(member) && member.accessRevision !== undefined) {
      ForEach(['none', 'chat', 'tools'], (value: string) => {
        GlassListDivider({ start: UI_SPACE_PAGE })
        UiListRow({ label: value, rowEnabled: !this.busy,
          onRowClick: (): void => { void this.access(member, value); } })
      }, (value: string): string => value)
    }
    if ((this.editable() && member.role !== 'owner') || this.own(member)) {
      GlassListDivider({ start: UI_SPACE_PAGE })
      UiListRow({ label: chatActionStrings(this.locale).remove, destructive: true, rowEnabled: !this.busy,
        onRowClick: (): void => { void this.member(member, 'remove'); } })
      if (this.editable() && this.owner() && member.role !== 'owner') {
        GlassListDivider({ start: UI_SPACE_PAGE })
        UiListRow({ label: chatActionStrings(this.locale).transfer, destructive: true, rowEnabled: !this.busy,
          onRowClick: (): void => { void this.transfer(member); } })
      }
    }
  }

  @Builder
  private sheetBody() {
    if (this.showJoinRequests()) {
      ChatJoinRequestsPanel({ locale: this.locale, writable: !this.busy,
        load: (): Promise<ChatJoinRequestPage> => this.store!.listJoinRequests(),
        decide: (id: string, decision: ChatJoinDecision): Promise<void> => this.decideJoinRequest(id, decision) })
    } else {
      this.settingsBody()
    }
  }

  @Builder
  settingsBody() {
      Column({ space: UI_SPACE_GROUP }) {
        if (this.version >= 0 && this.store?.page) {
          UiListGroup({ heading: this.nameLabel || chatActionStrings(this.locale).name }) {
          Row({ space: UI_SPACE_INLINE }) {
          TextInput({ text: this.name }).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).layoutWeight(1).enabled(!this.busy && this.editable()).onChange((name: string): void => { this.name = name; })
          }.padding(UI_SPACE_INLINE).width('100%')
          }
          if (this.manager() && !this.store.page.snapshot.room.dissolved_at) {
            UiActionButton({ label: this.store.page.snapshot.room.archived ? this.restoreLabel || chatActionStrings(this.locale).restore : this.archiveLabel || chatActionStrings(this.locale).archive, kind: UiActionKind.Secondary, actionEnabled: !this.busy, onAction: (): void => { this.simple(this.store?.page?.snapshot.room.archived ? 'restore' : 'archive'); } })
          }
          if (!this.store.page.snapshot.room.archived && !this.store.page.snapshot.room.dissolved_at) {
            UiListGroup({ heading: chatActionStrings(this.locale).nickname }) {
            Row({ space: UI_SPACE_INLINE }) {
            TextInput({ text: this.nickname }).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).fontSize(UI_FONT_BODY).layoutWeight(1).enabled(!this.busy).onChange((value: string): void => { this.nickname = value; })
            }.padding(UI_SPACE_INLINE).width('100%')
            }
            UiListGroup({ heading: '', headingHidden: true }) {
            if (this.pickAvatar && this.editable() && this.store.capability('groupAvatar')) {
              UiListRow({ label: $r('app.string.g1_edit_group_picture'), rowEnabled: !this.busy,
                onRowClick: (): void => { void this.avatar(true); } })
            }
            if (this.pickAvatar && this.store.capability('groupMemberAvatar')) { UiListRow({ label: chatActionStrings(this.locale).photos, rowEnabled: !this.busy, onRowClick: (): void => { void this.avatar(); } }) }
            if (this.shares && this.store.canInviteMembers()) { UiListRow({ label: chatActionStrings(this.locale).invite, rowEnabled: !this.busy, onRowClick: (): void => { void this.createInvite(); } }) }
            if (this.invite && (!this.publicInvite() || !!this.store.groupPublicAddress())) {
              Text(this.invite).fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice)
              if (this.publicInvite()) { Text($r('app.string.chat_public_address_shared')).fontColor($r('app.color.text_secondary')) }
              UiActionButton({ label: chatActionStrings(this.locale).copy, kind: UiActionKind.Secondary, actionEnabled: true, onAction: (): void => { this.copyInvite(); } })
              if (!this.publicInvite() && this.confirm && this.shares) {
                UiActionButton({ label: chatRevokeInviteText(this.locale), kind: UiActionKind.Danger, actionEnabled: !this.busy, onAction: (): void => { this.revokeInvite(); } })
              }
            }
            }
            if (this.store.capability('groupNotificationSettings')) {
              UiListGroup({ heading: chatActionStrings(this.locale).notifications }) {
                UiListRow({ label: chatActionStrings(this.locale).all, checkedRow: this.notificationSelected('all'),
                  rowEnabled: !this.busy, onRowClick: (): void => { void this.notifications('all'); } })
                GlassListDivider()
                UiListRow({ label: chatActionStrings(this.locale).mentions, checkedRow: this.notificationSelected('mentions'),
                  rowEnabled: !this.busy, onRowClick: (): void => { void this.notifications('mentions'); } })
                GlassListDivider()
                UiListRow({ label: chatActionStrings(this.locale).none, checkedRow: this.notificationSelected('none'),
                  rowEnabled: !this.busy, onRowClick: (): void => { void this.notifications('none'); } })
              }
            }
            if (this.editable() && this.store.capability('groupSlowmode')) {
              UiListGroup({ heading: $r('app.string.link162_slowmodeSection') }) {
                if (this.store.page.snapshot.room.chat_mode === 'topic') {
                  ChatSlowmode({ label: $r('app.string.link162_topicPostSlowmode'), busy: this.busy,
                    seconds: this.store.page.snapshot.room.topic_post_slowmode_seconds ?? 0,
                    change: (seconds: number) => { void this.act('update', { 'topicPostSlowmodeSeconds': seconds }); } })
                  GlassListDivider({ start: UI_SPACE_PAGE })
                }
                ChatSlowmode({ label: this.store.page.snapshot.room.chat_mode === 'topic' ?
                  $r('app.string.link162_topicReplySlowmode') : $r('app.string.link162_messageSlowmode'),
                  busy: this.busy, seconds: this.store.page.snapshot.room.slowmode_seconds ?? 0,
                  change: (seconds: number) => { void this.act('update', { 'slowmodeSeconds': seconds }); } })
              }
            }
            if (this.editable() && this.store.supportsJoinControl()) {
              ChatJoinSettings({ policy: cloudJoinPolicy(this.store.page.snapshot.room, this.store.page.snapshot.members), busy: this.busy,
                onOpenRequests: (): void => { this.joinRequestsOpen = true; },
                onUpdate: (input: Record<string, Object>): void => this.updateJoinPolicy(input) })
            }
            if (this.editable() && (this.legacyMemberInvites() || this.store.capability('groupMemberMentionAll'))) {
              UiListGroup({ heading: '', headingHidden: true }) {
                if (this.legacyMemberInvites()) {
                  UiListRow({ label: chatActionStrings(this.locale).invite, rowEnabled: !this.busy,
                    switchValue: this.store.page.snapshot.room.allow_member_invites === true,
                    onRowClick: (): void => { void this.toggle('allowMemberInvites', !this.store?.page?.snapshot.room.allow_member_invites); } })
                }
                if (this.legacyMemberInvites() && this.store.capability('groupMemberMentionAll')) {
                  GlassListDivider({ start: UI_SPACE_PAGE })
                }
                if (this.store.capability('groupMemberMentionAll')) {
                  UiListRow({ label: chatActionStrings(this.locale).mentionAll, rowEnabled: !this.busy,
                    switchValue: this.store.page.snapshot.room.allow_member_mention_all === true,
                    onRowClick: (): void => { void this.toggle('allowMemberMentionAll', !this.store?.page?.snapshot.room.allow_member_mention_all); } })
                }
              }
            }
            UiListGroup({ heading: chatActionStrings(this.locale).members }) {
              ForEach(this.store.page.snapshot.members.filter((m: ChatMember): boolean => m.state === 'joined'),
                (member: ChatMember, index: number) => {
                  if (index > 0) { GlassListDivider({ start: UI_SPACE_PAGE }) }
                  this.memberRows(member)
                }, (member: ChatMember): string => [member.id, member.nickname, member.name, member.role,
                  member.accessRevision].join(':'))
              ForEach(this.store.canAddBots() ? this.store.actors.filter((a: ChatActor): boolean => !this.store?.page?.snapshot.members.some((m: ChatMember): boolean => m.id === a.id && m.state === 'joined')) : [],
                (actor: ChatActor, index: number) => {
                  if (index > 0 || this.store?.page?.snapshot.members.some((member: ChatMember): boolean => member.state === 'joined')) {
                    GlassListDivider({ start: UI_SPACE_PAGE })
                  }
                  UiListRow({ label: `+ ${actor.name}`, rowEnabled: !this.busy, onRowClick: (): void => { void this.addBot(actor); } })
                }, (actor: ChatActor): string => actor.id)
            }
            if (this.confirm) {
              UiListGroup({ heading: '', headingHidden: true }) {
                UiListRow({ label: chatActionStrings(this.locale).leave, destructive: true, rowEnabled: !this.busy,
                  onRowClick: (): void => { void this.simple('leave'); } })
                if (this.owner() && this.store.capability('groupLifecycleVersion')) {
                  GlassListDivider({ start: UI_SPACE_PAGE })
                  UiListRow({ label: chatActionStrings(this.locale).dissolve, destructive: true, rowEnabled: !this.busy,
                    onRowClick: (): void => { void this.simple('dissolve'); } })
                }
              }
            }
          }
        }
        if (this.error) { UiInlineError({ message: this.error === 'ORG_POLICY_LOCKED' ?
          $r('app.string.v166_join_org_locked') : chatErrorText(this.locale, this.error) }) }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(UI_SPACE_PAGE)
  }
}
