import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../core/settings/ReadingAppearance';
import { UiActionButton } from './common/UiActions';
import { RichTableCell, RichTableContent, RichTableOption } from '../core/messages/richAnswerContent';
import { InlineToken } from '../core/messages/MarkdownParser';
import { buildMarkdownTableColumnWidths } from '../core/messages/MarkdownTableLayout';
import { DrawerGesture } from './common/TaskDrawer';
import { openPrLink } from './SessionPrLinks';
import { UI_TOUCH_TARGET_MIN, UI_FONT_BODY, UI_SPACE_INLINE, UI_SPACE_TIGHT } from './UiKit';

const EMPTY_TABLE: RichTableContent = { headings: [], rows: [], editable: false, addLabel: '' };

@Observed
class RichTableCells {
  table: RichTableContent = EMPTY_TABLE;
  widths: number[] = [];
}

@Component
export struct RichAnswerTable {
  @Prop @Watch('updateWidths') table: RichTableContent;
  onChange: (row: number, column: number, value: string) => void = () => {};
  @State private cells: RichTableCells = new RichTableCells();
  private viewport: number = 0;

  aboutToAppear(): void { this.updateWidths(); }

  private updateWidths(): void {
    const headers = this.table.headings.map((value: string): InlineToken[] => this.widthToken(value));
    const rows = this.table.rows.map((row: RichTableCell[]): InlineToken[][] =>
      row.map((cell: RichTableCell): InlineToken[] => this.widthToken(cell.text)));
    this.cells.table = this.table;
    this.cells.widths = buildMarkdownTableColumnWidths(headers, rows, this.viewport <= 360 ? 96 : 112, 220, this.viewport);
  }

  private widthToken(value: string): InlineToken[] {
    const token = new InlineToken();
    token.value = value;
    return [token];
  }

  build() {
    Scroll() {
      Column() {
        Flex({ alignItems: ItemAlign.Stretch }) {
          ForEach(this.table.headings, (label: string, index: number) => {
            RichAnswerTableCell({ cells: this.cells, row: -1, column: index })
          }, (_label: string, index: number): string => String(index))
        }
        ForEach(this.table.rows, (_row: RichTableCell[], rowIndex: number) => {
          Flex({ alignItems: ItemAlign.Stretch }) {
            ForEach(this.cells.table.headings, (_label: string, index: number) => {
              RichAnswerTableCell({ cells: this.cells, row: rowIndex, column: index,
                onChange: this.onChange })
            }, (_label: string, index: number): string => String(index))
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
      }.width(this.cells.widths.reduce((sum: number, width: number): number => sum + width, this.table.editable ? UI_TOUCH_TARGET_MIN * 3 : 0))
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

@Component
struct RichAnswerTableCell {
  @ObjectLink cells: RichTableCells;
  @Prop row: number = -1;
  @Prop column: number = 0;
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  onChange: (row: number, column: number, value: string) => void = () => {};

  private item(): RichTableCell | undefined {
    return this.cells.table.rows[this.row]?.[this.column];
  }

  private text(): string {
    return this.row < 0 ? this.cells.table.headings[this.column] ?? '' : this.item()?.text ?? '';
  }

  private cellAlign(): TextAlign {
    const align = this.item()?.align;
    return align === 'right' ? TextAlign.End : align === 'center' ? TextAlign.Center : TextAlign.Start;
  }

  private options(): RichTableOption[] { return this.item()?.options ?? []; }

  build() {
    if (this.item()?.input === 'select') {
      Select(this.options().map((option: RichTableOption): SelectOption => ({ value: option.label })))
        .selected(this.options().findIndex((option: RichTableOption): boolean => option.value === this.item()?.inputValue))
        .font({ size: readingFont(UI_FONT_BODY, this.readingSize) })
        .optionFont({ size: readingFont(UI_FONT_BODY, this.readingSize) })
        .onSelect((index: number): void => this.onChange(this.row, this.column, this.options()[index].value))
        .width(this.cells.widths[this.column])
    } else if (this.item()?.input) {
      TextInput({ text: this.item()?.inputValue, placeholder: this.item()?.input === 'date' ? 'YYYY-MM-DD' : '' })
        .type(this.item()?.input === 'number' ? InputType.NUMBER_DECIMAL : InputType.Normal)
        .fontSize(readingFont(UI_FONT_BODY, this.readingSize)).textAlign(this.cellAlign())
        .maxLength(1024).width(this.cells.widths[this.column])
        .accessibilityText(this.cells.table.headings[this.column])
        .onChange((value: string): void => this.onChange(this.row, this.column, value))
    } else {
      Text(this.text()).fontSize(readingFont(UI_FONT_BODY, this.readingSize))
        .fontColor(this.item()?.link ? $r('app.color.accent') : $r('app.color.text_primary'))
        .textAlign(this.cellAlign())
        .decoration({ type: this.item()?.link ? TextDecorationType.Underline : TextDecorationType.None })
        .width(this.cells.widths[this.column])
        .padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
        .backgroundColor(this.row < 0 ? $r('app.color.bg_chip') : Color.Transparent)
        .border({ width: { left: this.column === 0 ? 1 : 0, right: 1, top: this.row < 0 ? 1 : 0, bottom: 1 },
          color: $r('app.color.border') })
        .onClick((): void => {
          const link = this.item()?.link;
          if (link) openPrLink(this.getUIContext(), link);
        })
    }
  }
}
