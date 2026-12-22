import { drawing } from '@kit.ArkGraphics2D';
import { PROJECT_CINDY_MARK_EARRING_PATH } from '../../core/projects/ProjectSymbolPaths';
import { markInkFilter } from '../common/MarkInk';
import { UI_COLOR_MODE_STORAGE_KEY, UI_ICON_SIZE_COMPACT } from '../UiKit';

const DEVICE_GLYPHS: Record<string, Resource> = {
  'cindy': $r('app.media.project_symbol_cindy_mark'),
  'macbook': $r('app.media.device_icon_macbook'),
  'mac-studio': $r('app.media.device_icon_mac_studio'),
  'mac-mini': $r('app.media.device_icon_mac_mini'),
  'imac': $r('app.media.device_icon_imac'),
  'mac-pro': $r('app.media.device_icon_mac_pro'),
  'laptop': $r('app.media.device_icon_laptop'),
  'desktop': $r('app.media.device_icon_desktop'),
  'pc-case': $r('app.media.device_icon_pc_case'),
  'mini-pc': $r('app.media.device_icon_mini_pc'),
  'server': $r('app.media.device_icon_server'),
  'nas': $r('app.media.device_icon_nas'),
  'cloud': $r('app.media.device_icon_cloud'),
  'handheld': $r('app.media.device_icon_handheld'),
  'smartphone': $r('app.media.device_icon_smartphone'),
  'tablet': $r('app.media.device_icon_tablet'),
  'terminal': $r('app.media.device_icon_terminal'),
  'apple': $r('app.media.device_icon_apple'),
  'windows': $r('app.media.device_icon_windows'),
  'linux': $r('app.media.device_icon_linux'),
  'android': $r('app.media.device_icon_android'),
  'ubuntu': $r('app.media.device_icon_ubuntu'),
  'debian': $r('app.media.device_icon_debian'),
  'arch': $r('app.media.device_icon_arch'),
  'fedora': $r('app.media.device_icon_fedora'),
  'nixos': $r('app.media.device_icon_nixos'),
  'alpine': $r('app.media.device_icon_alpine'),
  'raspberry-pi': $r('app.media.device_icon_raspberry_pi'),
  'docker': $r('app.media.device_icon_docker'),
  'home': $r('app.media.device_icon_home'),
  'building': $r('app.media.device_icon_building'),
  'briefcase': $r('app.media.device_icon_briefcase'),
  'globe': $r('app.media.device_icon_globe'),
  'sparkles': $r('app.media.device_icon_sparkles'),
  'rocket': $r('app.media.device_icon_rocket'),
  'wrench': $r('app.media.device_icon_wrench'),
  'shield': $r('app.media.device_icon_shield'),
  'bot': $r('app.media.device_icon_bot'),
  'gamepad': $r('app.media.device_icon_gamepad'),
};

@Component
export struct DeviceGlyph {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private colorMode: number = -1;
  @Prop iconId: string = 'desktop';
  @Prop extent: number = UI_ICON_SIZE_COMPACT;
  @Prop tint: Resource = $r('app.color.text_primary');

  private inkFilter(_colorMode: number): drawing.ColorFilter {
    return markInkFilter(this.getUIContext().getHostContext(), this.tint);
  }

  build() {
    Stack() {
      Image(DEVICE_GLYPHS[this.iconId] ?? DEVICE_GLYPHS['desktop'])
        .width(this.extent).height(this.extent).objectFit(ImageFit.Contain)
        .fillColor(this.tint)
        .colorFilter(this.inkFilter(this.colorMode))
      if (this.iconId === 'cindy') {
        Shape() {
          Path().commands(PROJECT_CINDY_MARK_EARRING_PATH)
        }
        .viewPort({ x: 0, y: 0, width: 24, height: 24 })
        .width(this.extent).height(this.extent)
        .fill($r('app.color.project_symbol_brand_accent')).stroke(Color.Transparent)
      }
    }
    .width(this.extent).height(this.extent)
    .accessibilityLevel('no')
  }
}
