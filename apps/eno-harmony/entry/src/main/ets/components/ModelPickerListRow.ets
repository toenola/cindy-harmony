import { SymbolGlyphModifier } from '@kit.ArkUI';
import { agentHarnessMark } from './BuiltinEngineMark';
import { UI_FONT_CAPTION, UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT, UI_LIST_CLICK_EFFECT,
  UI_SPACE_INLINE, UI_TOUCH_TARGET_MIN, uiScaledMaxWidth } from './UiKit';
import { GEMINI_ENGINE_ICON } from '../core/plugin-engines/PluginEngines';
import { ComposerPillChoice } from '../core/model-routing/ComposerPillChoices';
import { RemoteSourceSignal, remoteSignalLeft, remoteSignalTop } from './model-picker/RemoteSourceSignal';
import { markInkFilter } from './common/MarkInk';
import { uiAccessibleString } from './common/UiAccessibility';

const MODEL_ROW_TITLE_MARK_SPACE = 6;
const MODEL_ROW_HARNESS_MARK = 14;
const MODEL_ROW_LEADING = 28;
const MODEL_ROW_START_PADDING = 12;

@Component
export struct ModelPickerListRow {
  @Prop modelName: string = '';
  @Prop contextUnverified: boolean = false;
  @Prop versionWarning: string = '';
  @Prop providerName: string = '';
  @Prop providerIconUrl: string = '';
  @Prop showConfigure: boolean = true;
  @Prop providerKind: string = '';
  @Prop remote: boolean = false;
  @Prop harness: string = '';
  @Prop effort: string = '';
  @Prop effortChoices: ComposerPillChoice[] = [];
  @Prop effortEnabled: boolean = false;
  @Prop showFavorite: boolean = false;
  @Prop favorite: boolean = false;
  @Prop favoriteEnabled: boolean = false;
  @Prop selected: boolean = false;
  @Prop available: boolean = true;
  onPick: () => void = () => {};
  onConfigure: () => void = () => {};
  onChooseEffort: (choice: ComposerPillChoice) => void = () => {};
  onToggleFavorite: () => void = () => {};

  private effortMenuReady(): boolean {
    return this.effortEnabled && this.available && this.effortChoices.length > 0;
  }

  @Builder
  effortMenu() {
    Menu() {
      if (this.effortChoices.some((choice: ComposerPillChoice): boolean => choice.group === 'effort')) {
        MenuItemGroup({ header: $r('app.string.v143_ui_effort') }) {
          ForEach(this.effortChoices.filter((choice: ComposerPillChoice): boolean => choice.group === 'effort'),
            (choice: ComposerPillChoice) => {
              this.effortMenuItem(choice)
            }, (choice: ComposerPillChoice) => 'effort:' + choice.id + (choice.selected ? ':on' : ''))
        }
      }
      if (this.effortChoices.some((choice: ComposerPillChoice): boolean => choice.group === 'speed')) {
        MenuItemGroup({ header: $r('app.string.v133_speed_label') }) {
          ForEach(this.effortChoices.filter((choice: ComposerPillChoice): boolean => choice.group === 'speed'),
            (choice: ComposerPillChoice) => {
              this.effortMenuItem(choice)
            }, (choice: ComposerPillChoice) => 'speed:' + choice.id + (choice.selected ? ':on' : ''))
        }
      }
    }
  }

  @Builder
  effortMenuItem(choice: ComposerPillChoice) {
    MenuItem({
      content: choice.label, labelInfo: choice.description,
      symbolEndIcon: choice.selected ? new SymbolGlyphModifier($r('sys.symbol.checkmark')) : undefined,
    })
      .onClick(() => this.onChooseEffort(choice))
  }

  @Builder
  providerMark() {
    if (this.providerIconUrl === GEMINI_ENGINE_ICON) {
      Image($r('app.media.usage_provider_gemini')).width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT)
        .objectFit(ImageFit.Contain).fillColor($r('app.color.text_secondary'))
    } else if (this.providerIconUrl) {
      Image(this.providerIconUrl).width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT).objectFit(ImageFit.Contain)
    } else if (this.providerKind === 'openai' || this.providerKind === 'claude') {
      Image(this.providerKind === 'openai' ? $r('app.media.usage_provider_openai')
        : $r('app.media.usage_provider_anthropic'))
        .width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT).objectFit(ImageFit.Contain).fillColor($r('app.color.text_secondary'))
    } else {
      Text(this.providerName.charAt(0).toUpperCase() || '•').width(UI_ICON_SIZE_COMPACT).textAlign(TextAlign.Center)
        .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
    }
  }

  build() {
    Row() {
      Button() {
        Row({ space: UI_SPACE_INLINE }) {
          Stack({ alignContent: Alignment.Start }) {
            this.providerMark()
            if (this.remote) {
              RemoteSourceSignal({ glyph: UI_ICON_SIZE_COMPACT })
                .position({ x: remoteSignalLeft(0, UI_ICON_SIZE_COMPACT), y: remoteSignalTop(0, UI_ICON_SIZE_COMPACT) })
            }
          }.width(MODEL_ROW_LEADING).height(UI_ICON_SIZE_COMPACT).flexShrink(0)
          Column({ space: 2 }) {
            Row({ space: MODEL_ROW_TITLE_MARK_SPACE }) {
              Text(this.modelName).fontSize(UI_FONT_LIST_TITLE).fontColor($r('app.color.text_primary'))
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
              if (agentHarnessMark(this.harness) !== '') {
                Image(agentHarnessMark(this.harness)).width(MODEL_ROW_HARNESS_MARK).height(MODEL_ROW_HARNESS_MARK)
                  .objectFit(ImageFit.Contain).flexShrink(0).accessibilityLevel('no')
                  .colorFilter(markInkFilter(this.getUIContext().getHostContext(), $r('app.color.text_tertiary')))
              }
            }.alignItems(VerticalAlign.Center)
            if (this.versionWarning) {
              Text(this.versionWarning).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
            }
            if (this.contextUnverified) {
              Text($r('app.string.v151_pi_context_unverified')).fontSize(UI_FONT_CAPTION)
                .fontColor($r('app.color.text_secondary'))
            }
          }.flexShrink(1).alignItems(HorizontalAlign.Start)
        }.width('100%').alignItems(VerticalAlign.Center)
      }.type(ButtonType.Normal).layoutWeight(1).constraintSize({ minHeight: 48 })
        .padding({ left: MODEL_ROW_START_PADDING, right: 4, top: 4, bottom: 4 }).backgroundColor(Color.Transparent)
        .clickEffect(UI_LIST_CLICK_EFFECT).enabled(this.available)
        .accessibilityText([this.modelName, this.providerName, this.harness, this.effort, this.versionWarning].filter((part: string): boolean =>
          part.length > 0).join(' · '))
        .accessibilityDescription(uiAccessibleString(this.getUIContext(),
          this.contextUnverified ? $r('app.string.v151_pi_context_unverified') : undefined))
        .accessibilitySelected(this.selected).onClick(() => this.onPick())
      if (this.effort && this.effortMenuReady()) {
        Button() {
          Row({ space: 2 }) {
            Text(this.effort).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: uiScaledMaxWidth(72, 108) })
            SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(11).fontColor([$r('app.color.text_tertiary')])
          }.alignItems(VerticalAlign.Center)
        }.type(ButtonType.Normal).height(UI_TOUCH_TARGET_MIN).constraintSize({ minWidth: UI_TOUCH_TARGET_MIN })
          .padding({ left: 6, right: 6 }).backgroundColor(Color.Transparent).clickEffect(UI_LIST_CLICK_EFFECT)
          .accessibilityText($r('app.string.v143_ui_effort')).accessibilityDescription(this.effort)
          .bindMenu(this.effortMenu())
      } else if (this.effort) {
        Text(this.effort).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: uiScaledMaxWidth(72, 108) }).padding({ left: 6, right: 6 })
      }
      if (this.showFavorite) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.favorite ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
            .fontSize(18).fontColor([this.favorite ? $r('app.color.text_primary') : $r('app.color.text_tertiary')])
            .accessibilityLevel('no')
        }.width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).padding(0).backgroundColor(Color.Transparent)
          .clickEffect(UI_LIST_CLICK_EFFECT).enabled(this.favoriteEnabled)
          .accessibilityText(this.favorite ? $r('app.string.v143_ui_model_unfavorite') : $r('app.string.v143_ui_model_favorite'))
          .accessibilityDescription(this.modelName).accessibilitySelected(this.favorite)
          .onClick(() => this.onToggleFavorite())
      }
      Stack() {
        if (this.selected) {
          SymbolGlyph($r('sys.symbol.checkmark')).fontSize(16).fontColor([$r('app.color.accent')])
        }
      }.width(20).height(20).accessibilityLevel('no')
      if (this.showConfigure) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.ellipsis_circle')).fontSize(UI_ICON_SIZE_COMPACT)
            .fontColor([$r('app.color.text_secondary')]).accessibilityLevel('no')
        }.width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).padding(0).backgroundColor(Color.Transparent)
          .clickEffect(UI_LIST_CLICK_EFFECT)
          .accessibilityText($r('app.string.v143_ui_model_menu')).accessibilityDescription(this.modelName)
          .onClick(() => this.onConfigure())
      }
    }.width('100%').padding({ right: 4 }).alignItems(VerticalAlign.Center)
  }
}
