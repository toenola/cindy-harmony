import { harmonyV12String } from '../../core/HarmonyStrings';
import { PluginHostView } from '../../core/management/PluginWorkspace';
import { UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_TIGHT } from '../UiKit';
import { UiSegmented } from '../common/UiSegmented';

const TOOLBAR_ROW_MIN_WIDTH = 480;

@Component
export struct PluginComputerToolbar {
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

  private hostOptions(): SelectOption[] {
    const options = this.hosts.map((entry: PluginHostView): SelectOption => ({ value: this.hostOption(entry) }));
    if (this.hosts.length > 1) {
      const all: SelectOption = { value: this.copy('v167_plug_all_computers') };
      options.unshift(all);
    }
    return options;
  }

  private selectedComputer(): number {
    if (!this.host) return 0;
    const index = this.hosts.findIndex((entry: PluginHostView): boolean => entry.device.deviceId === this.host);
    return index < 0 ? 0 : index + (this.hosts.length > 1 ? 1 : 0);
  }

  @Builder
  private hostPicker() {
    Select(this.hostOptions()).selected(this.selectedComputer()).value(this.hostOptions()[this.selectedComputer()]?.value ?? '')
      .accessibilityText(this.copy('v160_plugin_select')).onSelect((index: number) => this.onComputer(index))
  }

  @Builder
  private marketPicker() {
    if (this.marketDevice) {
      if (!this.host && this.hosts.length > 1) {
        Select(this.hosts.map((entry: PluginHostView): SelectOption => ({
          value: this.copy('v167_plug_install_to', this.hostOption(entry))
        }))).selected(this.hosts.findIndex((entry: PluginHostView): boolean => entry.device.deviceId === this.marketDevice))
          .value(this.copy('v167_plug_install_to', this.marketHost()?.device.name ?? ''))
          .accessibilityText(this.copy('v167_plug_install_to', this.marketHost()?.device.name ?? ''))
          .onSelect((index: number) => this.onMarketComputer(index))
      } else {
        Text(this.copy('v167_plug_install_to', this.marketHost()?.device.name ?? ''))
          .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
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
        Text($r('app.string.sys_computer')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          .layoutWeight(1).padding({ left: UI_SPACE_TIGHT })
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
