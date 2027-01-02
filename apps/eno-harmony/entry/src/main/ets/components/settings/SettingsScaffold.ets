import { LengthMetrics, window } from '@kit.ArkUI';
import { BlurStrategy, HdsNavigation, HdsNavigationTitleMode, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { statusBarForeground } from '../../core/SystemBarAppearance';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_TITLE_M, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_SECTION,
  UI_SPACE_TIGHT } from '../UiKit';
import { uiAccessibleString } from '../common/UiAccessibility';
import { UiIconButton } from '../common/UiActions';
import { FLOATING_GLASS_LEVEL, SETTINGS_HEADER_BLUR_END } from '../common/UiSurfaceTokens';

@Component
export struct SettingsScaffold {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private colorMode: number = -1;
  @Require @Prop heading: ResourceStr = '';
  @Prop backHidden: boolean = false;
  @Prop refreshing: boolean = false;
  goBack: () => void = () => {};
  onRefresh?: () => void;
  @BuilderParam trailing: () => void = this.emptySlot;
  @BuilderParam content: () => void = this.emptySlot;
  private readonly scroller: Scroller = new Scroller();

  @Builder
  private emptySlot() {}

  private barStyle(): window.SystemBarStyle {
    return { statusBarContentColor: statusBarForeground(this.colorMode) };
  }

  @Builder
  private header() {
    Row({ space: UI_SPACE_INLINE }) {
      if (!this.backHidden) {
        UiIconButton({ glyph: $r('sys.symbol.chevron_left'),
          label: uiAccessibleString(this.getUIContext(), $r('app.string.acct_remoteDesktop_back')),
          floating: true, glassUnderlay: FLOATING_GLASS_LEVEL, onAction: (): void => this.goBack() })
      }
      Text(this.heading)
        .fontSize(readingFont(UI_FONT_TITLE_M, this.readingSize))
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      this.trailing()
    }
    .width('100%')
    .height('100%')
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
  }

  @Builder
  private body() {
    Scroll(this.scroller) {
      Column({ space: UI_SPACE_GROUP }) {
        this.content()
      }
      .width('100%')
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_SECTION })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Auto)
    .clip(false)
  }

  build() {
    HdsNavigation() {
      if (this.onRefresh !== undefined) {
        Refresh({ refreshing: this.refreshing }) {
          this.body()
        }
        .onRefreshing((): void => this.onRefresh?.())
        .width('100%')
        .height('100%')
        .clip(false)
      } else {
        this.body()
      }
    }
    .titleBar({
      enableComponentSafeArea: true,
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(SETTINGS_HEADER_BLUR_END),
        },
        originalStyle: { backgroundStyle: { backgroundColor: Color.Transparent } },
        scrollEffectStyle: { backgroundStyle: { backgroundColor: $r('app.color.settings_page_surface') } },
        blurStrategy: BlurStrategy.ADAPTIVE,
        thermoCtrl: true,
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE,
        },
      },
      content: {
        title: { mainTitle: '' },
        stackBuilder: (): void => this.header(),
      },
    })
    .hideBackButton(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .systemBarStyle(this.barStyle(), this.barStyle())
    .bindToScrollable([this.scroller])
    .width('100%')
    .height('100%')
    .clip(false)
    .backgroundColor(Color.Transparent)
  }
}
