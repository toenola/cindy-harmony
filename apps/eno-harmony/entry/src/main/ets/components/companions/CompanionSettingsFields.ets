import { SHEET_GLASS_LEVEL } from '../common/UiSurfaceTokens';
import { ProfileField, ProfileOption, ProfilePortrait, ProfileValues } from '../../core/tasks/CompanionProfile';
import { companionPortraits, pickCompanionAvatar } from '../../core/tasks/CompanionAvatar';
import { readStr } from '../../core/tasks/TaskModels';
import { glassTint, LocalControl } from '../common/UiSurfaceModifiers';
import { UiActionButton } from '../common/UiActions';
import { UI_COLOR_MODE_STORAGE_KEY, uiFontSize } from '../UiKit';

@Component
export struct CompanionSettingsFields {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Prop fields: ProfileField[] = [];
  @Prop values: ProfileValues = {};
  @Prop portraits: ProfilePortrait[] = [];
  @Prop blocked: boolean = false;
  @State private avatarBusy: boolean = false;
  @State private avatarFailed: boolean = false;
  private active: boolean = false;
  onChange: (id: string, value: Object) => void = () => {};

  aboutToAppear(): void { this.active = true; }
  aboutToDisappear(): void { this.active = false; }

  private async upload(): Promise<void> {
    this.avatarBusy = true; this.avatarFailed = false;
    try {
      const bytes = await pickCompanionAvatar((): boolean => this.active && !this.blocked);
      if (bytes && this.active && !this.blocked) this.onChange('avatarImageBase64', bytes);
    } catch (_) { if (this.active) this.avatarFailed = true; }
    finally { if (this.active) this.avatarBusy = false; }
  }

  @Builder
  portrait(uri: string, value: string, fieldId: string) {
    Button({ type: ButtonType.Normal }) {
      Image(uri).width(42).height(42).borderRadius(21)
    }.width(48).height(48).padding(2)
      .backgroundColor(this.values[fieldId] === value ? $r('app.color.accent') : Color.Transparent)
      .enabled(!this.blocked && !this.avatarBusy).onClick(() => this.onChange(fieldId, value))
  }

  @Builder
  avatar() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(companionPortraits(this.getUIContext().getHostContext()), (value: string) => {
        this.portrait('data:image/jpeg;base64,' + value, value, 'avatarImageBase64')
      }, (value: string, index: number) => String(index))
    }
    UiActionButton({ label: $r('app.string.v140_companion_create_upload'), actionEnabled: !this.blocked && !this.avatarBusy,
      onAction: () => { void this.upload(); } })
    if (this.avatarFailed) Text($r('app.string.v140_companion_create_avatar_failed')).fontColor($r('app.color.danger'))
  }

  @Builder
  field(field: ProfileField) {
    Column({ space: 6 }) {
      if (field.kind === 'toggle') {
        Row() {
          Text(field.label).fontSize(uiFontSize(15)).fontColor($r('app.color.text_primary')).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.values[field.id] === true }).enabled(!this.blocked)
            .accessibilityText(field.label).onChange((checked: boolean) => this.onChange(field.id, checked))
        }.width('100%').constraintSize({ minHeight: 44 })
      } else {
        Text(field.label).fontSize(uiFontSize(14)).fontColor($r('app.color.text_secondary'))
        if (field.id === 'avatarImageBase64') {
          this.avatar()
        } else if (field.id === 'portrait' && this.portraits.length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.portraits, (row: ProfilePortrait) => { this.portrait(row.uri, row.value, 'portrait') },
              (row: ProfilePortrait) => JSON.stringify(row))
          }
        } else if (field.kind === 'select') {
          Select(field.options.map((item: ProfileOption): SelectOption => ({ value: item.label })))
            .selected(field.options.findIndex((item: ProfileOption): boolean => item.value === this.values[field.id]))
            .value(field.options.find((item: ProfileOption): boolean => item.value === this.values[field.id])?.label ?? '')
            .enabled(!this.blocked).onSelect((index: number) => this.onChange(field.id, field.options[index].value))
        } else if (field.kind === 'multiline') {
          TextArea({ text: readStr(this.values, field.id) }).constraintSize({ minHeight: 80, maxHeight: 180 }).width('100%')
            .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode))).enabled(!this.blocked).accessibilityText(field.label)
            .onChange((value: string) => this.onChange(field.id, value))
        } else {
          TextInput({ text: readStr(this.values, field.id) }).height(44).width('100%')
            .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode))).enabled(!this.blocked).accessibilityText(field.label)
            .onChange((value: string) => this.onChange(field.id, value))
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 12, right: 12, top: 6, bottom: 6 })
  }

  build() {
    Column() { ForEach(this.fields, (field: ProfileField) => { this.field(field) }, (field: ProfileField) => JSON.stringify(field)) }.width('100%')
  }
}
