import { harmonyV12String } from '../../core/HarmonyStrings';
import { attachmentSizeLabel } from '../../core/attachments/ComposerFileCandidate';
import { groupImageRatio } from '../../core/chat/ChatTimelinePresentation';
import { ChatHostAttachment, ChatHostThumbnailQueue, ChatHostMediaOpen, chatHostMediaStrings } from '../../core/chat/ChatHostMedia';
import { chatStrings } from '../../core/chat/ChatStrings';
import { UiActionButton, UiIconButton } from '../common/UiActions';
import { UI_FONT_CAPTION, UI_FONT_SECONDARY, UI_RADIUS_CONTENT, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from '../UiKit';

/** Ready and unavailable attachments keep their original position within the bubble. */
@Component
export struct ChatHostAttachmentRow {
  @Prop @Watch('changed') attachment: ChatHostAttachment = { id: '', name: '', category: 'file', mimeType: '', size: 0, reference: '', state: '', annotated: false };
  @Prop singleImage: boolean = false;
  @State private ratio: number = 1;
  @Prop tile: number = 0;
  @Prop deviceId: string = '';
  @Prop locale: string = 'zh-CN';
  @Prop @Watch('foregroundChanged') foreground: boolean = true;
  queue: ChatHostThumbnailQueue | null = null;
  onOpen: ChatHostMediaOpen = (_device: string, _reference: string, _name: string, _mime: string): void => {};
  @State private url: string = '';
  @State private loading: boolean = false;
  @State private failed: boolean = false;
  private alive: boolean = false;
  private visible: boolean = false;
  private generation: number = 0;
  aboutToAppear(): void { this.alive = true; this.ratio = this.knownRatio(); }
  aboutToDisappear(): void { this.alive = false; this.generation++; this.url = ''; }
  private knownRatio(): number { return this.queue?.ratios.get(this.attachment.reference) ?? 1; }
  private changed(): void { this.ratio = this.knownRatio(); this.generation++; this.url = ''; this.failed = false; this.loading = false; this.load(); }
  private foregroundChanged(): void {
    if (!this.foreground) { this.generation++; this.loading = false; this.url = ''; this.failed = false; }
    else this.load();
  }
  private async load(retry: boolean = false): Promise<void> {
    const attachment = this.attachment, queue = this.queue;
    if (!this.alive || !this.visible || !this.foreground || !queue || this.loading || this.url || this.failed
      || attachment.category !== 'image' || !attachment.reference || attachment.state) return;
    const generation = ++this.generation;
    const wanted = (): boolean => this.alive && this.visible && this.foreground && generation === this.generation;
    this.loading = true;
    try {
      const url = retry ? await queue.retry(this.deviceId, attachment.reference, true, wanted)
        : await queue.request(this.deviceId, attachment.reference, true, wanted);
      if (wanted()) { this.url = url; this.failed = false; }
    } catch (_) { if (wanted()) this.failed = true; }
    finally { if (wanted()) this.loading = false; }
  }
  private name(): string { return this.attachment.name || chatHostMediaStrings(this.locale).attachment; }
  private status(): string {
    const copy = chatHostMediaStrings(this.locale);
    if (this.attachment.state === 'loading' || this.loading) return copy.loading;
    if (this.attachment.state || this.failed) return copy.unavailable;
    if (!this.attachment.reference) return copy.onComputer;
    return copy.open;
  }
  build() {
    Column({ space: UI_SPACE_TIGHT }) {
      if (this.tile) {
        Button({ type: ButtonType.Normal }) {
          if (this.url) {
            Image(this.url).width('100%').height('100%').objectFit(this.singleImage ? ImageFit.Contain : ImageFit.Cover)
              .onComplete(event => {
                if (!event || !this.singleImage) return;
                this.ratio = groupImageRatio(event.width, event.height);
                this.queue?.ratios.set(this.attachment.reference, this.ratio);
              })
              .onError((): void => { this.url = ''; this.failed = true; })
          } else {
            SymbolGlyph($r('sys.symbol.picture')).fontSize(UI_FONT_SECONDARY).fontColor([$r('app.color.text_secondary')])
          }
        }.width(this.singleImage ? this.tile * Math.min(1, this.ratio) : this.tile)
          .aspectRatio(this.singleImage ? this.ratio : 1).borderRadius(UI_RADIUS_CONTENT).clip(true)
          .backgroundColor($r('app.color.bg_chip')).accessibilityText(this.name())
          .enabled(this.foreground && !this.attachment.state && !!this.attachment.reference)
          .onClick((): void => this.onOpen(this.deviceId, this.attachment.reference, this.name(), this.attachment.mimeType))
          .onVisibleAreaChange([0, 0.1, 1], (_visible: boolean, ratio: number): void => this.visibilityChanged(ratio))
      } else {
      Button({ type: ButtonType.Normal }) {
        Column({ space: UI_SPACE_TIGHT }) {
          if (this.url && this.attachment.category === 'image') {
            Image(this.url).width('100%').height(180).objectFit(ImageFit.Contain)
              .onError((): void => { this.url = ''; this.failed = true; })
          }
          Row({ space: UI_SPACE_INLINE }) {
            SymbolGlyph($r('sys.symbol.doc')).fontSize(UI_FONT_SECONDARY).fontColor([$r('app.color.text_secondary')])
            Text(this.name()).fontSize(UI_FONT_SECONDARY).maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor($r('app.color.text_primary')).layoutWeight(1)
          }.width('100%')
          Text(this.attachment.size > 0 ? attachmentSizeLabel(this.attachment.size) + ' · ' + this.status() : this.status()).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
        }.padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE }).width('100%').alignItems(HorizontalAlign.Start)
      }.width('100%').constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).borderRadius(UI_RADIUS_CONTENT)
        .backgroundColor($r('app.color.bg_page')).border({ width: 1, color: $r('app.color.border') })
        .enabled(this.foreground && !this.attachment.state && !!this.attachment.reference)
        .onClick((): void => {
          const mime = this.attachment.mimeType || (this.attachment.category === 'image' ? 'image/*' : '');
          this.onOpen(this.deviceId, this.attachment.reference, this.name(), mime);
        })
        .onVisibleAreaChange([0, 0.1, 1], (_visible: boolean, ratio: number): void => this.visibilityChanged(ratio))
      if (!this.attachment.state && this.attachment.reference) {
        UiIconButton({ glyph: $r('sys.symbol.arrow_down_to_line'), label: harmonyV12String(this.getUIContext().getHostContext(), 'v171_saveToPhone'), actionEnabled: this.foreground,
          onAction: (): void => this.onOpen(this.deviceId, this.attachment.reference, this.name(), this.attachment.mimeType, true) })
      }
      if (this.failed && this.attachment.category === 'image' && !this.attachment.state && this.attachment.reference) {
        UiActionButton({ label: chatStrings(this.locale).retry, compact: true, actionEnabled: this.foreground && !this.loading,
          onAction: (): void => { this.failed = false; this.load(true); } })
      }
      }
    }.width(this.tile ? this.tile * (this.singleImage ? Math.min(1, this.ratio) : 1) : '100%').alignItems(HorizontalAlign.Start)
  }

  private visibilityChanged(ratio: number): void {
    const next = ratio > 0;
    if (next === this.visible) return;
    this.visible = next;
    if (next) { this.failed = false; void this.load(); }
    else { this.generation++; this.loading = false; this.url = ''; }
  }
}
