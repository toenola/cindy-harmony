import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_PAGE } from '../../UiKit';
import { GlassListDivider } from '../../common/GlassListDivider';
import { UiActionKind, UiSheetBarButton } from '../../common/UiActions';
import { UiCard, UiListGroup, UiListRow } from '../../common/UiList';
import { GROUP_SETTINGS_ROW_DIVIDER } from '../../common/UiSurfaceTokens';
import { GroupNote, GroupPersonRow, GroupSearchField } from './GroupSettingsRows';
import { GroupInviteCandidate, GroupSettingsMember, groupNameMatches, groupRoleLabel } from './GroupSettingsModel';

@Component
export struct GroupInviteBotsPage {
  @Prop candidates: GroupInviteCandidate[] = [];
  @Prop hasOwnBots: boolean = false;
  @Prop online: boolean = true;
  @Prop busy: boolean = false;
  @State private query: string = '';
  onInvite: (candidate: GroupInviteCandidate) => void = (): void => {};

  private shown(): GroupInviteCandidate[] {
    return this.candidates.filter((candidate: GroupInviteCandidate): boolean => groupNameMatches(candidate.name, this.query));
  }

  private emptyNote(): Resource {
    if (this.candidates.length > 0) return $r('app.string.group169_no_match', this.query.trim());
    return this.hasOwnBots ? $r('app.string.group169_invite_bots_all_in') : $r('app.string.group169_no_bots');
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      GroupSearchField({ value: this.query, label: $r('app.string.group169_search_bots'),
        onInput: (value: string): void => { this.query = value; } })
      if (this.shown().length > 0) {
        UiCard({ inset: 0 }) {
          ForEach(this.shown(), (candidate: GroupInviteCandidate, index: number) => {
            if (index > 0) { GlassListDivider({ start: GROUP_SETTINGS_ROW_DIVIDER }) }
            GroupPersonRow({ label: candidate.name, avatar: candidate.avatar, online: this.online, trailing: 'add',
              rowEnabled: this.online && !this.busy, onRowClick: (): void => this.onInvite(candidate) })
          }, (candidate: GroupInviteCandidate, index: number): string => [index === 0, candidate.id, candidate.name, candidate.avatar.avatarValue].join(':'))
        }
      } else {
        GroupNote({ note: this.emptyNote(), centered: true })
      }
    }.width('100%')
  }
}

@Component
export struct GroupInviteFriendsPage {
  @Prop link: string = '';
  @Prop publicAddress: boolean = false;
  @Prop busy: boolean = false;
  onCopy: () => void = (): void => {};
  onRevoke: () => void = (): void => {};

  build() {
    Column({ space: UI_SPACE_PAGE }) {
      UiListGroup({ heading: '', headingHidden: true, footer: this.publicAddress ?
        $r('app.string.group169_public_address_hint') : $r('app.string.group169_invite_note') }) {
        Text(this.link).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).width('100%')
          .wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice).padding(UI_SPACE_PAGE)
      }
      UiSheetBarButton({ label: $r('app.string.group169_copy'), kind: UiActionKind.Primary, actionEnabled: !this.busy,
        onAction: (): void => this.onCopy() })
      if (!this.publicAddress) {
        UiListGroup({ heading: '', headingHidden: true, footer: $r('app.string.group169_revoke_invite_note') }) {
          UiListRow({ label: $r('app.string.group169_revoke_invite'), destructive: true, rowEnabled: !this.busy,
            onRowClick: (): void => this.onRevoke() })
        }
      }
    }.width('100%')
  }
}

@Component
export struct GroupTransferLeavePage {
  @Prop candidates: GroupSettingsMember[] = [];
  @Prop selectedId: string = '';
  @Prop online: boolean = true;
  @Prop busy: boolean = false;
  onSelect: (id: string) => void = (): void => {};
  onConfirm: () => void = (): void => {};

  build() {
    Column({ space: UI_SPACE_PAGE }) {
      Text($r('app.string.group169_transfer_leave_note')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        .width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
      UiListGroup({ heading: $r('app.string.group169_transfer_leave_label') }) {
        ForEach(this.candidates, (member: GroupSettingsMember, index: number) => {
          if (index > 0) { GlassListDivider({ start: GROUP_SETTINGS_ROW_DIVIDER }) }
          GroupPersonRow({ label: member.name, detail: groupRoleLabel(member.role), avatar: member.avatar, online: this.online,
            badge: member.external ? $r('app.string.group169_external') : undefined, checkedRow: member.id === this.selectedId,
            trailing: member.id === this.selectedId ? 'check' : 'none', rowEnabled: !this.busy,
            onRowClick: (): void => this.onSelect(member.id) })
        }, (member: GroupSettingsMember, index: number): string => [index === 0, member.id, member.name, member.role].join(':'))
      }
      UiSheetBarButton({ label: $r('app.string.group169_transfer_leave_confirm'), kind: UiActionKind.Danger,
        actionEnabled: this.online && !this.busy && this.selectedId.length > 0, onAction: (): void => this.onConfirm() })
    }.width('100%')
  }
}
