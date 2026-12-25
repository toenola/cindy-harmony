import { HomeGroupRow, GroupAvatarSlot, groupAvatarSlots } from '../../core/chat/HomeGroupRows';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { TeammateAvatar } from '../TeammateAvatar';
import { UI_ICON_SIZE_STANDARD } from '../UiKit';
import { GROUP_AVATAR_RING } from '../common/UiSurfaceTokens';

@Component
export struct BotGroupDuoAvatar {
  @Prop group: HomeGroupRow = new HomeGroupRow();
  @Prop diameter: number = 44;
  @Prop online: boolean = true;
  @Prop identities: TeammateRosterEntry[] = [];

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

  private ring(slot: GroupAvatarSlot): number {
    return Math.min(slot.ring, GROUP_AVATAR_RING);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.group.picture) {
        TeammateAvatar({ teammate: this.picture(), diameter: this.diameter, online: this.online })
      } else if (!this.group.members.length) {
        Stack() {
          SymbolGlyph($r('sys.symbol.person_2')).fontSize(UI_ICON_SIZE_STANDARD).fontColor([$r('app.color.text_tertiary')])
        }.width(this.diameter).height(this.diameter).borderRadius(this.diameter / 2).backgroundColor($r('app.color.bg_chip'))
      } else {
        ForEach(groupAvatarSlots(this.group.members.length, this.diameter, this.diameter === 44 ? 30 : this.diameter * 26 / 36), (slot: GroupAvatarSlot) => {
          Stack() {
            TeammateAvatar({ teammate: this.member(slot.index), diameter: slot.size + (slot.ring - this.ring(slot)) * 2, online: this.online })
          }.width(slot.size + slot.ring * 2).height(slot.size + slot.ring * 2)
            .borderRadius((slot.size + slot.ring * 2) / 2)
            .border({ width: this.ring(slot), color: $r('app.color.bg_page') })
            .position({ x: slot.x, y: slot.y })
        }, (slot: GroupAvatarSlot): string => String(slot.index))
      }
      if (this.group.working && this.online) {
        Circle().width(this.diameter - 2).height(this.diameter - 2).position({ x: 1, y: 1 })
          .fill(Color.Transparent).stroke($r('app.color.accent')).strokeWidth(2)
      }
    }.width(this.diameter).height(this.diameter).borderRadius(this.diameter / 2)
      .backgroundColor($r('app.color.bg_chip')).accessibilityLevel('no-hide-descendants')
  }
}
