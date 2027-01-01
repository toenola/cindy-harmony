import { harmonyV12String, localDateLabel } from '../../core/HarmonyStrings';
import { MarketItem, pluginMarketAuthor, pluginMarketIconUri, pluginMarketOrigin, pluginMarketPublisher, PluginDetail,
  PluginTool } from '../../core/management/portable';
import { MarketItemState, marketItemState } from '../../core/management/PluginMarketView';
import { UI_FONT_ACTION, UI_FONT_BODY, UI_FONT_HINT, UI_FONT_SECONDARY, UI_FONT_TITLE_S, UI_RADIUS_PILL, UI_SPACE_GROUP,
  UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { UiFactRow } from '../common/UiFactRow';
import { UiCard, UiListGroup } from '../common/UiList';
import { PluginIcon } from './PluginIcon';

const TOOLS_PREVIEW = 6;
const HERO_ICON_EXTENT = 64;

interface PluginFact {
  label: string;
  value: string;
}

@Component
export struct PluginDetailView {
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

  private shownTools(): PluginTool[] {
    const tools = this.detail?.tools ?? [];
    return this.toolsExpanded ? tools : tools.slice(0, TOOLS_PREVIEW);
  }

  @Builder
  private heading(label: string) {
    Text(label).fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
      .layoutWeight(1).padding({ left: UI_SPACE_TIGHT })
  }

  @Builder
  private note(content: string) {
    Text(content).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
  }

  @Builder
  private hero() {
    UiCard({ outlined: true }) {
      Column({ space: UI_SPACE_GROUP }) {
        Row({ space: UI_SPACE_GROUP }) {
          PluginIcon({ sources: this.icons(), extent: HERO_ICON_EXTENT })
          Column({ space: UI_SPACE_TIGHT }) {
            Text(this.item.name).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            Row({ space: UI_SPACE_INLINE }) {
              if (this.originLabel()) {
                Text(this.originLabel()).fontSize(UI_FONT_HINT).maxLines(1).flexShrink(0)
                  .fontColor(pluginMarketOrigin(this.item) === 'official' ? $r('app.color.accent') : $r('app.color.text_secondary'))
                  .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_PILL)
                  .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: 2, bottom: 2 })
              }
              Text(this.summary()).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
            }.width('100%')
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%')
        if (this.state() === MarketItemState.Install || this.state() === MarketItemState.Update) {
          UiActionButton({ label: this.copy(this.state() === MarketItemState.Update ? 'v160_plugin_update' : 'v160_plugin_install'),
            kind: UiActionKind.Primary, actionEnabled: this.installReady && this.detail !== null && !this.detail.unverified,
            onAction: () => this.onInstall() }).width('100%')
        }
        this.note(this.stateNote())
      }.width('100%')
    }
  }

  @Builder
  private introduction() {
    Row() { this.heading(this.copy('v138_description')) }.width('100%')
    UiCard({ outlined: true }) {
      Column({ space: UI_SPACE_INLINE }) {
        if (this.item.description) {
          Text(this.item.description).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).width('100%')
        }
        if (pluginMarketOrigin(this.item)) { this.note(this.copy('v167_plug_by_' + pluginMarketOrigin(this.item))) }
        if (pluginMarketPublisher(this.item) === 'community') { this.note(this.copy('v167_plug_community')) }
      }.width('100%')
    }
  }

  @Builder
  private tools() {
    Row() {
      this.heading(this.copy('v167_plug_tools') + ' ' + this.detail!.tools.length)
      if (this.detail!.tools.length > TOOLS_PREVIEW) {
        UiActionButton({ label: this.copy(this.toolsExpanded ? 'v167_plug_show_less' : 'v167_plug_show_all'), compact: true,
          onAction: () => { this.toolsExpanded = !this.toolsExpanded; } })
      }
    }.width('100%')
    UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
      ForEach(this.shownTools(), (tool: PluginTool, index: number) => {
        if (index > 0) { Divider().color($r('app.color.border')).margin({ left: UI_SPACE_PAGE }) }
        Column({ space: UI_SPACE_TIGHT }) {
          Text(tool.name).fontSize(UI_FONT_ACTION).fontColor($r('app.color.text_primary')).width('100%')
          if (tool.description) {
            Text(tool.description).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).width('100%')
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.width('100%').accessibilityGroup(true)
        .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
      }, (tool: PluginTool, index: number): string => index + ':' + tool.name)
    }
  }

  build() {
    Column({ space: UI_SPACE_GROUP }) {
      this.hero()
      if (this.reconnect) {
        UiListGroup({ outlined: true, heading: $r('app.string.v171_reconnect_title') }) {
          Column() { this.note(this.copy('v171_reconnect_' + this.reconnect, this.hostName)) }.padding(UI_SPACE_PAGE)
          if (this.reconnect === 'here') {
            UiActionButton({ label: $r('app.string.v160_task_connect'), onAction: this.onConnect })
          }
        }
      }
      if (this.loading && !this.detail) {
        LoadingProgress().width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).alignSelf(ItemAlign.Center)
      } else if (this.loadFailed || (!this.detail && !this.loading)) {
        UiActionButton({ label: $r('app.string.acct_mcpApps_retry'), onAction: () => this.onRetry() })
      }
      if (this.item.description || pluginMarketOrigin(this.item)) { this.introduction() }
      if (this.detail && this.detail.tools.length) { this.tools() }
      if (this.state() === MarketItemState.Install || this.state() === MarketItemState.Update) {
        Row() { this.heading(this.copy('v167_plug_security')) }.width('100%')
        UiCard({ outlined: true }) { this.note(this.copy('v167_plug_security_body')) }
      }
      Row() { this.heading(this.copy('v167_plug_details')) }.width('100%')
      UiListGroup({ heading: '', headingHidden: true, outlined: true }) {
        ForEach(this.facts(), (fact: PluginFact, index: number) => {
          if (index > 0) { Divider().color($r('app.color.border')).margin({ left: UI_SPACE_PAGE }) }
          UiFactRow({ label: fact.label, value: fact.value })
        }, (fact: PluginFact): string => fact.label + fact.value)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
