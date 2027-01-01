import { PermissionEvidence } from '../core/messages/portable/taskPresentation';
import { LengthMetrics } from '@kit.ArkUI';
import { UI_FONT_SECONDARY, UI_FONT_CAPTION, UI_RADIUS_PILL, UI_RADIUS_CONTAINER, UI_RADIUS_CONTROL, uiLineHeight } from './UiKit';
import { UiActionButton, UiActionKind } from './common/UiActions';

@Component
export struct PermissionRequestCard {
  @Require @Prop viewportHeight: number;
  @Require @Prop paneSurface: Resource;
  @Require @Prop @Watch('resetEvidence') requestId: string;
  @Prop toolName: string = '';
  @Prop description: string = '';
  @Prop source: string = '';
  @Prop reviewNotice: string = '';
  @Prop @Watch('resetScroll') warning: string = '';
  @Prop @Watch('resetScroll') error: string = '';
  @Require @Prop evidence: PermissionEvidence;
  @State private detailsOpen: boolean = false;
  @Prop alwaysAvailable: boolean = false;
  @Prop trustLabel: string = '';
  @Prop trustArmed: boolean = false;
  onTrust: () => void = () => {};
  @Prop armed: boolean = false;
  @Prop busy: boolean = false;
  onDeny: () => void = () => {};
  onAlways: () => void = () => {};
  onAllow: () => void = () => {};
  private scroller: Scroller = new Scroller();
  @State private headerHeight: number = 60;
  @State private scopeHeight: number = 0;
  @State private footerHeight: number = 44;
  @State private evidenceHeight: number = 0;

  @State private loadedAvatar: string = '';
  @State private avatarFailed: boolean = false;

  private allowReady(): boolean {
    return !this.busy && (this.evidence.avatar === undefined || (!!this.requestId && this.loadedAvatar === this.requestId));
  }

  private resetEvidence(): void {
    this.loadedAvatar = '';
    this.avatarFailed = false;
    this.detailsOpen = false;
    this.resetScroll();
  }

  private resetScroll(): void {
    if (!this.hasEvidence()) return;
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
  }

  private hasEvidence(): boolean {
    return this.evidence.avatar !== undefined || !!(this.evidence.reason || this.evidence.code || this.source || this.reviewNotice || this.warning || this.error || this.trustLabel || this.longDescription());
  }

  // Keep verbose host explanations available in full without expanding the fixed header.
  private longDescription(): boolean {
    return this.description.length > 80 || this.description.includes('\n');
  }

  private bodyHeight(): number {
    const limit = this.viewportHeight * (this.detailsOpen ? 0.8 : 0.5) - this.headerHeight - this.footerHeight
      - (this.evidence.scope ? this.scopeHeight + 49 : 41);
    return Math.min(this.evidenceHeight, Math.max(72, limit));
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Column({ space: 3 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.lock')).fontSize(UI_FONT_SECONDARY).fontColor([$r('app.color.text_secondary')])
            Text(this.evidence.title).fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary')).layoutWeight(1)
          }.width('100%')
          Text(this.description && !this.longDescription() ? this.description + ' · ' + this.toolName : this.toolName)
            .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).copyOption(CopyOptions.LocalDevice)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.warning) {
          Text($r('app.string.permission_card_risk')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.chat_status_accent'))
        }
        if (this.evidence.details) {
          UiActionButton({ label: this.detailsOpen ? $r('app.string.v171_collapse') : $r('app.string.v171_details'),
            compact: true, onAction: () => { this.detailsOpen = !this.detailsOpen; this.resetScroll(); } })
        }
      }.width('100%').onAreaChange((_old: Area, area: Area) => { this.headerHeight = Math.ceil(Number(area.height)); })
      if (this.hasEvidence()) {
        Scroll(this.scroller) {
          Column({ space: 4 }) {
            if (this.evidence.avatar !== undefined) {
              if (this.avatarFailed || !this.evidence.avatar) {
                UiActionButton({ label: $r('app.string.vh_retry'), actionEnabled: !!this.evidence.avatar,
                  onAction: (): void => { this.avatarFailed = false; } })
              } else {
                ForEach([this.requestId], (id: string) => {
                  Image(this.evidence.avatar).width(112).height(112).borderRadius(UI_RADIUS_PILL).clip(true)
                    .onComplete(() => { if (id === this.requestId) this.loadedAvatar = id; })
                    .onError(() => { if (id === this.requestId) { this.loadedAvatar = ''; this.avatarFailed = true; } })
                }, (id: string): string => id)
              }
            }
            if (this.error) {
              Text(this.error).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.danger'))
            }
            if (this.longDescription()) {
              Text(this.description).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary')).copyOption(CopyOptions.LocalDevice)
            }
            if (this.source) {
              Text(this.source).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).copyOption(CopyOptions.LocalDevice)
            }
            if (this.reviewNotice) {
              Text(this.reviewNotice).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
            }
            if (this.evidence.reason) {
              Text(this.evidence.reason).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).copyOption(CopyOptions.LocalDevice)
            }
            if (this.warning) {
              Text(this.warning).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.chat_status_accent'))
            }
            if (this.trustLabel) {
              Text(this.trustLabel).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary'))
              Text($r('app.string.v151_trust_share_scope')).fontSize(UI_FONT_CAPTION)
                .fontColor($r('app.color.text_secondary'))
            }
            if (this.evidence.code || this.detailsOpen) {
              Text(this.detailsOpen ? this.evidence.details : this.evidence.code).fontFamily('monospace').fontSize(UI_FONT_CAPTION).lineHeight(uiLineHeight(18))
                .fontColor($r('app.color.code_text')).copyOption(CopyOptions.LocalDevice)
                .wordBreak(WordBreak.BREAK_WORD).width('100%')
            }
          }.width('100%').alignItems(HorizontalAlign.Start).padding(8)
            .onAreaChange((_old: Area, area: Area) => { this.evidenceHeight = Math.ceil(Number(area.height)); })
        }.width('100%').height(this.bodyHeight()).align(Alignment.TopStart).scrollBar(BarState.Auto)
          .backgroundColor(this.paneSurface).borderRadius(UI_RADIUS_CONTROL).clip(true)
      }
      if (this.evidence.scope) {
        Scroll() {
          Text(this.evidence.scope).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary'))
            .width('100%').wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
        }.width('100%').constraintSize({ maxHeight: 60 }).align(Alignment.TopStart).scrollBar(BarState.Auto)
          .onAreaChange((_old: Area, area: Area) => { this.scopeHeight = Math.ceil(Number(area.height)); })
          .onDisAppear(() => { this.scopeHeight = 0; })
      }
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End,
        space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(4) } }) {
        UiActionButton({ label: $r('app.string.permission_card_deny'), actionEnabled: !this.busy, onAction: this.onDeny })
        if (this.trustLabel) {
          UiActionButton({ label: this.trustArmed ? $r('app.string.v151_trust_share_confirm')
            : $r('app.string.v151_trust_share_action'), actionEnabled: !this.busy, onAction: this.onTrust })
        }
        if (this.alwaysAvailable) {
          UiActionButton({ label: $r('app.string.permission_card_always'), actionEnabled: !this.busy, onAction: this.onAlways })
        }
        UiActionButton({ label: this.armed ? $r('app.string.permission_card_confirm') : $r('app.string.permission_card_once'), kind: UiActionKind.Primary,
          actionEnabled: this.allowReady(), onAction: this.onAllow })
      }.width('100%').onAreaChange((_old: Area, area: Area) => { this.footerHeight = Math.ceil(Number(area.height)); })
    }.width('100%').alignItems(HorizontalAlign.Start).padding(12)
      .backgroundColor($r('app.color.bg_card')).borderRadius(UI_RADIUS_CONTAINER)
      .border({ width: 0.5, color: $r('app.color.border') })
  }
}
