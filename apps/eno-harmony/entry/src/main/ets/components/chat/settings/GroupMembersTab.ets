import { SymbolGlyphModifier } from '@kit.ArkUI';
import { harmonyV12String } from '../../../core/HarmonyStrings';
import { UI_SPACE_GROUP } from '../../UiKit';
import { uiAccessibleString } from '../../common/UiAccessibility';
import { GlassListDivider } from '../../common/GlassListDivider';
import { UiListGroup } from '../../common/UiList';
import { uiMenuOptions } from '../../common/UiOverlay';
import { GROUP_SETTINGS_ROW_DIVIDER } from '../../common/UiSurfaceTokens';
import { GroupNote, GroupPersonRow, GroupSearchField } from './GroupSettingsRows';
import { GroupSettingsData, GroupSettingsMember, groupAccessLabel, groupMembersInOrder, groupNameMatches, groupRoleLabel } from './GroupSettingsModel';

@Component
export struct GroupMembersTab {
  @Require @Prop data: GroupSettingsData;
  @Prop heading: string = '';
  @Prop busy: boolean = false;
  @State private query: string = '';
  @State private menuMember: string = '';
  onAccess: (member: GroupSettingsMember) => void = (): void => {};
  onRole: (member: GroupSettingsMember) => void = (): void => {};
  onTransfer: (member: GroupSettingsMember) => void = (): void => {};
  onRemove: (member: GroupSettingsMember) => void = (): void => {};

  private shown(): GroupSettingsMember[] {
    return groupMembersInOrder(this.data.members).filter((member: GroupSettingsMember): boolean => groupNameMatches(member.name, this.query));
  }

  private mine(member: GroupSettingsMember): boolean {
    return member.bot && member.own && !member.assistant && this.data.support.ownBots;
  }

  private manageable(member: GroupSettingsMember): boolean {
    return this.data.writable && !member.assistant && !member.self && (this.data.owner || member.role !== 'owner');
  }

  private roleEditable(member: GroupSettingsMember): boolean {
    return this.data.support.roles && this.manageable(member);
  }

  private transferable(member: GroupSettingsMember): boolean {
    return this.data.support.roles && this.data.writable && this.data.owner && !member.bot && member.role !== 'owner';
  }

  private removable(member: GroupSettingsMember): boolean {
    return (this.data.support.removeMember && this.manageable(member)) || (this.data.support.removeOwnBot && this.mine(member));
  }

  private actionable(member: GroupSettingsMember): boolean {
    return !this.data.dissolved && (this.mine(member) || this.roleEditable(member) || this.transferable(member) || this.removable(member));
  }

  private detail(member: GroupSettingsMember): ResourceStr {
    if (member.assistant) return member.paused ? $r('app.string.group169_paused') : $r('app.string.group169_assistant_hint');
    if (!member.bot) return groupRoleLabel(member.role);
    const context = getContext(this);
    const owner = member.ownerName.trim() ? harmonyV12String(context, 'group169_bot_of', member.ownerName.trim())
      : harmonyV12String(context, 'group169_bot_tag');
    return this.data.serverBacked ? owner + ' · ' + uiAccessibleString(this.getUIContext(), groupAccessLabel(member)) : owner;
  }

  private accessHint(member: GroupSettingsMember): string | undefined {
    if (!this.data.serverBacked || !member.bot || member.assistant || member.paused) return undefined;
    const context = getContext(this);
    if (member.access === 'none') {
      return member.own ? harmonyV12String(context, 'group169_access_none_hint', member.name)
        : harmonyV12String(context, 'g2_access_member_none');
    }
    if (member.access === 'chat') {
      return harmonyV12String(context, member.own ? 'g2_access_owned_chat' : 'g2_access_member_chat');
    }
    return member.own ? harmonyV12String(context, 'g2_access_owned_tools', member.name)
      : harmonyV12String(context, 'g2_access_member_tools');
  }

  private choose(member: GroupSettingsMember, action: (member: GroupSettingsMember) => void): void {
    this.menuMember = '';
    if (!this.busy) action(member);
  }

  @Builder
  private memberMenu(member: GroupSettingsMember) {
    Menu() {
      if (this.mine(member)) {
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.checkmark_shield')), content: $r('app.string.group169_access_menu') })
          .onClick((): void => this.choose(member, this.onAccess))
      }
      if (this.roleEditable(member)) {
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier(member.role === 'admin' ? $r('sys.symbol.person_badge_nosign') : $r('sys.symbol.person_badge_star')),
          content: member.role === 'admin' ? $r('app.string.group169_remove_admin') : $r('app.string.group169_make_admin') })
          .onClick((): void => this.choose(member, this.onRole))
      }
      if (this.transferable(member)) {
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.crown')), content: $r('app.string.group169_transfer') })
          .onClick((): void => this.choose(member, this.onTransfer))
      }
      if (this.removable(member)) {
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.minus_circle')), content: $r('app.string.group169_remove') }).contentFontColor($r('app.color.danger'))
          .onClick((): void => this.choose(member, this.onRemove))
      }
    }
  }

  @Builder
  private memberRow(member: GroupSettingsMember) {
    if (this.actionable(member)) {
      GroupPersonRow({ label: member.name, detail: this.detail(member), hint: this.accessHint(member), avatar: member.avatar, online: this.data.online,
        badge: member.external ? $r('app.string.group169_external') : undefined, tag: member.self ? $r('app.string.group169_you') : undefined,
        dimmed: member.paused, trailing: 'more', rowEnabled: !this.busy, onRowClick: (): void => { this.menuMember = member.id; } })
        .bindMenu(this.menuMember === member.id, this.memberMenu(member),
          uiMenuOptions((): void => { if (this.menuMember === member.id) this.menuMember = ''; }, Placement.BottomRight))
    } else {
      GroupPersonRow({ label: member.name, detail: this.detail(member), hint: this.accessHint(member), avatar: member.avatar, online: this.data.online,
        badge: member.external ? $r('app.string.group169_external') : undefined, tag: member.self ? $r('app.string.group169_you') : undefined,
        dimmed: member.paused })
    }
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      GroupSearchField({ value: this.query, label: $r('app.string.group169_search_members'),
        onInput: (value: string): void => { this.query = value; } })
      if (this.shown().length > 0) {
        UiListGroup({ heading: this.heading }) {
          ForEach(this.shown(), (member: GroupSettingsMember, index: number) => {
            if (index > 0) { GlassListDivider({ start: GROUP_SETTINGS_ROW_DIVIDER }) }
            this.memberRow(member)
          }, (member: GroupSettingsMember, index: number): string => [index === 0, member.id, member.name, member.role, member.access,
            member.accessRevision, member.paused, member.ownerName, member.avatar.avatarValue, member.external, member.self, this.actionable(member)].join(':'))
        }
      } else {
        GroupNote({ note: $r('app.string.group169_no_match', this.query.trim()), centered: true })
      }
    }.width('100%')
  }
}
