import { pasteboard } from '@kit.BasicServicesKit';
import { ChatJoinRequestPage } from '../../../core/chat/ChatJoinControl';
import { ChatJoinDecision } from '../../../core/chat/ChatModels';
import { chatErrorText } from '../../../core/chat/ChatStrings';
import { harmonyV12String } from '../../../core/HarmonyStrings';
import { UI_ICON_SIZE_STANDARD, UI_SPACE_GROUP, UI_SPACE_PAGE } from '../../UiKit';
import { uiAccessibleString } from '../../common/UiAccessibility';
import { UiActionButton, UiActionKind, UiIconButton } from '../../common/UiActions';
import { uiConfirm, UiConfirmCopy, uiConfirmCopy, uiToast } from '../../common/UiOverlay';
import { UiPaneSheet } from '../../common/UiPaneSheet';
import { UiInlineError } from '../../common/UiStatus';
import { ChatJoinRequestsPanel } from '../ChatJoinRequestsPanel';
import { GroupCompanionPage } from './GroupCompanionPage';
import { GroupInviteBotsPage, GroupInviteFriendsPage, GroupTransferLeavePage } from './GroupInvitePages';
import { GroupManagePage } from './GroupManagePage';
import { GroupEditPage, GroupProfilePage } from './GroupProfilePages';
import { GroupSettingsHome } from './GroupSettingsHome';
import { GroupInviteCandidate, GroupSettingsData, GroupSettingsInput, GroupSettingsMember, GroupSettingsSource,
  groupMembership, groupOwnBots, groupSelf, groupSettingsConflict, groupSettingsErrorCode } from './GroupSettingsModel';

export function confirmGroupSettingsDiscard(context: UIContext): Promise<boolean> {
  return uiConfirm(context, uiConfirmCopy($r('app.string.v140_companion_create_unsaved_title'),
    $r('app.string.v140_companion_create_unsaved_body'), $r('app.string.v140_companion_create_discard'),
    $r('app.string.v140_companion_create_cancel'), true));
}

@Component
export struct GroupSettingsSheet {
  source: GroupSettingsSource | null = null;
  @Prop locale: string = 'zh-CN';
  @Prop keyboardInset: number = 0;
  registerClose: (handler: (() => void) | undefined) => void = (): void => {};
  onClose: () => void = (): void => {};
  onExited: () => void = (): void => {};
  @State private data: GroupSettingsData | undefined = undefined;
  @State private pages: string[] = [];
  @State private tab: number = 0;
  @State private memberId: string = '';
  @State private name: string = '';
  @State private topic: string = '';
  @State private description: string = '';
  @State private nickname: string = '';
  @State private savedName: string = '';
  @State private savedTopic: string = '';
  @State private savedDescription: string = '';
  @State private savedNickname: string = '';
  @State private successorId: string = '';
  @State private link: string = '';
  @State private candidates: GroupInviteCandidate[] = [];
  private editRevision?: number;
  @State private busy: boolean = false;
  @State private error: ResourceStr = '';
  @State private focusedInputId: string = '';
  private confirming: boolean = false;
  private off: (() => void) | undefined = undefined;

  aboutToAppear(): void {
    this.sync();
    this.registerClose((): void => { void this.requestClose(); });
    this.off = this.source?.onChanged((): void => this.sync());
  }

  aboutToDisappear(): void {
    this.registerClose(undefined);
    this.off?.();
  }

  private sync(): void {
    const data = this.source?.read();
    if (!data || data.dissolved) {
      if (!this.busy && (data?.dissolved === true || this.data !== undefined)) this.onClose();
      return;
    }
    if (this.pages.some((page: string): boolean => !this.reachable(page, data))) this.returnHome();
    this.data = data;
    this.candidates = this.source?.candidates() ?? [];
  }

  private reachable(page: string, data: GroupSettingsData): boolean {
    switch (page) {
      case 'manage': return data.manager;
      case 'edit': return data.manager;
      case 'joinRequests': return data.manager && data.support.joinControl && !data.archived;
      case 'profile': return data.support.profile && !data.dissolved;
      case 'companion': return data.support.ownBots && this.companion(data) !== undefined;
      case 'inviteBots': return data.canInviteBots;
      case 'inviteFriends': return data.canInviteFriends && this.source?.linkAvailable(this.link) === true;
      case 'transferLeave': return groupMembership(data.members, data.serverBacked).mustTransfer;
      default: return true;
    }
  }

  private companion(data: GroupSettingsData): GroupSettingsMember | undefined {
    return groupOwnBots(data).find((member: GroupSettingsMember): boolean => member.id === this.memberId);
  }

  private successor(): string {
    const people = groupMembership(this.data?.members ?? [], this.data?.serverBacked === true).candidates;
    return people.find((member: GroupSettingsMember): boolean => member.id === this.successorId)?.id ?? people[0]?.id ?? '';
  }

  private page(): string {
    return this.pages.length > 0 ? this.pages[this.pages.length - 1] : 'home';
  }

  private open(page: string, memberId: string = ''): void {
    const data = this.data;
    if (!data || this.busy) return;
    this.error = '';
    if (page === 'companion') this.memberId = memberId;
    if (page === 'transferLeave') this.successorId = '';
    if (page === 'edit') {
      this.name = data.name;
      this.topic = data.topic;
      this.description = data.description;
      this.savedName = data.name;
      this.savedTopic = data.topic;
      this.savedDescription = data.description;
      this.editRevision = data.revision;
    }
    if (page === 'profile') {
      this.nickname = groupSelf(data)?.nickname ?? '';
      this.savedNickname = this.nickname;
    }
    if (this.reachable(page, data)) this.pages = this.pages.concat([page]);
  }

  private back(): void {
    this.getUIContext().getFocusController().clearFocus();
    this.error = '';
    this.pages = this.pages.slice(0, this.pages.length - 1);
  }

  private returnHome(): void {
    this.getUIContext().getFocusController().clearFocus();
    this.error = '';
    this.pages = [];
  }

  private draftChanged(): boolean {
    if (this.page() === 'edit') {
      return this.name.trim() !== this.savedName.trim() || this.topic.trim() !== this.savedTopic.trim() ||
        this.description.trim() !== this.savedDescription.trim();
    }
    return this.page() === 'profile' && this.nickname.trim() !== this.savedNickname.trim();
  }

  private canSave(): boolean {
    if (this.page() === 'edit') return this.data?.writable === true && this.name.trim().length > 0;
    return this.data?.selfWritable === true;
  }

  private async requestClose(leave: boolean = false): Promise<void> {
    if (this.busy || this.confirming) return;
    if (this.draftChanged()) {
      this.confirming = true;
      const discard = await confirmGroupSettingsDiscard(this.getUIContext());
      this.confirming = false;
      if (!discard) return;
    }
    if (!leave && this.pages.length > 0) this.back();
    else this.onClose();
  }

  private async confirm(copy: UiConfirmCopy): Promise<boolean> {
    if (this.busy || this.confirming) return false;
    const group = this.data?.id;
    this.confirming = true;
    const accepted = await uiConfirm(this.getUIContext(), copy);
    this.confirming = false;
    return accepted && group === this.source?.read()?.id;
  }

  private errorMessage(error: Object, fallback: Resource): ResourceStr {
    const code = groupSettingsErrorCode(error);
    if (code.includes('ORG_POLICY_LOCKED')) return $r('app.string.v166_join_org_locked');
    if (groupSettingsConflict(error)) return $r('app.string.group169_conflict');
    const text = chatErrorText(this.locale, code);
    return text === chatErrorText(this.locale, 'CHAT_UNAVAILABLE') ? fallback : text;
  }

  private async run(task: () => Promise<void>, fallback: Resource = $r('app.string.group169_save_failed'),
    exiting: boolean = false): Promise<boolean> {
    if (this.busy) return false;
    this.busy = true;
    this.error = '';
    let succeeded = false;
    try {
      await task();
      succeeded = true;
      return true;
    } catch (error) {
      const message = this.errorMessage(error as Object, fallback);
      if (this.draftChanged()) this.error = message;
      else uiToast(this.getUIContext(), message);
      return false;
    } finally {
      this.busy = false;
      if (!exiting || !succeeded) this.sync();
    }
  }

  private act(type: string, input: GroupSettingsInput, fallback?: Resource): Promise<boolean> {
    return this.run((): Promise<void> => this.source!.perform(type, input), fallback);
  }

  private async save(): Promise<void> {
    if (this.page() === 'profile') {
      if (await this.act('nickname', { 'nickname': this.nickname.trim() || null })) this.back();
      return;
    }
    const input: GroupSettingsInput = {};
    if (this.name.trim() !== this.savedName.trim()) input['name'] = this.name.trim();
    if (this.topic.trim() !== this.savedTopic.trim()) input['topic'] = this.topic.trim();
    if (this.description.trim() !== this.savedDescription.trim()) input['description'] = this.description.trim();
    if (this.editRevision !== undefined) input['expectedRevision'] = this.editRevision;
    const saved = await this.run(async (): Promise<void> => {
      try { await this.source!.perform('update', input); }
      catch (error) {
        if (groupSettingsConflict(error as Object)) this.editRevision = undefined;
        throw error as Error;
      }
    });
    if (saved) this.back();
  }

  private async changeAvatar(group: boolean, reset: boolean): Promise<void> {
    const source = this.source;
    if (!source) return;
    await this.run(async (): Promise<void> => {
      const avatar = reset ? null : await source.pickAvatar();
      if (avatar === '') return;
      await source.perform(group ? 'update' : 'avatar', { 'avatar': avatar });
    }, group ? $r('app.string.group169_picture_failed') : $r('app.string.group169_avatar_failed'));
  }

  private async inviteFriends(): Promise<void> {
    const created = await this.run(async (): Promise<void> => { this.link = await this.source!.inviteLink(); },
      $r('app.string.group169_lifecycle_failed'));
    if (created) this.open('inviteFriends');
  }

  private async copyLink(): Promise<void> {
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.link));
      uiToast(this.getUIContext(), $r('app.string.group169_copied'));
    } catch (_error) {
      uiToast(this.getUIContext(), $r('app.string.group169_copy_failed'));
    }
  }

  private async revokeLink(): Promise<void> {
    if (!await this.confirm(uiConfirmCopy($r('app.string.group169_revoke_invite'), $r('app.string.group169_revoke_invite_note'),
      $r('app.string.group169_revoke_invite'), $r('app.string.v139_home_cancel'), true))) return;
    if (await this.run((): Promise<void> => this.source!.revokeInvite(this.link), $r('app.string.group169_lifecycle_failed'))) this.back();
  }

  private async inviteBot(candidate: GroupInviteCandidate): Promise<void> {
    if (await this.act('member', { 'actorId': candidate.id, 'action': 'invite' }, $r('app.string.group169_lifecycle_failed'))) {
      uiToast(this.getUIContext(), $r('app.string.group169_bot_added', candidate.name));
    }
  }

  private async setTopicMode(enabled: boolean): Promise<void> {
    if (!enabled) {
      await this.act('update', { 'chatMode': 'standard' });
      return;
    }
    if (this.data?.responseMode !== 'all') {
      await this.act('update', { 'chatMode': 'topic' });
      return;
    }
    if (await this.confirm(uiConfirmCopy($r('app.string.group169_topic_switch_title'), $r('app.string.group169_topic_switch_note'),
      $r('app.string.group169_topic_switch_confirm'), $r('app.string.v139_home_cancel')))) {
      await this.act('update', { 'chatMode': 'topic', 'responseMode': 'mentioned' });
    }
  }

  private async setArchived(archived: boolean): Promise<void> {
    const title = archived ? $r('app.string.group169_archive') : $r('app.string.group169_unarchive');
    if (await this.confirm(uiConfirmCopy(title, archived ? $r('app.string.group169_archive_note') : $r('app.string.group169_unarchive_note'),
      title, $r('app.string.v139_home_cancel'), archived))) {
      await this.act(archived ? 'archive' : 'restore', {}, $r('app.string.group169_lifecycle_failed'));
    }
  }

  private async setAccess(member: GroupSettingsMember, access: string): Promise<void> {
    if (access === 'tools' && !await this.confirm(uiConfirmCopy($r('app.string.group169_authorize_title', member.name),
      $r('app.string.group169_authorize_note'), $r('app.string.group169_authorize_confirm'), $r('app.string.v139_home_cancel')))) return;
    await this.act('botAccess', { 'actorId': member.id, 'access': access, 'expectedRevision': member.accessRevision });
  }

  private async transfer(member: GroupSettingsMember): Promise<void> {
    if (await this.confirm(uiConfirmCopy($r('app.string.group169_transfer_title', member.name), $r('app.string.group169_transfer_note'),
      $r('app.string.group169_transfer'), $r('app.string.v139_home_cancel'), true))) {
      await this.act('transfer', { 'actorId': member.id }, $r('app.string.group169_lifecycle_failed'));
    }
  }

  private async remove(member: GroupSettingsMember): Promise<void> {
    const own = member.bot && member.own;
    const answering = own && this.data?.members.some((row: GroupSettingsMember): boolean => row.id === member.id && row.answering) === true;
    const title = $r('app.string.group169_remove_title', member.name);
    const ownNote = harmonyV12String(getContext(this), 'group169_remove_own_note', member.name, this.data?.name ?? '');
    const note: ResourceStr = !own ? $r('app.string.group169_remove_note') : answering ?
      ownNote + '\n\n' + harmonyV12String(getContext(this), 'group169_remove_active_note') : ownNote;
    const action = answering ? $r('app.string.group169_stop_remove') : own ? $r('app.string.group169_remove_own') : $r('app.string.group169_remove');
    if (await this.confirm(uiConfirmCopy(title, note, action, $r('app.string.v139_home_cancel'), true))) {
      await this.act('member', { 'actorId': member.id, 'action': 'remove' }, $r('app.string.group169_lifecycle_failed'));
    }
  }

  private async exit(type: string, input: GroupSettingsInput): Promise<void> {
    if (await this.run((): Promise<void> => this.source!.perform(type, input),
      $r('app.string.group169_lifecycle_failed'), true)) this.onExited();
  }

  private async lifecycle(action: string): Promise<void> {
    const title = action === 'leave' ? $r('app.string.group169_leave') :
      action === 'dissolve' ? $r('app.string.group169_dissolve') : $r('app.string.group169_leave_dissolve');
    const note = action === 'leave' ? $r('app.string.group169_leave_note') :
      action === 'dissolve' ? $r('app.string.group169_dissolve_note') : $r('app.string.group169_leave_dissolve_note');
    if (await this.confirm(uiConfirmCopy(title, note, title, $r('app.string.v139_home_cancel'), true))) {
      await this.exit(action === 'leave' ? 'leave' : 'dissolve', {});
    }
  }

  private async decideJoinRequest(requestId: string, decision: ChatJoinDecision): Promise<void> {
    this.busy = true;
    try { await this.source!.decideJoinRequest(requestId, decision); }
    finally {
      this.busy = false;
      this.sync();
    }
  }

  private heading(): Resource {
    switch (this.page()) {
      case 'manage': return $r('app.string.group169_manage');
      case 'edit': return $r('app.string.group169_edit_title');
      case 'profile': return $r('app.string.group169_my_profile');
      case 'companion': return $r('app.string.group169_access_menu');
      case 'inviteBots': return $r('app.string.group169_invite_bots');
      case 'inviteFriends': return $r('app.string.group169_invite_friends');
      case 'transferLeave': return $r('app.string.group169_transfer_leave');
      case 'joinRequests': return $r('app.string.group169_join_requests');
      default: return $r('app.string.group169_tab_settings');
    }
  }

  @Builder
  private headerLeading() {
    if (this.pages.length > 0) {
      UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: uiAccessibleString(this.getUIContext(), $r('app.string.v139_home_back')),
        actionEnabled: !this.busy, onAction: (): void => { void this.requestClose(); } })
        .margin({ left: -UI_SPACE_PAGE, right: -UI_SPACE_PAGE })
    }
  }

  @Builder
  headerAction() {
    if (this.busy) {
      LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD)
        .accessibilityText($r('app.string.task_detail_saving'))
    } else if (this.draftChanged()) {
      UiActionButton({ label: $r('app.string.v139_home_save'), kind: UiActionKind.Primary, compact: true,
        actionEnabled: this.canSave(),
        onAction: (): void => { void this.save(); } })
    }
  }

  @Builder
  private home() {
    GroupSettingsHome({ data: this.data!, busy: this.busy, tab: this.tab,
      onTab: (index: number): void => { this.tab = index; },
      onOpen: (page: string, memberId: string): void => this.open(page, memberId),
      onAct: (type: string, input: GroupSettingsInput): void => { void this.act(type, input); },
      onPicture: (reset: boolean): void => { void this.changeAvatar(true, reset); },
      onInviteFriends: (): void => { void this.inviteFriends(); },
      onLifecycle: (action: string): void => { void this.lifecycle(action); },
      onRole: (member: GroupSettingsMember): void => {
        void this.act('member', { 'actorId': member.id, 'action': 'role', 'role': member.role === 'admin' ? 'member' : 'admin' });
      },
      onTransfer: (member: GroupSettingsMember): void => { void this.transfer(member); },
      onRemove: (member: GroupSettingsMember): void => { void this.remove(member); } })
  }

  @Builder
  private subPage() {
    if (this.page() === 'manage') {
      GroupManagePage({ data: this.data!, busy: this.busy, onEdit: (): void => this.open('edit'),
        onOpenRequests: (): void => this.open('joinRequests'),
        onUpdate: (input: GroupSettingsInput): void => { void this.act('update', input); },
        onTopicMode: (enabled: boolean): void => { void this.setTopicMode(enabled); },
        onArchive: (archived: boolean): void => { void this.setArchived(archived); } })
    } else if (this.page() === 'edit') {
      GroupEditPage({ name: this.name, topic: this.topic, description: this.description, aboutShown: this.data!.support.about,
        fieldEnabled: !this.busy, onName: (value: string): void => { this.name = value; },
        onTopic: (value: string): void => { this.topic = value; },
        onDescription: (value: string): void => { this.description = value; },
        onFocusField: (id: string): void => { this.focusedInputId = id; } })
    } else if (this.page() === 'profile') {
      GroupProfilePage({ member: groupSelf(this.data!)!, nickname: this.nickname, avatarEditable: this.data!.support.memberAvatar && this.data!.selfWritable,
        fieldEnabled: !this.busy && this.data!.selfWritable, onNickname: (value: string): void => { this.nickname = value; },
        onAvatar: (reset: boolean): void => { void this.changeAvatar(false, reset); },
        onFocusField: (id: string): void => { this.focusedInputId = id; } })
    } else if (this.page() === 'companion') {
      GroupCompanionPage({ data: this.data!, member: this.companion(this.data!)!, busy: this.busy,
        onAccess: (access: string): void => { void this.setAccess(this.companion(this.data!)!, access); },
        onRemove: (): void => { void this.remove(this.companion(this.data!)!); } })
    } else if (this.page() === 'inviteBots') {
      GroupInviteBotsPage({ candidates: this.candidates, hasOwnBots: groupOwnBots(this.data!).length > 0, online: this.data!.online, busy: this.busy,
        onInvite: (candidate: GroupInviteCandidate): void => { void this.inviteBot(candidate); } })
    } else if (this.page() === 'inviteFriends') {
      GroupInviteFriendsPage({ link: this.link, publicAddress: this.link.includes('/g/'), busy: this.busy,
        onCopy: (): void => { void this.copyLink(); }, onRevoke: (): void => { void this.revokeLink(); } })
    } else if (this.page() === 'transferLeave') {
      GroupTransferLeavePage({ candidates: groupMembership(this.data!.members, this.data!.serverBacked).candidates, selectedId: this.successor(),
        online: this.data!.online, busy: this.busy, onSelect: (id: string): void => { this.successorId = id; },
        onConfirm: (): void => { void this.exit('leave', { 'transferToActorId': this.successor() }); } })
    } else if (this.page() === 'joinRequests') {
      ChatJoinRequestsPanel({ locale: this.locale, writable: this.data!.joinWritable && !this.busy,
        load: (): Promise<ChatJoinRequestPage> => this.source!.joinRequests(),
        decide: (id: string, decision: ChatJoinDecision): Promise<void> => this.decideJoinRequest(id, decision) })
    }
  }

  @Builder
  private sheetBody() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.error !== '') { UiInlineError({ message: this.error }) }
      if (this.data) {
        if (this.pages.length > 0) { this.subPage() } else { this.home() }
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP, top: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
  }

  build() {
    Column() {
      UiPaneSheet({ heading: this.heading(), keyboardInset: this.keyboardInset, focusedInputId: this.focusedInputId,
        initiallyExpanded: true, edgeFade: true, contentDepth: this.pages.length,
        onRequestClose: (): void => { void this.requestClose(); }, onHeaderClose: (): void => { void this.requestClose(true); },
        headerLeading: (): void => this.headerLeading(), headerAction: (): void => this.headerAction(),
        content: (): void => this.sheetBody() })
    }.width('100%').height('100%').padding({ bottom: this.keyboardInset })
  }
}
