import { harmonyV12String, localDateLabel } from '../../core/HarmonyStrings';
import { MarketItem, pluginMarketAuthor, pluginMarketIconUri, pluginMarketOrigin, pluginMarketPublisher, PluginDetail,
  PluginTool } from '../../core/management/portable';
import { MarketItemState, marketItemState } from '../../core/management/PluginMarketView';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_BODY, UI_FONT_HINT, UI_FONT_SECONDARY, UI_FONT_TITLE_S, UI_RADIUS_PILL, UI_SPACE_GROUP,
  UI_SPACE_INLINE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { UiFactRow } from '../common/UiFactRow';
import { SettingsCustomRow, SettingsRow, SettingsSection } from '../settings/SettingsList';
import { PluginIcon } from './PluginIcon';

const TOOLS_PREVIEW = 6;
const HERO_ICON_EXTENT = 64;

interface PluginFact {
  label: string;
  value: string;
}

@Component
export struct PluginDetailView {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Require @Prop item: MarketItem;
  @Prop detail: PluginDetail | null = null;
  @Prop hostName: string = '';
  @Prop loading: boolean = false;
  @Prop loadFailed: boolean = false;
  @Prop installReady: boolean = false;
  @Prop reconnect: string = '';
  onConnect: () => void = () => {};
  onInstall: () => void = () => {};
  onRetry: () => void = () => {};
  @State private toolsExpanded: boolean = false;

  private copy(name: string, ...args: string[]): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private state(): MarketItemState { return marketItemState(this.item); }

  private originLabel(): string {
    const origin = pluginMarketOrigin(this.item);
    return origin ? this.copy('v160_plugin_' + origin) : '';
  }

  private icons(): string[] {
    const uri = pluginMarketIconUri(this.item, 'url') ?? pluginMarketIconUri(this.item, 'thumbnailUrl');
    return uri ? [uri] : [];
  }

  private stateNote(): string {
    switch (this.state()) {
      case MarketItemState.Conflict: return this.copy('v167_plug_conflict');
      case MarketItemState.Unverified: return this.copy('v167_plug_unverified');
      case MarketItemState.Installed: return this.copy('v167_plug_already');
      default: return this.copy('v167_plug_install_to', this.hostName);
    }
  }

  private summary(): string {
    return ['v' + this.item.version.replace(/^v/i, ''), pluginMarketAuthor(this.item) ?? '']
      .filter((part: string): boolean => !!part).join(' · ');
  }

  private facts(): PluginFact[] {
    const facts: PluginFact[] = [
      { label: this.copy('v131_usage_updated'), value: localDateLabel(Date.parse(this.item.publishedAt)) },
      { label: this.copy('v160_plugin_source'), value: this.item.sourceMarketName || this.originLabel() },
      { label: 'Git', value: this.detail?.repository ?? '' },
      { label: this.copy('v167_plug_author'), value: pluginMarketAuthor(this.item) ?? '' },
      { label: this.copy('v167_plug_version'), value: this.item.version },
      { label: this.copy('v167_plug_identifier'), value: this.item.ghostId },
    ];
    return facts.filter((fact: PluginFact): boolean => !!fact.value);
  }

  private toolCount(): number { return this.detail?.tools.length ?? 0; }

  private shownTools(): PluginTool[] {
    const tools = this.detail?.tools ?? [];
    return this.toolsExpanded ? tools : tools.slice(0, TOOLS_PREVIEW);
  }

  @Builder
  private note(content: string) {
    Text(content).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary')).width('100%')
  }

  @Builder
  private hero() {
    SettingsSection() {
      SettingsCustomRow() {
        Column({ space: UI_SPACE_GROUP }) {
          Row({ space: UI_SPACE_GROUP }) {
            PluginIcon({ sources: this.icons(), extent: HERO_ICON_EXTENT })
            Column({ space: UI_SPACE_TIGHT }) {
              Text(this.item.name).fontSize(readingFont(UI_FONT_TITLE_S, this.readingSize)).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
              Row({ space: UI_SPACE_INLINE }) {
                if (this.originLabel()) {
                  Text(this.originLabel()).fontSize(readingFont(UI_FONT_HINT, this.readingSize)).maxLines(1).flexShrink(0)
                    .fontColor(pluginMarketOrigin(this.item) === 'official' ? $r('app.color.accent') : $r('app.color.text_secondary'))
                    .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_PILL)
                    .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: 2, bottom: 2 })
                }
                Text(this.summary()).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
              }.width('100%')
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }.width('100%')
          if (this.state() === MarketItemState.Install || this.state() === MarketItemState.Update) {
            UiActionButton({ label: this.copy(this.state() === MarketItemState.Update ? 'v160_plugin_update' : 'v160_plugin_install'),
              kind: UiActionKind.Primary, fullWidth: true, actionEnabled: this.installReady && this.detail !== null && !this.detail.unverified,
              onAction: () => this.onInstall() })
          }
          this.note(this.stateNote())
        }.width('100%')
      }
    }
  }

  @Builder
  private introduction() {
    SettingsSection({ heading: this.copy('v138_description') }) {
      SettingsCustomRow() {
        Column({ space: UI_SPACE_INLINE }) {
          if (this.item.description) {
            Text(this.item.description).fontSize(readingFont(UI_FONT_BODY, this.readingSize)).fontColor($r('app.color.text_primary')).width('100%')
          }
          if (pluginMarketOrigin(this.item)) { this.note(this.copy('v167_plug_by_' + pluginMarketOrigin(this.item))) }
          if (pluginMarketPublisher(this.item) === 'community') { this.note(this.copy('v167_plug_community')) }
        }.width('100%')
      }
    }
  }

  @Builder
  private tools() {
    SettingsSection({ heading: this.copy('v167_plug_tools') + ' ' + this.toolCount() }) {
      ForEach(this.shownTools(), (tool: PluginTool) => {
        SettingsRow({ label: tool.name, detail: tool.description || undefined })
      }, (tool: PluginTool, index: number): string => index + ':' + tool.name)
      if (this.toolCount() > TOOLS_PREVIEW) {
        SettingsRow({ label: this.copy(this.toolsExpanded ? 'v167_plug_show_less' : 'v167_plug_show_all'),
          onRowClick: (): void => { this.toolsExpanded = !this.toolsExpanded; } })
      }
    }
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      this.hero()
      if (this.reconnect) {
        SettingsSection({ heading: $r('app.string.v171_reconnect_title') }) {
          SettingsCustomRow() {
            Column({ space: UI_SPACE_GROUP }) {
              this.note(this.copy('v171_reconnect_' + this.reconnect, this.hostName))
              if (this.reconnect === 'here') {
                UiActionButton({ label: $r('app.string.v160_task_connect'), onAction: this.onConnect })
              }
            }.width('100%').alignItems(HorizontalAlign.Start)
          }
        }
      }
      if (this.loading && !this.detail) {
        LoadingProgress().width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).alignSelf(ItemAlign.Center)
      } else if (this.loadFailed || (!this.detail && !this.loading)) {
        UiActionButton({ label: $r('app.string.acct_mcpApps_retry'), onAction: () => this.onRetry() })
      }
      if (this.item.description || pluginMarketOrigin(this.item)) { this.introduction() }
      if (this.toolCount()) { this.tools() }
      if (this.state() === MarketItemState.Install || this.state() === MarketItemState.Update) {
        SettingsSection({ heading: this.copy('v167_plug_security') }) {
          SettingsCustomRow() { this.note(this.copy('v167_plug_security_body')) }
        }
      }
      SettingsSection({ heading: this.copy('v167_plug_details') }) {
        ForEach(this.facts(), (fact: PluginFact) => {
          SettingsCustomRow() { UiFactRow({ label: fact.label, value: fact.value }) }
        }, (fact: PluginFact): string => fact.label + fact.value)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
