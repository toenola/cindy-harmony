import { ImageChoice, ImageChoiceItem } from '../settings/ImageChoice';
import { SettingsCustomRow, SettingsSection } from '../settings/SettingsList';
import { IMAGE_CHOICE_ICON_SIZE } from '../common/UiSurfaceTokens';
import { bundleManager } from '@kit.AbilityKit';
import { uiToast } from '../common/UiOverlay';

export const CURRENT_APP_ICON = 'cindyCurrentAppIcon';

export function appIconResource(name: string): Resource {
  return name === 'cat' ? $r('app.media.icon_cat') : name === 'wordmark' ? $r('app.media.icon_wordmark') :
    name === 'mark' ? $r('app.media.icon_mark') : $r('app.media.mobile_app_icon');
}

export async function readAppIcons(): Promise<string[]> {
  const list = await bundleManager.getAlternateIcons();
  const current = list.find((icon: bundleManager.AlternateIconInfo): boolean => icon.enabled)?.iconName ?? '';
  AppStorage.setOrCreate(CURRENT_APP_ICON, current);
  return [''].concat(list.map((icon: bundleManager.AlternateIconInfo): string => icon.iconName));
}

@Component
export struct AppIconChoice {
  @State private available: string[] = [];
  @StorageProp(CURRENT_APP_ICON) private current: string = '';
  @State private busy: boolean = false;

  aboutToAppear(): void { void this.read(); }

  private async read(): Promise<void> {
    try {
      this.available = await readAppIcons();
    } catch (_) { this.available = []; }
  }

  private async choose(name: string): Promise<void> {
    if (this.busy || name === this.current) return;
    this.busy = true;
    try { await bundleManager.setAlternateIcon(name); }
    catch (_) { uiToast(this.getUIContext(), $r('app.string.app_icon_change_failed')); }
    await this.read();
    this.busy = false;
  }

  private label(name: string): Resource {
    return name === 'cat' ? $r('app.string.app_icon_cat') : name === 'wordmark' ? $r('app.string.app_icon_wordmark') :
      name === 'mark' ? $r('app.string.app_icon_mark') : $r('app.string.sys_default');
  }

  private choices(): ImageChoiceItem[] {
    return this.available.map((name: string): ImageChoiceItem =>
      ({ id: name, label: this.label(name), picture: appIconResource(name) }));
  }

  build() {
    if (this.available.length > 1) {
      SettingsSection({ heading: $r('app.string.app_icon_title') }) {
        SettingsCustomRow() {
          ImageChoice({ items: this.choices(), selectedId: this.current, narrowColumns: this.available.length,
            wideColumns: this.available.length, pictureMaxWidth: IMAGE_CHOICE_ICON_SIZE,
            onPick: (name: string): void => { void this.choose(name); } })
        }
      }
    }
  }
}
