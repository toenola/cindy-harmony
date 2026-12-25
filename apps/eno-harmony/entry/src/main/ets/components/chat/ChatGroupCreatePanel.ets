import { ChatResourceAdapter, ChatResourceRef } from '../../core/chat/ChatResourceAdapter';
import { ChatActor } from '../../core/chat/ChatModels';
import { chatStrings, chatActionStrings, chatErrorText } from '../../core/chat/ChatStrings';
import { groupAvatarEntry } from '../../core/chat/ChatMemberAvatar';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { GlassListDivider } from '../common/GlassListDivider';
import { uiAccessibleString } from '../common/UiAccessibility';
import { UiActionKind, UiSheetBarButton } from '../common/UiActions';
import { UiListGroup } from '../common/UiList';
import { GROUP_CREATE_MAX_WIDTH, GROUP_SETTINGS_ROW_DIVIDER } from '../common/UiSurfaceTokens';
import { GroupPersonRow } from './settings/GroupSettingsRows';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from '../UiKit';
interface ChatCreateTarget { kind: string; ref?: ChatResourceRef }
interface ChatCreateEffect { kind: string; target?: ChatCreateTarget }
interface ChatCreateReceipt { effects: ChatCreateEffect[] }
/** Uses the selected real host's existing group creation action, as Mobile does. */
@Component
export struct ChatGroupCreatePanel {
  adapter: ChatResourceAdapter | null = null;
  @Prop actors: ChatActor[] = [];
  @Prop companions: TeammateRosterEntry[] = [];
  @Prop keyboardInset: number = 0;
  @Prop locale: string = 'zh-CN';
  onCreated: (groupId: string, deviceId: string) => void = (_group: string, _device: string): void => {};
  onReviewUnknown: () => void = (): void => {};
  @State private name: string = '';
  @State private selected: string[] = [];
  @State private busy: boolean = false;
  @State private unknown: boolean = false;
  @State private error: string = '';
  private mounted: boolean = false;
  aboutToAppear(): void { this.mounted = true; }
  aboutToDisappear(): void { this.mounted = false; }
  private async create(): Promise<void> {
    const adapter = this.adapter; if (!adapter || this.busy || this.unknown || !this.name.trim()) return;
    this.busy = true;
    try {
      const bots = this.actors.filter((a: ChatActor): boolean => this.selected.includes(a.id) && !a.disabled).map((a: ChatActor): string => a.externalId);
      const receipt = await adapter.create(this.name, bots) as ChatCreateReceipt;
      if (!this.mounted || adapter !== this.adapter) return;
      const effect = receipt?.effects?.find((e: ChatCreateEffect): boolean => e.kind === 'navigate' && e.target?.kind === 'resource'
        && e.target.ref?.collectionId === 'bot-groups' && e.target.ref.kind === 'bot-group');
      const groupId = effect?.target?.ref?.id;
      if (!groupId) { this.unknown = true; this.error = 'CREATE_RESULT_UNKNOWN'; return; }
      this.onCreated(groupId, adapter.deviceId);
    } catch (e) {
      if (this.mounted) { this.error = e instanceof Error ? e.message : 'CHAT_UNAVAILABLE'; this.unknown = !/PERMISSION|INVALID|NAME_REQUIRED|MEMBER_LIMIT/.test(this.error); }
    } finally { this.busy = false; }
  }
  private candidates(): ChatActor[] {
    return this.actors.filter((a: ChatActor): boolean => a.kind === 'bot' && !a.disabled && !!a.externalId);
  }

  private avatarFor(actor: ChatActor): TeammateRosterEntry {
    return this.companions.find((entry: TeammateRosterEntry): boolean =>
      entry.id === actor.externalId && entry.deviceId === actor.homeDeviceId)
      ?? groupAvatarEntry(actor.id, actor.name, actor.avatar ?? '');
  }

  private toggle(id: string): void {
    this.selected = this.selected.includes(id) ? this.selected.filter((entry: string): boolean => entry !== id) : this.selected.concat([id]);
  }

  private locked(): boolean { return this.busy || this.unknown; }

  @Builder
  private form() {
    Column({ space: UI_SPACE_PAGE }) {
      UiListGroup({ heading: $r('app.string.group169_name'), outlined: true }) {
        TextInput({ text: this.name, placeholder: $r('app.string.group169_create_name_example') })
          .width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).backgroundColor(Color.Transparent)
          .fontSize(UI_FONT_BODY).placeholderFont({ size: UI_FONT_BODY }).fontColor($r('app.color.text_primary'))
          .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }).enterKeyType(EnterKeyType.Done)
          .accessibilityText(uiAccessibleString(this.getUIContext(), $r('app.string.group169_name')))
          .enabled(!this.locked()).onChange((value: string): void => { this.name = value; })
      }
      if (this.candidates().length > 0) {
        UiListGroup({ heading: $r('app.string.group169_create_members'), outlined: true }) {
          ForEach(this.candidates(), (actor: ChatActor, index: number) => {
            if (index > 0) { GlassListDivider({ start: GROUP_SETTINGS_ROW_DIVIDER }) }
            GroupPersonRow({ label: actor.name, avatar: this.avatarFor(actor), online: actor.homeDeviceId === this.adapter?.deviceId,
              checkedRow: this.selected.includes(actor.id), trailing: this.selected.includes(actor.id) ? 'check' : 'none',
              rowEnabled: !this.locked(), onRowClick: (): void => this.toggle(actor.id) })
          }, (actor: ChatActor, index: number): string => JSON.stringify([index === 0, actor.id, actor.name, this.avatarFor(actor).avatarValue]))
        }
      }
    }.width('100%').constraintSize({ maxWidth: GROUP_CREATE_MAX_WIDTH })
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_PAGE })
  }

  @Builder
  private actionArea() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.error) {
        Text(this.unknown ? chatStrings(this.locale).unknown : chatErrorText(this.locale, this.error)).fontSize(UI_FONT_SECONDARY)
          .fontColor($r('app.color.warn')).width('100%')
      }
      if (this.unknown) {
        UiSheetBarButton({ label: chatStrings(this.locale).refresh, kind: UiActionKind.Primary, onAction: (): void => this.onReviewUnknown() })
      } else {
        UiSheetBarButton({ label: chatActionStrings(this.locale).confirm, kind: UiActionKind.Primary,
          actionEnabled: !this.busy && !!this.name.trim() && this.adapter !== null, onAction: (): void => { this.create(); } })
      }
    }.width('100%').constraintSize({ maxWidth: GROUP_CREATE_MAX_WIDTH })
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_PAGE })
  }

  build() {
    Column() {
      Scroll() {
        Column() { this.form() }.width('100%')
      }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Auto)
      this.actionArea()
    }.width('100%').height('100%').padding({ bottom: this.keyboardInset })
  }
}
