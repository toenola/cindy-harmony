import { MemoryReceipt, canOpenMemoryReceipt } from '../../core/messages/MakerMemoryEntry';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { UI_FONT_CAPTION, UI_SPACE_GROUP, UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
export struct MemoryReceiptsFooter {
  @Prop reads: MemoryReceipt[] = [];
  @Prop writes: MemoryReceipt[] = [];
  @Prop guest: boolean = false;
  @Prop companion: boolean = false;
  onOpen: (receipt: MemoryReceipt) => void = (_receipt: MemoryReceipt): void => {};
  @State private expanded: boolean = false;

  private text(key: string, ...args: Array<string | number>): string {
    return harmonyV12String(this.getUIContext().getHostContext(), key, ...args);
  }

  private writeRows(): MemoryReceipt[] {
    if (!this.companion) return this.writes;
    const entries = this.writes.filter((row: MemoryReceipt): boolean => row.scope !== 'user');
    if (!entries.length) return this.writes;
    const summary = new MemoryReceipt();
    summary.filename = 'summary';
    summary.title = entries.map((row: MemoryReceipt): string => row.title).join(' · ');
    return [summary, ...this.writes.filter((row: MemoryReceipt): boolean => row.scope === 'user')];
  }

  @Builder
  receiptRow(receipt: MemoryReceipt, write: boolean) {
    if (canOpenMemoryReceipt(receipt, this.guest, this.companion)) {
      Button() {
        this.receiptText(receipt, write, true)
      }
      .type(ButtonType.Normal)
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .padding(0)
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
      .onClick(() => this.onOpen(receipt))
    } else {
      this.receiptText(receipt, write, false)
    }
  }

  @Builder
  receiptText(receipt: MemoryReceipt, write: boolean, clickable: boolean) {
    Row({ space: 6 }) {
      Text(write ? this.text('v151_memory_write', receipt.title) : receipt.title)
        .fontSize(UI_FONT_CAPTION)
        .fontColor(clickable ? $r('app.color.accent') : $r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)
      if (!write && receipt.scope) {
        Text(receipt.scope === 'user' ? $r('app.string.v151_memory_scope_user') : $r('app.string.v151_memory_scope_project'))
          .fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.text_tertiary'))
      }
    }
    .width('100%')
  }

  build() {
    Column({ space: 4 }) {
      ForEach(this.writeRows(), (receipt: MemoryReceipt) => {
        this.receiptRow(receipt, true)
      }, (receipt: MemoryReceipt): string => receipt.scope + ':' + receipt.filename)
      if (this.reads.length > 0) {
        Button() {
          Row({ space: 4 }) {
            Text(this.text(this.reads.length === 1 ? 'v151_memory_read_one' : 'v151_memory_read_many', this.reads.length))
              .fontSize(UI_FONT_CAPTION)
              .fontColor($r('app.color.text_secondary'))
            SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
              .fontSize(UI_FONT_CAPTION)
              .fontColor([$r('app.color.text_secondary')])
          }
        }
        .type(ButtonType.Normal)
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .padding(0)
        .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
        .accessibilityDescription(this.expanded ? $r('app.string.v138_collapse') : $r('app.string.user_message_expand'))
        .onClick(() => { this.expanded = !this.expanded; })
        if (this.expanded) {
          Column({ space: 4 }) {
            ForEach(this.reads, (receipt: MemoryReceipt) => {
              this.receiptRow(receipt, false)
            }, (receipt: MemoryReceipt): string => receipt.scope + ':' + receipt.filename)
          }
          .width('100%')
          .padding({ left: UI_SPACE_GROUP })
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
