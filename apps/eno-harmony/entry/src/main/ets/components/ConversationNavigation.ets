import { LengthMetrics, window } from '@kit.ArkUI';
import { BlurStrategy, BottomBuilderParams, HdsNavigation, HdsNavigationTitleMode, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { statusBarForeground } from '../core/SystemBarAppearance';
import { UI_COLOR_MODE_STORAGE_KEY, UI_TOUCH_TARGET_MIN, UI_SPACE_TIGHT } from './UiKit';
import { UiIconButton } from './common/UiActions';
import { FLOATING_GLASS_LEVEL, GROUP_HEADER_NOTIFICATION_DOT } from './common/UiSurfaceTokens';
import { OrcaWorkerHalo } from './task/OrcaWorkerHalo';

@Component
export struct ConversationNavigation {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private colorMode: number = -1;
  @Prop navigationSurface: ResourceColor = Color.Transparent;
  @Prop scrollEffect: boolean = false;
  @Prop blurEnd: number = 20;
  scroller: Scroller = new Scroller();
  bottomBuilder: () => BottomBuilderParams | undefined = (): BottomBuilderParams | undefined => undefined;
  @BuilderParam header: () => void;
  @BuilderParam content: () => void;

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
          enableScrollEffect: this.scrollEffect,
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
        stackBuilder: (): void => this.header(),
        bottomBuilder: this.bottomBuilder(),
      },
    })
    .hideBackButton(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .systemBarStyle(this.barStyle(), this.barStyle())
    .bindToScrollable([this.scroller])
    .width('100%').height('100%')
    .backgroundColor(this.navigationSurface)
  }
}

@Component
export struct ConversationHeaderSurface {
  @Prop surface: ResourceColor = $r('app.color.task_detail_surface');
  @Prop tintControls: boolean = false;
  @BuilderParam content: () => void;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.tintControls) {
        Stack() {
          Row().width('100%').height('100%')
            .backgroundColor(this.surface).opacity(0.96)
          Row().width('100%').height('100%')
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: [['#00FFFFFF', 0], ['#FFFFFFFF', 0.20], ['#FFFFFFFF', 0.69], ['#BFFFFFFF', 0.81],
                ['#40FFFFFF', 0.94], ['#00FFFFFF', 1]],
            })
            .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
        }
        .width('100%').height(94)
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
