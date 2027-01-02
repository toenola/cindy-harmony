import { harmonyV12String } from '../../core/HarmonyStrings';
import { PluginHostView } from '../../core/management/PluginWorkspace';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_INLINE } from '../UiKit';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { SettingsCustomRow, SettingsSection } from '../settings/SettingsList';

const PHASE: Record<string, string> = { 'unknown': 'v160_plugin_unknown', 'running': 'v160_plugin_running',
  'confirmation': 'v160_plugin_confirmation', 'failed': 'v160_plugin_failed', 'succeeded': 'v160_plugin_success', 'cancelled': 'v160_plugin_cancelled' };

@Component
export struct PluginOperationCards {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Prop hosts: PluginHostView[] = [];
  onConsentShown: (device: string, consent: string) => void = () => {};
  onAction: (device: string, kind: string, id: string) => void = () => {};

  private copy(name: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name);
  }

  @Builder
  private operation(entry: PluginHostView) {
    SettingsSection() {
      SettingsCustomRow() {
        Column({ space: UI_SPACE_GROUP }) {
          Text(entry.device.name + ' · ' + this.copy(PHASE[entry.operation!.outcome] ?? PHASE['running']))
            .fontSize(readingFont(UI_FONT_BODY, this.readingSize)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
          if (entry.operation!.error) {
            Text(this.copy('v160_plugin_host_error') + entry.operation!.error).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
              .fontColor($r('app.color.danger')).width('100%')
          }
          if (entry.operation!.open && entry.operation!.consent) {
            Text(entry.operation!.message).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_primary')).width('100%')
              .onAppear((): void => this.onConsentShown(entry.device.deviceId, entry.operation!.consent))
            Row({ space: UI_SPACE_INLINE }) {
              UiActionButton({ label: $r('app.string.acct_interaction_permission_deny'), fullWidth: true, actionEnabled: entry.operationAvailable,
                onAction: () => { this.onAction(entry.device.deviceId, 'no', entry.operation!.consent); } }).layoutWeight(1)
              UiActionButton({ label: $r('app.string.acct_common_providerShare_manage_reshare_approve'), kind: UiActionKind.Primary, fullWidth: true,
                actionEnabled: entry.operationAvailable,
                onAction: () => { this.onAction(entry.device.deviceId, 'yes', entry.operation!.consent); } }).layoutWeight(1)
            }.width('100%')
          }
          if (entry.operation!.open) {
            Flex({ wrap: FlexWrap.Wrap }) {
              UiActionButton({ label: $r('app.string.acct_status'), compact: true, actionEnabled: entry.operationAvailable,
                onAction: () => { this.onAction(entry.device.deviceId, 'query', ''); } })
              if (entry.operation!.cancel) {
                UiActionButton({ label: $r('app.string.acct_common_settings_providers_llamacpp_cancel'), compact: true,
                  actionEnabled: entry.operationAvailable, onAction: () => { this.onAction(entry.device.deviceId, 'cancel', ''); } })
              }
            }.width('100%')
          }
        }.width('100%')
      }
    }
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      ForEach(this.hosts, (entry: PluginHostView) => {
        this.operation(entry)
      }, (entry: PluginHostView): string => JSON.stringify([entry.device.deviceId, entry.device.name, entry.operation?.outcome,
        entry.operation?.busy, entry.operation?.consent, entry.operation?.cancel, entry.operation?.error, entry.operationAvailable]))
    }.width('100%')
  }
}
