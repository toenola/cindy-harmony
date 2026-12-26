import { ModelSourceTile } from '../../core/model-routing/ModelSourceRail';
import { ModelQuotaPresentation } from '../../core/messages/ModelQuotaPool';
import { UI_CLICK_EFFECT, UI_ICON_SIZE_COMPACT, UI_RADIUS_CONTENT, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  uiFontSize } from '../UiKit';
import { RemoteSourceSignal, remoteSignalLeft, remoteSignalTop } from './RemoteSourceSignal';
import { MODEL_QUOTA_TILE_BAR_HEIGHT, MODEL_QUOTA_TILE_BAR_WIDTH, ModelQuotaBar } from './ModelQuotaBar';

const SOURCE_TILE = 44;
const SOURCE_FILL = 40;
const DEVICE_NAME_MAX_WIDTH = 88;

@Component
export struct ModelSourceRail {
  @Prop tiles: ModelSourceTile[] = [];
  @Prop selectedKey: string = '';
  @Prop railLabel: string = '';
  @Prop railEnabled: boolean = true;
  onSelect: (key: string) => void = (_key: string): void => {};
  quotaFor: (tile: ModelSourceTile) => ModelQuotaPresentation = (_tile: ModelSourceTile): ModelQuotaPresentation =>
    new ModelQuotaPresentation();
  private scroller: Scroller = new Scroller();

  private tileInk(tile: ModelSourceTile): ResourceColor {
    return tile.key === this.selectedKey ? $r('app.color.chat_cta_text') : $r('app.color.text_secondary');
  }

  private revealSelected(): void {
    const index = this.tiles.findIndex((tile: ModelSourceTile): boolean => tile.key === this.selectedKey);
    if (index <= 0) return;
    this.scroller.scrollTo({ xOffset: Math.max(0, (index - 1) * SOURCE_TILE), yOffset: 0, animation: false });
  }

  @Builder
  tileGlyph(tile: ModelSourceTile) {
    if (tile.kind === 'all') {
      SymbolGlyph($r('sys.symbol.square_grid_2x2')).fontSize(uiFontSize(18)).fontColor([this.tileInk(tile)])
    } else if (tile.kind === 'favorites') {
      SymbolGlyph(tile.key === this.selectedKey ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
        .fontSize(uiFontSize(18)).fontColor([this.tileInk(tile)])
    } else if (tile.kind === 'smart') {
      SymbolGlyph($r('sys.symbol.wand_and_stars')).fontSize(uiFontSize(18)).fontColor([this.tileInk(tile)])
    } else if (tile.iconUrl) {
      Image(tile.iconUrl).width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT).objectFit(ImageFit.Contain)
    } else if (tile.mark === 'openai' || tile.mark === 'claude' || tile.mark === 'gemini') {
      Image(tile.mark === 'openai' ? $r('app.media.usage_provider_openai')
        : tile.mark === 'claude' ? $r('app.media.usage_provider_anthropic') : $r('app.media.usage_provider_gemini'))
        .width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT).objectFit(ImageFit.Contain)
        .fillColor(this.tileInk(tile))
    } else {
      Text(tile.initials || '•').fontSize(uiFontSize(15)).fontWeight(FontWeight.Medium).fontColor(this.tileInk(tile))
    }
  }

  build() {
    Scroll(this.scroller) {
      Row({ space: 2 }) {
        ForEach(this.tiles, (tile: ModelSourceTile) => {
          if (tile.startsComputer) {
            Divider().vertical(true).height(20).color($r('app.color.border'))
              .margin({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
            Text(tile.deviceName)
              .fontSize(uiFontSize(10))
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: DEVICE_NAME_MAX_WIDTH })
              .padding({ right: UI_SPACE_TIGHT })
          }
          Button() {
            Stack({ alignContent: Alignment.Center }) {
              this.tileGlyph(tile)
              if (tile.remote) {
                RemoteSourceSignal({ glyph: UI_ICON_SIZE_COMPACT, inverse: tile.key === this.selectedKey })
                  .position({ x: remoteSignalLeft((SOURCE_FILL - UI_ICON_SIZE_COMPACT) / 2, UI_ICON_SIZE_COMPACT),
                    y: remoteSignalTop((SOURCE_FILL - UI_ICON_SIZE_COMPACT) / 2, UI_ICON_SIZE_COMPACT) })
              }
              if (tile.kind === 'provider' && this.quotaFor(tile).state === 'ready') {
                ModelQuotaBar({ quota: this.quotaFor(tile), barWidth: MODEL_QUOTA_TILE_BAR_WIDTH,
                  barHeight: MODEL_QUOTA_TILE_BAR_HEIGHT, stripes: false, showEnjoy: false })
                  .position({ x: (SOURCE_FILL - MODEL_QUOTA_TILE_BAR_WIDTH) / 2, y: SOURCE_FILL - UI_SPACE_TIGHT - MODEL_QUOTA_TILE_BAR_HEIGHT })
              }
            }
            .width(SOURCE_FILL)
            .height(SOURCE_FILL)
            .borderRadius(UI_RADIUS_CONTENT)
            .backgroundColor(tile.key === this.selectedKey ? $r('app.color.chat_cta') : Color.Transparent)
          }
          .type(ButtonType.Normal)
          .width(SOURCE_TILE)
          .height(SOURCE_TILE)
          .backgroundColor(Color.Transparent)
          .clickEffect(UI_CLICK_EFFECT)
          .enabled(this.railEnabled)
          .opacity(tile.available ? 1 : 0.4)
          .accessibilityText(tile.deviceName && tile.remote ? tile.label + ' · ' + tile.deviceName : tile.label)
          .accessibilitySelected(tile.key === this.selectedKey)
          .onClick(() => this.onSelect(tile.key))
        }, (tile: ModelSourceTile) => tile.key + (tile.startsComputer ? ':start' : ''))
      }
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Start)
      .constraintSize({ minWidth: '100%' })
      .padding({ left: UI_SPACE_PAGE - (SOURCE_TILE - SOURCE_FILL) / 2, right: UI_SPACE_PAGE })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .height(SOURCE_TILE)
    .accessibilityText(this.railLabel)
    .onAppear(() => this.revealSelected())
  }
}
