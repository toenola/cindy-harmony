import { UiActionButton } from './common/UiActions';
import { RichTableCell, RichTableContent, RichTableOption } from '../core/messages/richAnswerContent';
import { InlineToken } from '../core/messages/MarkdownParser';
import { buildMarkdownTableColumnWidths } from '../core/messages/MarkdownTableLayout';
import { DrawerGesture } from './common/TaskDrawer';
import { openPrLink } from './SessionPrLinks';
import { UI_TOUCH_TARGET_MIN, UI_FONT_BODY, UI_SPACE_INLINE, UI_SPACE_TIGHT } from './UiKit';

@Component
export struct RichAnswerTable {
  @Prop @Watch('updateWidths') table: RichTableContent;
  onChange: (row: number, column: number, value: string) => void = () => {};
  @State private widths: number[] = [];
  private viewport: number = 0;

  aboutToAppear(): void { this.updateWidths(); }

  private updateWidths(): void {
    const headers = this.table.headings.map((value: string): InlineToken[] => this.widthToken(value));
    const rows = this.table.rows.map((row: RichTableCell[]): InlineToken[][] =>
      row.map((cell: RichTableCell): InlineToken[] => this.widthToken(cell.text)));
    this.widths = buildMarkdownTableColumnWidths(headers, rows, this.viewport <= 360 ? 96 : 112, 220, this.viewport);
  }

  private widthToken(value: string): InlineToken[] {
    const token = new InlineToken();
    token.value = value;
    return [token];
  }

  @Builder
  editor(cell: RichTableCell, row: number, column: number) {
    if (cell.input === 'select') {
      Select(cell.options.map((option: RichTableOption): SelectOption => ({ value: option.label })))
        .selected(cell.options.findIndex((option: RichTableOption): boolean => option.value === cell.inputValue))
        .onSelect((index: number): void => this.onChange(row, column, cell.options[index].value))
        .width(this.widths[column])
    } else {
      TextInput({ text: cell.inputValue, placeholder: cell.input === 'date' ? 'YYYY-MM-DD' : '' })
        .type(cell.input === 'number' ? InputType.NUMBER_DECIMAL : InputType.Normal)
        .textAlign(cell.align === 'right' ? TextAlign.End : cell.align === 'center' ? TextAlign.Center : TextAlign.Start)
        .maxLength(1024).width(this.widths[column])
        .accessibilityText(this.table.headings[column])
        .onChange((value: string): void => this.onChange(row, column, value))
    }
  }

  @Builder
  cell(text: string, index: number, header: boolean, align: string, link: string) {
    Text(text).fontSize(UI_FONT_BODY)
      .fontColor(link ? $r('app.color.accent') : $r('app.color.text_primary'))
      .textAlign(align === 'right' ? TextAlign.End : align === 'center' ? TextAlign.Center : TextAlign.Start)
      .decoration({ type: link ? TextDecorationType.Underline : TextDecorationType.None })
      .width(this.widths[index])
      .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
      .backgroundColor(header ? $r('app.color.bg_chip') : Color.Transparent)
      .border({ width: { left: index === 0 ? 1 : 0, right: 1, top: header ? 1 : 0, bottom: 1 },
        color: $r('app.color.border') })
      .onClick((): void => { if (link) openPrLink(this.getUIContext(), link); })
  }

  build() {
    Scroll() {
      Column() {
        Flex({ alignItems: ItemAlign.Stretch }) {
          ForEach(this.table.headings, (label: string, index: number) => {
            this.cell(label, index, true, '', '')
          }, (_label: string, index: number): string => String(index))
        }
        ForEach(this.table.rows, (row: RichTableCell[], rowIndex: number) => {
          Flex({ alignItems: ItemAlign.Stretch }) {
            ForEach(row, (cell: RichTableCell, index: number) => {
              if (cell.input) this.editor(cell, rowIndex, index)
              else this.cell(cell.text, index, false, cell.align, cell.link)
            }, (_cell: RichTableCell, index: number): string => String(index))
            if (this.table.editable) {
              UiActionButton({ label: $r('app.string.group169_table_remove_row'), compact: true,
                onAction: (): void => this.onChange(rowIndex, -1, '') })
            }
          }
        }, (_row: RichTableCell[], index: number): string => String(index))
        if (this.table.editable && this.table.rows.length < 200) {
          UiActionButton({ label: this.table.addLabel || $r('app.string.group169_table_add_row'), compact: true,
            onAction: (): void => this.onChange(-1, -1, '') })
        }
      }.width(this.widths.reduce((sum: number, width: number): number => sum + width, this.table.editable ? UI_TOUCH_TARGET_MIN * 3 : 0))
    }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
      .align(Alignment.TopStart).clipContent(ContentClipMode.CONTENT_ONLY)
      .onTouch((event: TouchEvent): void => DrawerGesture.reserve(event))
      .onAreaChange((_old: Area, area: Area): void => {
        const width = Number(area.width);
        if (this.viewport === width) return;
        this.viewport = width;
        this.updateWidths();
      })
  }
}
