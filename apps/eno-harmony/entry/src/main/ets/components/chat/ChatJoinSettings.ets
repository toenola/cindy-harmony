import { ChatJoinPolicy, chatVerificationOptions } from '../../core/chat/ChatJoinControl';
import { ChatJoinSetting } from '../../core/chat/ChatModels';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { UiListGroup, UiListRow } from '../common/UiList';
import { GlassListDivider } from '../common/GlassListDivider';
import { uiConfirm, uiConfirmCopy } from '../common/UiOverlay';
import { UI_SPACE_PAGE } from '../UiKit';
import { GROUP_HINT_LINES, GroupChoice, GroupChoiceRow } from './settings/GroupSettingsRows';

function choiceLabel(choice: string): Resource {
  switch (choice) {
    case 'any': return $r('app.string.v166_join_scope_any');
    case 'org_only': return $r('app.string.v166_join_scope_org');
    case 'external_approval': return $r('app.string.v166_join_verification_external');
    case 'approval_required': return $r('app.string.v166_join_verification_approval');
    case 'closed': return $r('app.string.v166_join_verification_closed');
    case 'managers_only': return $r('app.string.v166_join_invite_managers');
    case 'org_members': return $r('app.string.v166_join_invite_org');
    case 'all_members': return $r('app.string.v166_join_invite_all');
    default: return $r('app.string.v166_join_verification_open');
  }
}

function verificationHint(verification: string): Resource {
  switch (verification) {
    case 'external_approval': return $r('app.string.v166_join_verification_external_hint');
    case 'approval_required': return $r('app.string.v166_join_verification_approval_hint');
    case 'closed': return $r('app.string.v166_join_verification_closed_hint');
    default: return $r('app.string.v166_join_verification_open_hint');
  }
}

function scopeHint(policy: ChatJoinPolicy): Resource {
  if (policy.locks?.joinScope === 'org_only') return $r('app.string.v166_join_org_locked');
  return policy.joinScope === 'org_only' ? $r('app.string.group169_join_scope_org_hint') : $r('app.string.group169_join_scope_any_hint');
}

function memberInviteHint(permission: string): Resource {
  switch (permission) {
    case 'all_members': return $r('app.string.group169_member_invite_all_hint');
    case 'org_members': return $r('app.string.group169_member_invite_org_hint');
    default: return $r('app.string.group169_member_invite_managers_hint');
  }
}

function botInviteHint(permission: string): Resource {
  switch (permission) {
    case 'all_members': return $r('app.string.group169_bot_invite_all_hint');
    case 'org_members': return $r('app.string.group169_bot_invite_org_hint');
    default: return $r('app.string.group169_bot_invite_managers_hint');
  }
}

function choices(values: string[]): GroupChoice[] {
  return values.map((value: string): GroupChoice => ({ id: value, label: choiceLabel(value) }));
}

@Component
export struct ChatJoinSettings {
  @Require @Prop policy: ChatJoinPolicy;
  @Prop busy: boolean = false;
  @Prop writable: boolean = true;
  @State private confirming: boolean = false;
  onOpenRequests: () => void = () => {};
  onUpdate: (input: Record<string, Object>) => void = () => {};
  private active: boolean = false;

  aboutToAppear(): void { this.active = true; }
  aboutToDisappear(): void { this.active = false; }

  private inviteOptions(): string[] {
    return this.policy.organization ? ['managers_only', 'org_members', 'all_members'] : ['managers_only', 'all_members'];
  }

  private async setScope(value: string): Promise<void> {
    if (this.confirming || this.busy || !this.writable || this.policy.locks?.joinScope === 'org_only') return;
    const input: Record<string, Object> = {};
    input['joinScope'] = value;
    if (value === 'org_only') {
      const message: string[] = [];
      const context = getContext(this);
      if (this.policy.joinVerification === 'external_approval') input['joinVerification'] = 'open';
      if (this.policy.externalCount > 0) {
        message.push(harmonyV12String(context, 'v166_join_scope_external_count', String(this.policy.externalCount)));
      }
      if (this.policy.publicAddress) {
        input['disablePublicAddress'] = true;
        message.push(harmonyV12String(context, 'v166_join_scope_disable_public'));
      }
      if (message.length > 0) {
        this.confirming = true;
        try {
          if (!await uiConfirm(this.getUIContext(), uiConfirmCopy($r('app.string.v166_join_scope_confirm_title'),
            message.join('\n\n'), $r('app.string.v166_join_scope_confirm'), $r('app.string.v139_home_cancel')))) return;
        } finally { this.confirming = false; }
      }
    }
    if (this.active && this.writable) this.onUpdate(input);
  }

  private update(setting: ChatJoinSetting, value: string): void {
    const input: Record<string, Object> = {};
    input[setting] = value;
    this.onUpdate(input);
  }

  private editable(): boolean {
    return !this.busy && !this.confirming && this.writable;
  }

  build() {
    UiListGroup({ heading: $r('app.string.v166_join_control') }) {
      UiListRow({ label: $r('app.string.v166_join_requests'), detail: $r('app.string.group169_join_requests_hint'),
        detailLines: GROUP_HINT_LINES, showChevron: true,
        value: this.policy.pendingCount > 0 ? String(this.policy.pendingCount) : undefined,
        rowEnabled: !this.busy && !this.confirming, onRowClick: (): void => { this.onOpenRequests(); } })
      GlassListDivider({ start: UI_SPACE_PAGE })
      if (this.policy.organization) {
        if (this.policy.locks?.joinScope === 'org_only') {
          UiListRow({ label: $r('app.string.v166_join_scope'), detail: scopeHint(this.policy), detailLines: GROUP_HINT_LINES,
            value: choiceLabel(this.policy.joinScope) })
        } else {
          GroupChoiceRow({ label: $r('app.string.v166_join_scope'), detail: scopeHint(this.policy), current: this.policy.joinScope,
            options: choices(['any', 'org_only']), rowEnabled: this.editable(),
            onChoose: (value: string): void => { void this.setScope(value); } })
        }
        GlassListDivider({ start: UI_SPACE_PAGE })
      }
      GroupChoiceRow({ label: $r('app.string.v166_join_verification'), detail: verificationHint(this.policy.joinVerification),
        value: choiceLabel(this.policy.joinVerification), current: this.policy.joinVerification,
        options: choices(chatVerificationOptions(this.policy)), rowEnabled: this.editable(),
        onChoose: (value: string): void => this.update('joinVerification', value) })
      GlassListDivider({ start: UI_SPACE_PAGE })
      GroupChoiceRow({ label: $r('app.string.v166_join_member_permission'), detail: memberInviteHint(this.policy.memberInvitePermission),
        value: choiceLabel(this.policy.memberInvitePermission), current: this.policy.memberInvitePermission,
        options: choices(this.inviteOptions()), rowEnabled: this.editable(),
        onChoose: (value: string): void => this.update('memberInvitePermission', value) })
      GlassListDivider({ start: UI_SPACE_PAGE })
      GroupChoiceRow({ label: $r('app.string.v166_join_bot_permission'), detail: botInviteHint(this.policy.botInvitePermission),
        value: choiceLabel(this.policy.botInvitePermission), current: this.policy.botInvitePermission,
        options: choices(this.inviteOptions()), rowEnabled: this.editable(),
        onChoose: (value: string): void => this.update('botInvitePermission', value) })
    }
  }
}
