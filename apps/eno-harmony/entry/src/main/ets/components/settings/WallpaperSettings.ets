import { fileUri } from '@kit.CoreFileKit';
import { scenes, Wall, WallpaperStore } from '../../core/settings/WallpaperStore';
import { UI_SPACE_PAGE } from '../UiKit';
import { sceneName, WallEditor } from '../WallpaperLayer';
import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from '../common/UiWindowPaneSheet';
import { ImageChoice, ImageChoiceItem } from './ImageChoice';
import { SettingsCustomRow, SettingsRow, SettingsSection } from './SettingsList';

@Component
export struct WallpaperSettings {
  @StorageProp('wallRevision') @Watch('reload') private revision: number = 0;
  @State private current: Wall = new Wall();
  @State private shown: boolean = false;
  private initialScene: string = '';

  aboutToAppear(): void { this.reload(); }

  private reload(): void {
    this.current = new WallpaperStore(getContext(this)).read('');
  }

  private openEditor(scene: string): void {
    this.initialScene = scene;
    this.shown = true;
  }

  private choices(): ImageChoiceItem[] {
    const items: ImageChoiceItem[] = [{ id: 'none', label: $r('app.string.sys_default') }];
    scenes.forEach((scene: string): void => {
      items.push({ id: scene, label: sceneName(scene), picture: $rawfile('wall/cindy-' + scene + '-tile.jpg') });
    });
    if (this.current.custom) {
      items.push({ id: 'custom', label: $r('app.string.v172_wallpaper_custom'),
        picture: fileUri.getUriFromPath(getContext(this).filesDir + '/' + this.current.custom + (this.current.video ? '.jpg' : '')) });
    }
    return items;
  }

  @Builder
  private panel() {
    WallEditor({ initialScene: this.initialScene, close: (): void => { this.shown = false; } })
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
  }

  @Builder
  private panelOverlay() {
    UiWindowPaneSheet({ heading: $r('app.string.vh_wall'), bodyUnderSystemBar: true, onRequestClose: (): void => { this.shown = false; },
      content: (): void => { this.panel(); } })
  }

  build() {
    Column() {
      SettingsSection({ heading: $r('app.string.vh_wall') }) {
        SettingsCustomRow() {
          ImageChoice({ items: this.choices(), selectedId: this.current.selected, narrowColumns: 3,
            wideColumns: this.current.custom ? scenes.length + 2 : scenes.length + 1,
            onPick: (scene: string): void => this.openEditor(scene) })
        }
        SettingsRow({ label: $r('app.string.vh_custom'), chevron: true, onRowClick: (): void => this.openEditor('album') })
      }
    }
    .width('100%')
    .bindContentCover($$this.shown, this.panelOverlay(), uiWindowPaneSheetOptions((): void => { this.shown = false; }))
  }
}
