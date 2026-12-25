import { SymbolGlyphModifier } from '@kit.ArkUI';
import { UI_FONT_BODY, UI_SPACE_INLINE, UI_SPACE_PAGE } from '../../UiKit';
import { TeammateAvatar } from '../../TeammateAvatar';
import { UiActionButton, UiActionKind } from '../../common/UiActions';
import { uiMenuOptions } from '../../common/UiOverlay';
import { GROUP_SETTINGS_AVATAR } from '../../common/UiSurfaceTokens';
import { GroupNote, GroupTextField } from './GroupSettingsRows';
import { GroupSettingsMember } from './GroupSettingsModel';

const NAME_LIMIT = 40;
const TOPIC_LIMIT = 250;
const DESCRIPTION_LIMIT = 2000;
const NICKNAME_LIMIT = 40;

@Component
export struct GroupEditPage {
  @Prop name: string = '';
  @Prop topic: string = '';
  @Prop description: string = '';
  @Prop aboutShown: boolean = true;
  @Prop fieldEnabled: boolean = true;
  onName: (value: string) => void = (): void => {};
  onTopic: (value: string) => void = (): void => {};
  onDescription: (value: string) => void = (): void => {};
  onFocusField: (id: string) => void = (): void => {};

  build() {
    Column({ space: UI_SPACE_PAGE }) {
      GroupTextField({ label: $r('app.string.group169_name'), value: this.name, limit: NAME_LIMIT, fieldId: 'group-settings-name',
        fieldEnabled: this.fieldEnabled, onInput: (value: string): void => this.onName(value),
        onFocusField: (id: string): void => this.onFocusField(id) })
      if (this.aboutShown) {
        GroupTextField({ label: $r('app.string.group169_topic'), value: this.topic, limit: TOPIC_LIMIT, fieldId: 'group-settings-topic',
          hint: $r('app.string.group169_topic_hint'), fieldEnabled: this.fieldEnabled,
          onInput: (value: string): void => this.onTopic(value), onFocusField: (id: string): void => this.onFocusField(id) })
        GroupTextField({ label: $r('app.string.group169_description'), value: this.description, limit: DESCRIPTION_LIMIT, multiline: true,
          fieldId: 'group-settings-description', hint: $r('app.string.group169_description_hint'), fieldEnabled: this.fieldEnabled,
          onInput: (value: string): void => this.onDescription(value), onFocusField: (id: string): void => this.onFocusField(id) })
      }
    }.width('100%')
  }
}

@Component
export struct GroupProfilePage {
  @Require @Prop member: GroupSettingsMember;
  @Prop nickname: string = '';
  @Prop avatarEditable: boolean = false;
  @Prop fieldEnabled: boolean = true;
  @State private avatarMenu: boolean = false;
  onNickname: (value: string) => void = (): void => {};
  onAvatar: (reset: boolean) => void = (): void => {};
  onFocusField: (id: string) => void = (): void => {};

  @Builder
  private avatarOptions() {
    Menu() {
      MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.picture')), content: $r('app.string.group169_change_avatar') })
        .onClick((): void => { this.avatarMenu = false; this.onAvatar(false); })
      if (this.member.customAvatar) {
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_counterclockwise')), content: $r('app.string.group169_reset_avatar') })
          .onClick((): void => { this.avatarMenu = false; this.onAvatar(true); })
      }
    }
  }

  build() {
    Column({ space: UI_SPACE_PAGE }) {
      Column({ space: UI_SPACE_INLINE }) {
        TeammateAvatar({ teammate: this.member.avatar, diameter: GROUP_SETTINGS_AVATAR, online: true })
        if (this.avatarEditable) {
          UiActionButton({ label: $r('app.string.group169_change_avatar'), kind: UiActionKind.Primary, compact: true,
            actionEnabled: this.fieldEnabled, onAction: (): void => { this.avatarMenu = true; } })
            .bindMenu(this.avatarMenu, this.avatarOptions(), uiMenuOptions((): void => { this.avatarMenu = false; }, Placement.Bottom))
          GroupNote({ note: this.member.customAvatar ? $r('app.string.group169_avatar_hint') : $r('app.string.group169_avatar_scope_hint') })
        } else {
          Text(this.member.name).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.width('100%').alignItems(HorizontalAlign.Center)
      GroupTextField({ label: $r('app.string.group169_nickname'), value: this.nickname, placeholder: this.member.profileName,
        limit: NICKNAME_LIMIT, fieldId: 'group-settings-nickname', hint: $r('app.string.group169_nickname_hint'),
        fieldEnabled: this.fieldEnabled, onInput: (value: string): void => this.onNickname(value),
        onFocusField: (id: string): void => this.onFocusField(id) })
    }.width('100%')
  }
}
