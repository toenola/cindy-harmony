import { AppServices } from '../../core/AppServices';
import { HomeGroupRow, GroupAvatarSlot, groupAvatarSlots } from '../../core/chat/HomeGroupRows';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { TeammateAvatar } from '../TeammateAvatar';
import { UI_ICON_SIZE_STANDARD } from '../UiKit';

@Component
export struct BotGroupDuoAvatar {
  @Prop group: HomeGroupRow = new HomeGroupRow();
  @Prop strip: boolean = false;
  private online(): boolean {
    return !this.group.deviceId || AppServices.instance.tasks.deviceList.some(row =>
      row.deviceId === this.group.deviceId && row.online && row.remoteControlEnabled);
  }
  @Prop identities: TeammateRosterEntry[] = [];

  private box(): number { return this.strip ? 36 : 44; }

  private picture(): TeammateRosterEntry {
    const row = new TeammateRosterEntry();
    row.avatarKind = 'image';
    row.avatarValue = this.group.picture;
    row.avatarFallback = Array.from(this.group.title)[0] ?? '';
    return row;
  }

  private member(index: number): TeammateRosterEntry {
    const row = this.group.members[index];
    return this.identities.find((entry: TeammateRosterEntry): boolean => entry.deviceId === this.group.deviceId && entry.id === row.id) ?? row;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.group.picture) {
        TeammateAvatar({ teammate: this.picture(), diameter: this.box(), online: this.online() })
        if (this.group.working && this.online()) { Circle().width(this.box()).height(this.box()).fill(Color.Transparent).stroke($r('app.color.accent')).strokeWidth(2) }
      } else if (!this.group.members.length) {
        Stack() {
          SymbolGlyph($r('sys.symbol.person_2')).fontSize(UI_ICON_SIZE_STANDARD).fontColor([$r('app.color.text_tertiary')])
        }.width(this.box()).height(this.box()).borderRadius(this.box() / 2).backgroundColor($r('app.color.bg_chip'))
      } else {
        ForEach(groupAvatarSlots(this.group.members.length, this.box(), this.strip ? 26 : 30), (slot: GroupAvatarSlot) => {
          Stack() {
            TeammateAvatar({ teammate: this.member(slot.index), diameter: slot.size, online: this.online() })
          }.width(slot.size + slot.ring * 2).height(slot.size + slot.ring * 2)
            .borderRadius((slot.size + slot.ring * 2) / 2)
            .border({ width: slot.index === 0 && this.group.working && this.online() ? 2 : slot.ring,
              color: slot.index === 0 && this.group.working && this.online() ? $r('app.color.accent') : $r('app.color.bg_page') })
            .position({ x: slot.x, y: slot.y })
        }, (slot: GroupAvatarSlot): string => String(slot.index))
      }
    }.width(this.box()).height(this.box()).accessibilityLevel('no-hide-descendants')
  }
}
