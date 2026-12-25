import { UI_SPACE_PAGE } from '../../UiKit';
import { GlassListDivider } from '../../common/GlassListDivider';
import { UiCard, UiListGroup, UiListRow } from '../../common/UiList';
import { GroupPersonRow } from './GroupSettingsRows';
import { GroupSettingsData, GroupSettingsMember } from './GroupSettingsModel';

@Component
export struct GroupCompanionPage {
  @Require @Prop data: GroupSettingsData;
  @Require @Prop member: GroupSettingsMember;
  @Prop busy: boolean = false;
  onAccess: (access: string) => void = (): void => {};
  onRemove: () => void = (): void => {};

  private title(access: string): Resource {
    return access === 'none' ? $r('app.string.group169_access_none_title') :
      access === 'tools' ? $r('app.string.group169_access_tools_title') : $r('app.string.group169_access_chat_title');
  }

  private hint(): Resource {
    if (this.member.access === 'none') return $r('app.string.group169_access_none_hint', this.member.name);
    return this.member.access === 'tools' ? $r('app.string.group169_access_tools_hint', this.member.name) : $r('app.string.group169_access_chat_hint');
  }

  build() {
    Column({ space: UI_SPACE_PAGE }) {
      UiCard({ inset: 0 }) {
        GroupPersonRow({ label: this.member.name, detail: $r('app.string.group169_your_bot'), avatar: this.member.avatar,
          online: this.data.online, dimmed: this.member.paused })
      }
      UiListGroup({ heading: $r('app.string.group169_access_question', this.member.name), footer: this.hint() }) {
        ForEach(['none', 'chat', 'tools'], (access: string, index: number) => {
          if (index > 0) { GlassListDivider({ start: UI_SPACE_PAGE }) }
          UiListRow({ label: this.title(access), checkedRow: this.member.access === access,
            rowEnabled: this.data.support.access && this.data.selfWritable && this.member.accessRevision >= 0 && !this.busy,
            onRowClick: (): void => { if (this.member.access !== access) this.onAccess(access); } })
        }, (access: string): string => access)
      }
      if (this.data.support.removeOwnBot) {
        UiListGroup({ heading: '', headingHidden: true, footer: $r('app.string.group169_remove_own_scope') }) {
          UiListRow({ label: $r('app.string.group169_remove_own'), destructive: true, rowEnabled: !this.busy,
            onRowClick: (): void => this.onRemove() })
        }
      }
    }.width('100%')
  }
}
