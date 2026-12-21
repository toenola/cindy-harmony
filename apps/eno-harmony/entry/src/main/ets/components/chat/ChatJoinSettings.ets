import { ChatJoinPolicy, chatVerificationOptions } from '../../core/chat/ChatJoinControl';
import { ChatJoinSetting } from '../../core/chat/ChatModels';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { UiListGroup, UiListRow } from '../common/UiList';
import { GlassListDivider } from '../common/GlassListDivider';
import { uiConfirm, uiConfirmCopy, uiMenuOptions } from '../common/UiOverlay';
import { UI_SPACE_PAGE } from '../UiKit';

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

@Component
struct ChatJoinChoice {
  @Prop label: Resource = $r('app.string.v166_join_scope');
  @Prop current: string = '';
  @Prop options: string[] = [];
  @Prop busy: boolean = false;
  @State private menuOpen: boolean = false;
  change: (value: string) => void = () => {};

  @Builder
  private menu() {
    Menu() {
      ForEach(this.options, (value: string) => {
        MenuItem({ content: choiceLabel(value) }).selected(this.current === value).selectIcon(true)
          .onClick((): void => {
            this.menuOpen = false;
            if (!this.busy && this.current !== value) this.change(value);
          })
      }, (value: string): string => value)
    }
  }

  build() {
    UiListRow({ label: this.label, value: choiceLabel(this.current), showChevron: !this.busy,
      rowEnabled: !this.busy, onRowClick: (): void => { this.menuOpen = true; } })
      .bindMenu(this.menuOpen, this.menu(), uiMenuOptions((): void => { this.menuOpen = false; }))
  }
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

  private footer(): Resource {
    return this.policy.locks?.joinScope === 'org_only'
      ? $r('app.string.v166_join_org_locked') : verificationHint(this.policy.joinVerification);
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

  build() {
    UiListGroup({ heading: $r('app.string.v166_join_control'), footer: this.footer() }) {
      UiListRow({ label: $r('app.string.v166_join_requests'), showChevron: true,
        value: this.policy.pendingCount > 0 ? String(this.policy.pendingCount) : undefined,
        rowEnabled: !this.busy && !this.confirming, onRowClick: (): void => { this.onOpenRequests(); } })
      GlassListDivider({ start: UI_SPACE_PAGE })
      if (this.policy.organization) {
        if (this.policy.locks?.joinScope === 'org_only') {
          UiListRow({ label: $r('app.string.v166_join_scope'), value: choiceLabel(this.policy.joinScope) })
        } else {
          ChatJoinChoice({ label: $r('app.string.v166_join_scope'), current: this.policy.joinScope,
            options: ['any', 'org_only'], busy: this.busy || this.confirming || !this.writable,
            change: (value: string): void => { void this.setScope(value); } })
        }
        GlassListDivider({ start: UI_SPACE_PAGE })
      }
      ChatJoinChoice({ label: $r('app.string.v166_join_verification'), current: this.policy.joinVerification,
        options: chatVerificationOptions(this.policy), busy: this.busy || this.confirming || !this.writable,
        change: (value: string): void => this.update('joinVerification', value) })
      GlassListDivider({ start: UI_SPACE_PAGE })
      ChatJoinChoice({ label: $r('app.string.v166_join_member_permission'), current: this.policy.memberInvitePermission,
        options: this.inviteOptions(), busy: this.busy || this.confirming || !this.writable,
        change: (value: string): void => this.update('memberInvitePermission', value) })
      GlassListDivider({ start: UI_SPACE_PAGE })
      ChatJoinChoice({ label: $r('app.string.v166_join_bot_permission'), current: this.policy.botInvitePermission,
        options: this.inviteOptions(), busy: this.busy || this.confirming || !this.writable,
        change: (value: string): void => this.update('botInvitePermission', value) })
    }
  }
}
