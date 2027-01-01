import { UI_FONT_CAPTION, UI_FONT_SECONDARY, UI_RADIUS_CONTAINER, UI_SPACE_INLINE, UI_TOUCH_TARGET_MIN } from './UiKit';
import { UiActionButton, UiIconButton } from './common/UiActions';
import { AppServices } from '../core/AppServices';
import { harmonyV12String, localDateLabel } from '../core/HarmonyStrings';
import { RenderMessageItem, restoredQuestionItem } from '../core/messages/MessageRender';
import { uiToast } from './common/UiOverlay';

@Component
export struct RestoredQuestionsBar {
  @Require @Prop device: string;
  @Require @Prop session: string;
  @Require @Prop @Watch('changed') ids: string[];
  @Require @Prop batch: string;
  @Prop @Watch('syncLive') live: boolean = false;
  @Prop busy: boolean = false;
  @Prop viewport: number = 600;
  @BuilderParam body: (row: RenderMessageItem) => void;
  onEdit: (key: string) => void = () => {};
  @State private selected: string = '';
  @State private collapsed: boolean = false;
  @State private loading: boolean = false;
  @State private closing: boolean = false;
  @State private row: RenderMessageItem | undefined = undefined;
  private generation: number = 0;

  private manual: boolean = false;
  private selectedIndex: number = 0;

  private syncLive(): void {
    if (this.manual) return;
    this.collapsed = this.live;
    if (!this.collapsed && this.selected && !this.row && !this.loading) void this.load();
  }

  private toggleBar(): void {
    this.manual = true;
    this.collapsed = !this.collapsed;
    if (!this.collapsed && !this.row && !this.loading) void this.load();
  }

  aboutToAppear(): void {
    this.syncLive();
    this.changed();
  }

  aboutToDisappear(): void { this.generation++; }

  private changed(): void {
    const index = this.ids.indexOf(this.selected);
    if (index >= 0) this.selectedIndex = index;
    else this.select(Math.min(this.selectedIndex, Math.max(0, this.ids.length - 1)));
  }

  private select(index: number): void {
    this.selectedIndex = index;
    this.selected = this.ids[index] ?? '';
    this.loading = false;
    this.row = undefined;
    this.generation++;
    if (this.selected && !this.collapsed) void this.load();
  }

  private async load(): Promise<void> {
    const id = this.selected;
    const app = AppServices.instance;
    const epoch = app.auth.sessionEpoch;
    const generation = ++this.generation;
    const current = (): boolean => generation === this.generation && epoch === app.auth.sessionEpoch && this.ids.includes(id);
    this.loading = true;
    try {
      const message = await app.messages.restoredQuestion(this.device, this.session, id, current);
      if (!current()) return;
      const row = message ? restoredQuestionItem(message) : null;
      if (row === null) {
        app.inputQueue.finishRestored(this.device, this.session, id);
        return;
      }
      this.row = row;
      this.onEdit(row.key);
    } catch (_) {
      if (current()) this.row = undefined;
    } finally {
      if (current()) this.loading = false;
    }
  }

  private async dismiss(): Promise<void> {
    if (this.closing) return;
    this.closing = true;
    try {
      if (!await AppServices.instance.inputQueue.dismissRestored(this.device, this.session, this.batch)) {
        uiToast(this.getUIContext(), this.label('restoredStale'));
      }
    } catch (_) {
      uiToast(this.getUIContext(), this.label('restoredVerifyFailed'));
    } finally {
      this.closing = false;
    }
  }

  private label(name: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), 'v171_' + name);
  }

  private index(): number { return this.ids.indexOf(this.selected); }

  build() {
    Column({ space: 4 }) {
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        Row({ space: 4 }) {
          Circle().width(8).height(8).fill($r('app.color.status_friendly_awaiting'))
          SymbolGlyph(this.collapsed ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_up'))
            .fontSize(UI_FONT_CAPTION).fontColor([$r('app.color.text_secondary')])
          Text(this.label('restoredTitle').replace('{{count}}', String(this.ids.length)))
            .fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).flexShrink(1)
        }.constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).flexGrow(1)
          .accessibilityDescription(this.label(this.collapsed ? 'restoredExpand' : 'restoredCollapse'))
          .onClick(() => this.toggleBar())
        if (this.batch) {
          UiActionButton({ compact: true, label: this.label('restoredDismiss'), actionEnabled: !this.busy && !this.closing,
            onAction: () => { void this.dismiss(); } }).accessibilityDescription(this.label('restoredDismissHint'))
        }
      }.width('100%')
      if (!this.collapsed) {
        Row() {
          if (this.row?.message?.createdAt) {
            Text(this.label('restoredAskedAt').replace('{{time}}', localDateLabel(Date.parse(this.row.message.createdAt), true)))
              .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          }
          if (this.ids.length > 1) {
            UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: this.label('restoredPrevious'),
              actionEnabled: this.index() > 0, onAction: () => this.select(this.index() - 1) })
            Text(this.label('restoredPage').replace('{{index}}', String(this.index() + 1)).replace('{{total}}', String(this.ids.length)))
              .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
            UiIconButton({ glyph: $r('sys.symbol.chevron_right'), label: this.label('restoredNext'),
              actionEnabled: this.index() + 1 < this.ids.length, onAction: () => this.select(this.index() + 1) })
          }
        }.width('100%')
        if (this.row) {
          Scroll() { this.body(this.row) }.width('100%').constraintSize({ maxHeight: this.viewport * 0.36 })
        } else if (this.loading) {
          LoadingProgress().width(20).height(20)
        } else {
          Text(this.label('restoredLoadFailed')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          UiActionButton({ compact: true, label: this.label('restoredRetry'), onAction: () => { void this.load(); } })
        }
      }
    }.width('100%').padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, bottom: this.collapsed ? 0 : UI_SPACE_INLINE })
      .backgroundColor($r('app.color.bg_card')).borderRadius(UI_RADIUS_CONTAINER)
      .border({ width: 1, color: $r('app.color.chat_bubble_border') })
  }
}
