import { harmonyV12String } from '../../core/HarmonyStrings';
import { PluginHostView } from '../../core/management/PluginWorkspace';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_SECONDARY, UI_SPACE_GROUP } from '../UiKit';
import { UiSegmented } from '../common/UiSegmented';
import { SETTINGS_ROW_INSET } from '../common/UiSurfaceTokens';
import { PluginSelect } from './PluginSelect';

const TOOLBAR_ROW_MIN_WIDTH = 480;

@Component
export struct PluginComputerToolbar {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Prop hosts: PluginHostView[] = [];
  @Prop host: string = '';
  @Prop marketDevice: string = '';
  @Prop market: boolean = false;
  @Prop paneExtent: number = 0;
  @Prop fontScale: number = 1;
  @Prop labels: ResourceStr[] = [];
  onComputer: (index: number) => void = () => {};
  onMarketComputer: (index: number) => void = () => {};
  onTab: (index: number) => void = () => {};

  private copy(name: string, ...args: string[]): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private marketHost(): PluginHostView | undefined {
    return this.hosts.find((entry: PluginHostView): boolean => entry.device.deviceId === this.marketDevice);
  }

  private hostOption(entry: PluginHostView): string {
    return entry.device.name + (entry.online ? '' : ' · ' + this.copy('v167_plug_not_connected'));
  }

  private hostOptions(): string[] {
    const options = this.hosts.map((entry: PluginHostView): string => this.hostOption(entry));
    return this.hosts.length > 1 ? [this.copy('v167_plug_all_computers')].concat(options) : options;
  }

  private selectedComputer(): number {
    if (!this.host) return 0;
    const index = this.hosts.findIndex((entry: PluginHostView): boolean => entry.device.deviceId === this.host);
    return index < 0 ? 0 : index + (this.hosts.length > 1 ? 1 : 0);
  }

  @Builder
  private hostPicker() {
    PluginSelect({ options: this.hostOptions(), selectedIndex: this.selectedComputer(),
      face: this.hostOptions()[this.selectedComputer()] ?? '', spoken: this.copy('v160_plugin_select'),
      onPick: (index: number): void => this.onComputer(index) })
  }

  @Builder
  private marketPicker() {
    if (this.marketDevice) {
      if (!this.host && this.hosts.length > 1) {
        PluginSelect({ options: this.hosts.map((entry: PluginHostView): string => this.copy('v167_plug_install_to', this.hostOption(entry))),
          selectedIndex: this.hosts.findIndex((entry: PluginHostView): boolean => entry.device.deviceId === this.marketDevice),
          face: this.copy('v167_plug_install_to', this.marketHost()?.device.name ?? ''),
          spoken: this.copy('v167_plug_install_to', this.marketHost()?.device.name ?? ''),
          onPick: (index: number): void => this.onMarketComputer(index) })
      } else {
        Text(this.copy('v167_plug_install_to', this.marketHost()?.device.name ?? ''))
          .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
          .padding({ left: SETTINGS_ROW_INSET, right: SETTINGS_ROW_INSET })
      }
    }
  }

  @Builder
  private tabs() {
    UiSegmented({ labels: this.labels, selectedIndex: this.market ? 1 : 0, onSelectionChange: (index: number) => {
      if (index !== (this.market ? 1 : 0)) this.onTab(index);
    } })
  }

  @Builder
  private hostToolbar() {
    if (this.paneExtent >= TOOLBAR_ROW_MIN_WIDTH * this.fontScale) {
      Row({ space: UI_SPACE_GROUP }) {
        Row() { this.tabs() }.layoutWeight(1)
        Row() { this.hostPicker() }.constraintSize({ maxWidth: '40%' })
      }.width('100%')
    } else {
      Row({ space: UI_SPACE_GROUP }) {
        Text($r('app.string.sys_computer')).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
          .layoutWeight(1).padding({ left: SETTINGS_ROW_INSET })
        Row() { this.hostPicker() }.constraintSize({ maxWidth: '70%' })
      }.width('100%')
      Row() { this.tabs() }.width('100%')
    }
  }
  build() {
    Column({ space: UI_SPACE_GROUP }) {
      this.hostToolbar()
      if (this.market) { this.marketPicker() }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
