import { LengthMetrics, window } from '@kit.ArkUI';
import { BlurStrategy, BottomBuilderParams, HdsNavigation, HdsNavigationTitleMode, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { statusBarForeground } from '../core/SystemBarAppearance';
import { UI_COLOR_MODE_STORAGE_KEY, UI_TOUCH_TARGET_MIN, UI_SPACE_TIGHT } from './UiKit';
import { UiIconButton } from './common/UiActions';
import { CONVERSATION_HEADER_MASK, CONVERSATION_HEADER_MASK_HEIGHT, CONVERSATION_HEADER_MASK_OPACITY,
  CONVERSATION_NAVIGATION_BLUR_END, FLOATING_GLASS_LEVEL, GROUP_HEADER_NOTIFICATION_DOT } from './common/UiSurfaceTokens';
import { OrcaWorkerHalo } from './task/OrcaWorkerHalo';

@Component
export struct ConversationNavigation {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private colorMode: number = -1;
  @Prop embedded: boolean = false;
  @Prop surface: ResourceColor = $r('app.color.task_detail_surface');
  @Prop blurEnd: number = CONVERSATION_NAVIGATION_BLUR_END;
  @Prop showBottom: boolean = false;
  scroller: Scroller = new Scroller();
  questionReadingScroller?: Scroller;
  @BuilderParam bottomContent: () => void = this.emptyBottom;
  @BuilderParam header: () => void;
  onHeaderArea: (area: Area) => void = () => {};
  @BuilderParam content: () => void;

  @Builder
  private emptyBottom() {}

  private bottomBar(): BottomBuilderParams | undefined {
    return this.showBottom ? { builder: (): void => this.bottomContent(), height: UI_TOUCH_TARGET_MIN } : undefined;
  }

  @Builder
  private measuredHeader() {
    Column() { this.header() }
      .width('100%')
      .onAreaChange((_old: Area, area: Area) => this.onHeaderArea(area))
  }

  private barStyle(): window.SystemBarStyle {
    return { statusBarContentColor: statusBarForeground(this.colorMode) };
  }

  build() {
    HdsNavigation() {
      this.content()
    }
    .titleBar({
      enableComponentSafeArea: true,
      style: {
        scrollEffectOpts: {
          enableScrollEffect: !this.embedded,
          scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(this.blurEnd),
        },
        blurStrategy: BlurStrategy.ADAPTIVE,
        thermoCtrl: true,
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE,
        },
      },
      content: {
        title: { mainTitle: '' },
        stackBuilder: (): void => this.measuredHeader(),
        bottomBuilder: this.bottomBar(),
      },
    })
    .hideBackButton(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .systemBarStyle(this.barStyle(), this.barStyle())
    .bindToScrollable(this.questionReadingScroller !== undefined
      ? [this.scroller, this.questionReadingScroller] : [this.scroller])
    .width('100%').height('100%')
    .backgroundColor(this.embedded ? Color.Transparent : this.surface)
  }
}

@Component
export struct ConversationHeaderSurface {
  @Prop surface: ResourceColor = $r('app.color.task_detail_surface');
  @Prop tintControls: boolean = false;
  @Prop maskHeight: number = CONVERSATION_HEADER_MASK_HEIGHT;
  @BuilderParam content: () => void;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.tintControls) {
        Stack() {
          Row().width('100%').height('100%')
            .backgroundColor(this.surface).opacity(CONVERSATION_HEADER_MASK_OPACITY)
          Row().width('100%').height('100%')
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: CONVERSATION_HEADER_MASK,
            })
            .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
        }
        .width('100%').height(this.maskHeight)
        .position({ x: 0, y: 0 })
        .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no-hide-descendants')
      }
      this.content()
    }
    .width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).clip(false)
  }
}

@Component
export struct ConversationHeaderButton {
  @Prop glyph: Resource = $r('sys.symbol.chevron_left');
  @Prop label: string = '';
  @Prop running: boolean = false;
  @Prop selected: boolean = false;
  @Prop actionEnabled: boolean = true;
  @Prop unread: boolean = false;
  onAction: () => void = (): void => {};

  build() {
    Stack() {
      if (this.running) {
        OrcaWorkerHalo()
      }
      UiIconButton({ glyph: this.glyph, label: this.label, actionEnabled: this.actionEnabled, floating: true,
        glassUnderlay: FLOATING_GLASS_LEVEL, floatingSelected: this.selected, onAction: this.onAction })
        .accessibilitySelected(this.selected)
      if (this.unread) {
        Circle().width(GROUP_HEADER_NOTIFICATION_DOT).height(GROUP_HEADER_NOTIFICATION_DOT)
          .fill($r('app.color.accent')).margin(UI_SPACE_TIGHT).align(Alignment.TopEnd).hitTestBehavior(HitTestMode.None)
      }
    }.width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN).flexShrink(0).clip(false)
  }
}
