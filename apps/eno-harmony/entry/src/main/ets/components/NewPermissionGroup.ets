import { AppServices } from '../core/AppServices';
import { permissionKey, readNewPermission } from '../core/settings/NewTaskPermission';
import { SettingsRow, SettingsSection } from './settings/SettingsList';
import { uiToast } from './common/UiOverlay';

@Component
export struct NewPermissionGroup {
  @State private mode: string = 'loading';
  @State private saving: boolean = false;
  private storageKey: string = '';

  aboutToAppear(): void {
    this.storageKey = permissionKey();
    void readNewPermission().then((mode: string): void => { this.mode = mode; });
  }

  private async pick(value: string): Promise<void> {
    if (this.saving || this.mode === 'loading' || value === this.mode || this.storageKey !== permissionKey()) return;
    this.saving = true;
    try {
      const store = AppServices.instance.privateClientStorage;
      if (value) await store.set(this.storageKey, value);
      else await store.remove(this.storageKey);
      this.mode = value;
    } catch {
      uiToast(this.getUIContext(), $r('app.string.v171_perm_saveFailed'));
    } finally { this.saving = false; }
  }

  build() {
    SettingsSection({ heading: $r('app.string.v171_perm_title'), footer: $r('app.string.v171_perm_footer') }) {
      ForEach(['', 'auto', 'bypassPermissions'], (mode: string) => {
        SettingsRow({ label: !mode ? $r('app.string.v171_perm_followLast') : mode === 'auto' ?
          $r('app.string.v160_task_perm_auto') : $r('app.string.v160_task_perm_bypassPermissions'),
          checkedRow: this.mode === mode, rowEnabled: !this.saving && this.mode !== 'loading',
          onRowClick: (): void => { void this.pick(mode); } })
      }, (mode: string): string => 'permission-' + mode)
    }
  }
}
