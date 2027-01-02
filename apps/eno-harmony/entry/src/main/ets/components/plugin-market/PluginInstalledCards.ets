import { SymbolGlyphModifier } from '@kit.ArkUI';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { InstalledPluginFace } from '../../core/management/PluginDisplayCache';
import { pluginGrid } from '../../core/management/PluginMarketView';
import { PluginHostView } from '../../core/management/PluginWorkspace';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_PAGE } from '../UiKit';
import { uiMenuOptions } from '../common/UiOverlay';
import { PluginCard, PluginCardFace } from './PluginCard';

class InstalledEntry {
  row: InstalledPluginFace;
  host: PluginHostView;

  constructor(row: InstalledPluginFace, host: PluginHostView) {
    this.row = row;
    this.host = host;
  }

  key(): string { return JSON.stringify([this.host.device.deviceId, this.row.id]); }
}

@Component
export struct PluginInstalledCards {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Prop hosts: PluginHostView[] = [];
  @Prop showComputer: boolean = false;
  @Prop paneExtent: number = 0;
  @Prop fontScale: number = 1;
  @Prop showEmpty: boolean = false;
  onAction: (device: string, kind: string, id: string) => void = () => {};
  @State private menuKey: string = '';

  private copy(name: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name);
  }

  private entries(): InstalledEntry[] {
    const result: InstalledEntry[] = [];
    for (const host of this.hosts) {
      for (const row of host.rows ?? []) result.push(new InstalledEntry(row, host));
    }
    return result;
  }

  private latest(entry: InstalledEntry): InstalledEntry {
    const host = this.hosts.find((item: PluginHostView): boolean => item.device.deviceId === entry.host.device.deviceId);
    const row = host?.rows?.find((item: InstalledPluginFace): boolean => item.id === entry.row.id);
    return host && row ? new InstalledEntry(row, host) : entry;
  }

  private face(entry: InstalledEntry): PluginCardFace {
    const row = entry.row;
    const face = new PluginCardFace();
    face.name = row.name;
    face.time = row.version;
    face.intro = row.description || row.author;
    face.icons = row.iconDataUrl ? [row.iconDataUrl] : [];
    face.computer = this.showComputer ? entry.host.device.name : '';
    if (!entry.host.online) {
      const disconnected = this.copy('v167_plug_not_connected');
      face.computer = face.computer ? face.computer + ' · ' + disconnected : disconnected;
    }
    face.attention = row.ui;
    face.status = row.ui ? this.copy('v160_plugin_confirmation') : row.enabled ? '' : this.copy('v167_plug_disabled');
    return face;
  }

  private available(entry: InstalledEntry): boolean { return entry.host.live && !entry.host.operation?.open; }

  private act(entry: InstalledEntry, kind: string): void {
    if (this.available(this.latest(entry))) this.onAction(entry.host.device.deviceId, kind, entry.row.id);
  }

  @Builder
  private pluginMenu(entry: InstalledEntry) {
    Menu() {
      MenuItemGroup() {
        if (this.latest(entry).row.enabled) {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.gearshape')), content: $r('app.string.v160_task_plugin') })
            .enabled(this.available(this.latest(entry))).onClick(() => this.act(entry, 'settings'))
        }
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier(this.latest(entry).row.enabled ? $r('sys.symbol.xmark') : $r('sys.symbol.play')),
          content: this.latest(entry).row.enabled ? $r('app.string.v160_plugin_disable') : $r('app.string.v160_plugin_enable') })
          .enabled(this.available(this.latest(entry))).onClick(() => this.act(entry, this.latest(entry).row.enabled ? 'disable' : 'enable'))
      }
      if (this.latest(entry).row.ui) {
        MenuItemGroup() {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.checkmark')), content: $r('app.string.acct_permit') })
            .enabled(this.available(this.latest(entry))).onClick(() => this.act(entry, 'approve'))
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.clock')), content: $r('app.string.acct_later') })
            .enabled(this.available(this.latest(entry))).onClick(() => this.act(entry, 'defer'))
        }
      }
      if (!this.latest(entry).row.builtin) {
        MenuItemGroup() {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash')), content: $r('app.string.acct_plugins_management_uninstall') })
            .enabled(this.available(this.latest(entry))).contentFontColor($r('app.color.danger')).onClick(() => this.act(entry, 'remove'))
        }
      }
    }
  }

  build() {
    if (this.entries().length) {
      GridRow({ columns: pluginGrid(this.paneExtent, this.fontScale, UI_SPACE_GROUP, UI_SPACE_PAGE).columns, gutter: UI_SPACE_GROUP }) {
        ForEach(this.entries(), (entry: InstalledEntry) => {
          GridCol({ span: 1 }) {
            Column() {
              PluginCard({ face: this.face(this.latest(entry)), menuShown: true,
                roomy: pluginGrid(this.paneExtent, this.fontScale, UI_SPACE_GROUP, UI_SPACE_PAGE).roomy,
                onOpen: () => { this.menuKey = entry.key(); } })
            }.width('100%')
            .bindMenu(this.menuKey === entry.key(), this.pluginMenu(entry), uiMenuOptions(() => { this.menuKey = ''; }, Placement.BottomRight))
          }
        }, (entry: InstalledEntry): string => entry.key())
      }.width('100%')
    } else if (this.showEmpty) {
      Text($r('app.string.acct_session_common_pluginsEmpty')).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
        .width('100%').textAlign(TextAlign.Center).padding({ top: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
    }
  }
}
