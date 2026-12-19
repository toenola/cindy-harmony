import { UiListGroup } from '../common/UiList';
import { surfaceSelectionFill } from '../common/UiSurfaceModifiers';
import { SELECTION_OUTLINE_WIDTH } from '../common/UiSurfaceTokens';
import { UI_SPACE_PAGE, UI_RADIUS_CONTENT, UI_TOUCH_TARGET_MIN } from '../UiKit';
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
  @State private expanded: boolean = false;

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

  @Builder
  selectionTint(name: string) {
    Row().width('100%').height('100%').borderRadius(UI_RADIUS_CONTENT)
      .backgroundColor(surfaceSelectionFill(this.current === name)).hitTestBehavior(HitTestMode.None)
  }

  build() {
    if (this.available.length > 1) {
      UiListGroup({ outlined: true, heading: $r('app.string.app_icon_title') }) {
        Row() {
          Text($r('app.string.v160_pr_current')).fontColor($r('app.color.text_primary')).layoutWeight(1)
          Text(this.label(this.current)).fontColor($r('app.color.text_secondary'))
          SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down')).fontSize(16)
        }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE }).constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).onClick(() => { this.expanded = !this.expanded; })
        if (this.expanded) {
          Row() {
            ForEach(this.available, (name: string) => {
              Column({ space: 5 }) {
                Image(appIconResource(name))
                  .width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).borderRadius(UI_RADIUS_CONTENT)
                  .overlay(this.selectionTint(name))
                  .outline({ width: this.current === name ? SELECTION_OUTLINE_WIDTH : 0,
                    color: $r('app.color.accent'), radius: UI_RADIUS_CONTENT })
                Text(this.label(name)).fontSize(13).fontColor(this.current === name ?
                  $r('app.color.accent') : $r('app.color.text_secondary'))
              }.layoutWeight(1).padding({ top: 8, bottom: 8 }).accessibilitySelected(this.current === name)
              .onClick(() => { void this.choose(name); })
            }, (name: string) => name + String(this.current === name))
          }.width('100%').enabled(!this.busy)
        }
      }
    }
  }
}
