import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_ACTION, UI_FONT_ACTION_SMALL, UI_FONT_CAPTION, UI_FONT_SECONDARY, UI_ICON_SIZE_COMPACT,
  UI_RADIUS_PILL, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { glassTint, GlassMaterial, LocalControl, surfaceSelectionFill } from './UiSurfaceModifiers';
import { FLOATING_GLASS_LEVEL, GlassLevel, SHEET_DISABLED_OPACITY, SHEET_PRIMARY_ACTION_HEIGHT, SURFACE_DISABLED_CONTENT_OPACITY } from './UiSurfaceTokens';
import { uiAccessibleString } from './UiAccessibility';

export enum UiActionKind {
  Primary,
  Secondary,
  Danger,
}

@Component
struct UnavailablePrimaryFace {
  @Require @Prop label: ResourceStr = '';
  @Prop trailingGlyph: Resource | undefined = undefined;
  @Prop fullWidth: boolean = false;
  @Prop faceHeight: number = UI_TOUCH_TARGET_MIN;

  build() {
    Row({ space: UI_SPACE_INLINE }) {
      Text(this.label)
        .fontSize(UI_FONT_ACTION)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_tertiary'))
        .maxLines(1)
        .minFontSize(UI_FONT_CAPTION)
        .maxFontSize(UI_FONT_ACTION)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)
      if (this.trailingGlyph !== undefined) {
        SymbolGlyph(this.trailingGlyph)
          .fontSize(UI_ICON_SIZE_COMPACT)
          .fontColor([$r('app.color.text_tertiary')])
          .accessibilityLevel('no')
      }
    }
    .justifyContent(FlexAlign.Center)
    .constraintSize({ minWidth: this.fullWidth ? '100%' : 0, minHeight: this.faceHeight })
    .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
    .backgroundColor($r('app.color.bg_chip'))
    .borderRadius(UI_RADIUS_PILL)
    .enabled(false)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(uiAccessibleString(this.getUIContext(), this.label))
  }
}

@Extend(Button)
function actionFace(fullWidth: boolean, actionEnabled: boolean) {
  .fontSize(UI_FONT_ACTION)
  .fontWeight(FontWeight.Medium)
  .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
  .constraintSize({ minWidth: fullWidth ? '100%' : 0, minHeight: UI_TOUCH_TARGET_MIN })
  .enabled(actionEnabled)
}

@Component
export struct UiActionButton {
  @Require @Prop label: ResourceStr = '';
  @Prop kind: UiActionKind = UiActionKind.Secondary;
  @Prop actionEnabled: boolean = true;
  @Prop compact: boolean = false;
  @Prop fullWidth: boolean = false;
  onAction: () => void = () => {};

  private compactTint(): Resource {
    if (this.kind === UiActionKind.Danger) return $r('app.color.danger');
    if (this.kind === UiActionKind.Primary && this.actionEnabled) return $r('app.color.accent');
    return $r('app.color.text_secondary');
  }

  build() {
    if (this.compact) {
      Button(this.label)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontSize(UI_FONT_ACTION_SMALL)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.compactTint())
        .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
        .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
        .enabled(this.actionEnabled)
        .onClick(() => this.onAction())
    } else if (this.kind === UiActionKind.Primary && !this.actionEnabled) {
      UnavailablePrimaryFace({ label: this.label, fullWidth: this.fullWidth })
    } else if (this.kind === UiActionKind.Secondary) {
      Button(this.label)
        .buttonStyle(ButtonStyleMode.NORMAL)
        .fontColor($r('app.color.text_primary'))
        .actionFace(this.fullWidth, this.actionEnabled)
        .onClick(() => this.onAction())
    } else {
      Button(this.label)
        .buttonStyle(ButtonStyleMode.EMPHASIZED)
        .role(this.kind === UiActionKind.Danger ? ButtonRole.ERROR : ButtonRole.NORMAL)
        .actionFace(this.fullWidth, this.actionEnabled)
        .onClick(() => this.onAction())
    }
  }
}

@Component
export struct UiSheetPrimaryButton {
  @Require @Prop label: ResourceStr = '';
  @Prop trailingGlyph: Resource | undefined = undefined;
  @Prop actionEnabled: boolean = true;
  onAction: () => void = () => {};

  build() {
    if (!this.actionEnabled) {
      UnavailablePrimaryFace({ label: this.label, trailingGlyph: this.trailingGlyph, fullWidth: true,
        faceHeight: SHEET_PRIMARY_ACTION_HEIGHT })
    } else if (this.trailingGlyph !== undefined) {
      Button({ type: ButtonType.Capsule }) {
        Row({ space: UI_SPACE_INLINE }) {
          Text(this.label)
            .fontSize(UI_FONT_ACTION)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.chat_cta_text'))
          SymbolGlyph(this.trailingGlyph)
            .fontSize(UI_ICON_SIZE_COMPACT)
            .fontColor([$r('app.color.chat_cta_text')])
            .accessibilityLevel('no')
        }
      }
      .width('100%')
      .height(SHEET_PRIMARY_ACTION_HEIGHT)
      .backgroundColor($r('app.color.chat_cta'))
      .onClick(() => this.onAction())
    } else {
      Button(this.label, { type: ButtonType.Capsule })
        .width('100%')
        .height(SHEET_PRIMARY_ACTION_HEIGHT)
        .fontSize(UI_FONT_ACTION)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.chat_cta_text'))
        .backgroundColor($r('app.color.chat_cta'))
        .onClick(() => this.onAction())
    }
  }
}

@Component
export struct UiSheetBarButton {
  @Require @Prop label: ResourceStr = '';
  @Prop kind: UiActionKind = UiActionKind.Secondary;
  @Prop actionEnabled: boolean = true;
  onAction: () => void = () => {};

  private faceFill(): Resource {
    if (this.kind === UiActionKind.Danger) return $r('app.color.danger');
    if (this.kind === UiActionKind.Primary) return $r('app.color.chat_cta');
    return $r('app.color.bg_chip');
  }

  build() {
    if (this.kind === UiActionKind.Primary && !this.actionEnabled) {
      UnavailablePrimaryFace({ label: this.label, fullWidth: true, faceHeight: SHEET_PRIMARY_ACTION_HEIGHT })
    } else {
      Button(this.label, { type: ButtonType.Capsule })
        .width('100%')
        .height(SHEET_PRIMARY_ACTION_HEIGHT)
        .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
        .labelStyle({ maxLines: 1, minFontSize: UI_FONT_CAPTION, maxFontSize: UI_FONT_ACTION,
          overflow: TextOverflow.Ellipsis, font: { size: UI_FONT_ACTION, weight: FontWeight.Medium } })
        .fontColor(this.kind === UiActionKind.Secondary ? $r('app.color.text_primary') : $r('app.color.chat_cta_text'))
        .backgroundColor(this.faceFill())
        .enabled(this.actionEnabled)
        .opacity(this.actionEnabled ? 1 : SHEET_DISABLED_OPACITY)
        .onClick(() => this.onAction())
    }
  }
}

@Component
export struct UiProgressMark {
  @Require @Prop percent: number = -1;

  build() {
    if (this.percent >= 0) {
      Progress({ value: this.percent, total: 100, type: ProgressType.Ring })
        .width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT)
        .color($r('app.color.accent')).backgroundColor($r('app.color.border'))
        .accessibilityLevel('no-hide-descendants')
    } else {
      LoadingProgress()
        .width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT)
        .color($r('app.color.accent'))
        .accessibilityLevel('no-hide-descendants')
    }
  }
}

/** Icon colors are selected by role, never passed as raw colors. */
export type UiIconRole = 'normal' | 'danger' | 'onMedia' | 'accent';

@Component
export struct UiIconButton {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  @Require @Prop label: string = '';
  @Require @Prop glyph: Resource = $r('sys.symbol.plus');
  @Prop actionEnabled: boolean = true;
  @Prop disabledHint?: ResourceStr;
  @Prop iconRole: UiIconRole = 'normal';
  @Prop loading: boolean = false;
  @Prop loadingLabel: ResourceStr = $r('app.string.v140_companion_create_loading');
  @Prop working: boolean = false;
  @Prop percent: number = -1;
  @Prop floating: boolean = false;
  @Prop localGlass: boolean = false;
  @Prop glassUnderlay: GlassLevel | undefined = undefined;
  @Prop floatingSelected: boolean = false;
  @Prop faceText: string = '';
  @State private floatingPressed: boolean = false;
  onAction: () => void = () => {};

  private glassUnderlayTint(): string | undefined {
    return this.glassUnderlay === undefined ? undefined : glassTint(this.glassUnderlay, this.glassColorMode);
  }

  private iconTint(): Resource {
    if ((this.iconRole === 'accent' || this.floatingSelected) && this.actionEnabled) return $r('app.color.accent');
    if (this.iconRole === 'danger') return $r('app.color.danger');
    if (this.iconRole === 'onMedia') return $r('app.color.chat_overlay_text');
    return $r('app.color.text_primary');
  }

  private spokenLabel(): string {
    const reason = uiAccessibleString(this.getUIContext(),
      this.loading ? this.loadingLabel : this.actionEnabled ? undefined : this.disabledHint);
    return reason.length > 0 && reason !== this.label ? this.label + ' · ' + reason : this.label;
  }

  @Builder
  iconFace() {
      if (this.loading) {
        LoadingProgress()
          .width(UI_ICON_SIZE_COMPACT)
          .height(UI_ICON_SIZE_COMPACT)
          .color(this.iconTint())
          .accessibilityLevel('no-hide-descendants')
      } else if (this.working) {
        UiProgressMark({ percent: this.percent })
      } else if (this.faceText.length > 0) {
        Text(this.faceText)
          .fontSize(UI_FONT_SECONDARY)
          .fontColor(this.iconTint())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .accessibilityLevel('no')
      } else {
        SymbolGlyph(this.glyph)
          .fontSize(UI_ICON_SIZE_COMPACT)
          .fontColor([this.iconTint()])
          .accessibilityLevel('no')
      }
  }

  build() {
    Button() {
      if (this.floating) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.floatingSelected) {
            Row().width(40).height(40).borderRadius(20)
              .backgroundColor(surfaceSelectionFill(true))
          }
          if (this.floatingPressed && this.actionEnabled && !this.loading) {
            Row().width(40).height(40).borderRadius(20).backgroundColor($r('sys.color.interactive_click'))
          }
          this.iconFace()
        }
        .width(40).height(40).borderRadius(20)
        .border({ width: '1px', color: $r('app.color.floating_control_rim') })
        .attributeModifier(new GlassMaterial(FLOATING_GLASS_LEVEL, this.glassUnderlayTint()))
        .shadow(ShadowStyle.OUTER_DEFAULT_XS)
        .hitTestBehavior(HitTestMode.None)
      } else if (this.localGlass) {
        Stack({ alignContent: Alignment.Center }) {
          Row().width(40).height(40).attributeModifier(new LocalControl(this.glassUnderlayTint(), true))
          Column() { this.iconFace() }
            .opacity(!this.actionEnabled ? SURFACE_DISABLED_CONTENT_OPACITY : 1)
        }.width(40).height(40).hitTestBehavior(HitTestMode.None)
      } else {
        this.iconFace()
      }
    }
    .hitTestBehavior(this.floating ? HitTestMode.Block : HitTestMode.Default)
    .type(ButtonType.Circle)
    .buttonStyle(ButtonStyleMode.TEXTUAL)
    .width(UI_TOUCH_TARGET_MIN)
    .height(UI_TOUCH_TARGET_MIN)
    .padding(0)
    .enabled(this.actionEnabled && !this.loading)
    .accessibilityLevel('yes')
    .accessibilityText(this.spokenLabel())
    .bindTips(this.spokenLabel())
    .onTouch((event: TouchEvent) => {
      if (!this.floating) return;
      if (event.type === TouchType.Down) this.floatingPressed = true;
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.floatingPressed = false;
    })
    .onClick(() => { if (this.actionEnabled && !this.loading) this.onAction(); })
  }
}
