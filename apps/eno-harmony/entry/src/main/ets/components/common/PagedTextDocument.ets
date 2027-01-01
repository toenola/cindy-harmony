import { pasteboard } from '@kit.BasicServicesKit';
import { searchTextPages, locateTextPageLine, TextPageMatch, TextPageRow, textPageLineNumbers, textPageRows,
  TextPreviewPages } from '../../core/files/TextPreviewPages';
import { PreviewSwipe } from '../../core/files/PreviewSwipe';
import { MdBlock, parseMarkdown } from '../../core/messages/MarkdownParser';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { UI_FONT_BODY, UI_FONT_CAPTION, UI_FONT_SECONDARY, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from '../UiKit';
import { FloatingGlass } from './UiSurfaceModifiers';
import { PREVIEW_CAPSULE_GLASS_LEVEL } from './UiSurfaceTokens';
import { MarkdownBlockList } from './MarkdownBlockList';
import { PaneSheetScrollConnection, paneSheetList, paneSheetScroll } from './PaneSheetScroll';
import { UiActionButton, UiIconButton } from './UiActions';
import { uiToast } from './UiOverlay';

const SEARCH_DEBOUNCE_MS: number = 200;
const LINE_NUMBER_WIDTH: number = 48;
const MAX_WRAPPED_LINES: number = 10000;

interface TextPageLineRow {
  text: string;
  number: string;
}

class TextPageRowSource implements IDataSource {
  private rows: TextPageLineRow[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number { return this.rows.length; }

  getData(index: number): TextPageLineRow { return this.rows[index]; }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) this.listeners.splice(index, 1);
  }

  replace(rows: TextPageLineRow[]): void {
    this.rows = rows;
    for (const listener of this.listeners) listener.onDataReloaded();
  }
}

@Component
export struct PagedTextDocument {
  @Require pages: TextPreviewPages;
  sheetScroll?: PaneSheetScrollConnection;
  swipe?: PreviewSwipe;
  @Prop floatingInset: number = 0;
  initialLine: number = 0;
  markdown: boolean = false;
  onFailure: () => void = (): void => {};
  private readonly list: Scroller = new Scroller();
  private readonly document: Scroller = new Scroller();
  private readonly rows: TextPageRowSource = new TextPageRowSource();
  private live: boolean = false;
  private pageRun: number = 0;
  private searchRun: number = 0;
  private searchTimer: number = -1;
  private text: string = '';
  @State private index: number = 0;
  @State private lookupFailed: boolean = false;
  @State private loading: boolean = true;
  @State private rendered: boolean = false;
  @State private blocks: MdBlock[] = [];
  @State private wrap: boolean = true;
  @State private numbers: boolean = true;
  @State private unwrappedWidth: number = 0;
  @State private targetRow: number = -1;
  @State private targetPage: number = -1;
  @State private finding: boolean = false;
  @State private query: string = '';
  @State private searching: boolean = false;
  @State private matches: TextPageMatch[] = [];
  @State private truncated: boolean = false;
  @State private matchIndex: number = 0;
  private matchShown: boolean = false;

  aboutToAppear(): void {
    this.live = true;
    this.rendered = this.markdown && this.initialLine <= 0;
    void this.open();
  }

  aboutToDisappear(): void {
    this.live = false;
    clearTimeout(this.searchTimer);
  }

  private async open(): Promise<void> {
    this.lookupFailed = false;
    this.loading = true;
    if (this.initialLine > 0) {
      try {
        const line = await locateTextPageLine(this.pages, this.initialLine, (): boolean => this.live);
        if (!this.live) return;
        if (line !== null) {
          this.targetPage = line.page;
          this.targetRow = line.row;
          await this.show(line.page, line.row);
          return;
        }
      } catch (_error) {
        if (!this.live) return;
        this.lookupFailed = true;
        this.loading = false;
        return;
      }
    }
    await this.show(0);
  }

  private async show(index: number, row: number = 0): Promise<void> {
    const run = ++this.pageRun;
    this.index = index;
    this.loading = true;
    try {
      const text = await this.pages.read(index);
      const firstLine = await this.pages.firstLine(index);
      if (!this.live || run !== this.pageRun) return;
      const rows = textPageRows(text);
      const numbers = textPageLineNumbers(rows, firstLine, text);
      this.text = text;
      this.rows.replace(rows.map((value: TextPageRow, at: number): TextPageLineRow => ({ text: value.text, number: numbers[at] })));
      this.unwrappedWidth = this.measureRows(rows);
      this.blocks = this.markdown ? parseMarkdown(text) : [];
      this.loading = false;
      this.revealRow(this.activeRow() >= 0 ? this.activeRow() : row);
    } catch (_error) {
      if (this.live && run === this.pageRun) this.onFailure();
    }
  }

  private measureRows(rows: TextPageRow[]): number {
    let widest = '';
    let width = 0;
    for (const row of rows) {
      const wide = row.text.match(/[^\x00-\xff]/g);
      const columns = row.text.length + (wide === null ? 0 : wide.length);
      if (columns > width) {
        width = columns;
        widest = row.text;
      }
    }
    const context = this.getUIContext();
    const size = context.getMeasureUtils().measureTextSize({ textContent: widest, fontSize: UI_FONT_SECONDARY,
      fontFamily: 'monospace', maxLines: 1 });
    return context.px2vp(Number(size.width)) + LINE_NUMBER_WIDTH + UI_SPACE_PAGE;
  }

  private revealRow(row: number): void {
    const run = this.pageRun;
    setTimeout((): void => {
      if (!this.live || run !== this.pageRun || this.rendered) return;
      if (row > 0) this.list.scrollToIndex(row, false, ScrollAlign.CENTER);
      else this.list.scrollEdge(Edge.Top);
      if (this.activeRow() >= 0) this.matchShown = true;
    }, 0);
  }

  private activeRow(): number {
    const match = this.matches[this.matchIndex];
    return match !== undefined && match.page === this.index ? match.row : -1;
  }

  private turnPage(offset: number): void {
    const next = this.index + offset;
    if (this.loading || next < 0 || next >= this.pages.count) return;
    this.targetPage = -1;
    this.document.scrollEdge(Edge.Top);
    void this.show(next);
  }

  private updateQuery(value: string): void {
    this.query = value;
    clearTimeout(this.searchTimer);
    const run = ++this.searchRun;
    this.matchIndex = 0;
    this.matchShown = false;
    this.matches = [];
    this.truncated = false;
    this.searching = value.length > 0;
    if (!value) return;
    this.searchTimer = setTimeout((): void => { void this.search(value, run); }, SEARCH_DEBOUNCE_MS);
  }

  private async search(query: string, run: number): Promise<void> {
    const current = (): boolean => this.live && run === this.searchRun;
    try {
      const result = await searchTextPages(this.pages, query, current);
      if (!current()) return;
      this.matches = result.matches;
      this.truncated = result.truncated;
    } catch (_error) {
      if (!current()) return;
    }
    this.searching = false;
    if (this.activeRow() >= 0) this.revealRow(this.activeRow());
  }

  private moveMatch(step: number): void {
    const count = this.matches.length;
    if (count === 0) return;
    const jumpToFirst = step > 0 && !this.matchShown && this.activeRow() < 0;
    if (!jumpToFirst) this.matchIndex = (this.matchIndex + step + count) % count;
    this.matchShown = true;
    this.targetPage = -1;
    const match = this.matches[this.matchIndex];
    if (match.page !== this.index) void this.show(match.page, match.row);
    else this.revealRow(match.row);
  }

  private closeFind(): void {
    this.finding = false;
    this.updateQuery('');
  }

  private copyPage(): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.text);
    const page = this.index + 1;
    void pasteboard.getSystemPasteboard().setData(data).then((): void => {
      if (this.live) uiToast(this.getUIContext(), this.string('v170_text_pages_copied', String(page), String(this.pages.count)));
    }).catch((): void => {
      if (this.live) uiToast(this.getUIContext(), this.string('v142_share_copy_failed'));
    });
  }

  private string(name: string, ...args: string[]): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private matchLabel(): string {
    if (this.searching) return '…';
    return (this.matches.length > 0 ? this.matchIndex + 1 : 0) + '/' + this.matches.length + (this.truncated ? '+' : '');
  }

  @Builder
  documentToolbar() {
    Row() {
      if (this.markdown) {
        UiIconButton({ label: this.string(this.rendered ? 'v170_text_pages_source' : 'v170_text_pages_document'),
          glyph: this.rendered ? $r('sys.symbol.code_slash') : $r('sys.symbol.doc_plaintext'),
          onAction: (): void => {
            this.rendered = !this.rendered;
            if (this.rendered) this.closeFind();
          } })
      }
      if (!this.rendered) {
        UiIconButton({ label: this.string('v170_text_pages_find'), glyph: $r('sys.symbol.magnifyingglass'),
          onAction: (): void => {
            if (this.finding) this.closeFind();
            else this.finding = true;
          } })
        UiIconButton({ label: this.string('v170_text_pages_wrap'), glyph: $r('sys.symbol.return_down_left'),
          iconRole: this.wrap ? 'accent' : 'normal', onAction: (): void => { this.wrap = !this.wrap; } })
        UiIconButton({ label: this.string('v170_text_pages_line_numbers'), glyph: $r('sys.symbol.list_number'),
          iconRole: this.numbers ? 'accent' : 'normal', onAction: (): void => { this.numbers = !this.numbers; } })
        UiIconButton({ label: this.string('v170_text_pages_copy'), glyph: $r('sys.symbol.plus_square_on_square'),
          actionEnabled: !this.loading, onAction: (): void => this.copyPage() })
      }
    }.width('100%').justifyContent(FlexAlign.End)
  }

  @Builder
  findBar() {
    Row() {
      Search({ value: this.query, placeholder: this.string('v170_text_pages_find') })
        .layoutWeight(1)
        .defaultFocus(true)
        .caretStyle({ color: $r('app.color.accent') })
        .onChange((value: string): void => { if (value !== this.query) this.updateQuery(value); })
        .onSubmit((): void => this.moveMatch(1))
      Text(this.matchLabel()).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
        .margin({ left: UI_SPACE_INLINE })
      UiIconButton({ label: this.string('v170_text_pages_previous_match'), glyph: $r('sys.symbol.chevron_up'),
        actionEnabled: this.matches.length > 0, onAction: (): void => this.moveMatch(-1) })
      UiIconButton({ label: this.string('v170_text_pages_next_match'), glyph: $r('sys.symbol.chevron_down'),
        actionEnabled: this.matches.length > 0, onAction: (): void => this.moveMatch(1) })
      UiIconButton({ label: this.string('v170_text_pages_close_find'), glyph: $r('sys.symbol.xmark'),
        onAction: (): void => this.closeFind() })
    }.width('100%')
      .onTouch((event: TouchEvent): void => this.swipe?.yieldTouch(event))
  }

  private endInset(): number {
    return this.floatingInset > 0 ? this.floatingInset + UI_TOUCH_TARGET_MIN + UI_SPACE_INLINE : 0;
  }

  @Builder
  lines() {
    List({ scroller: this.list }) {
      LazyForEach(this.rows, (row: TextPageLineRow, index: number) => {
        ListItem() {
          Row({ space: UI_SPACE_INLINE }) {
            if (this.numbers) {
              Text(row.number).width(LINE_NUMBER_WIDTH - UI_SPACE_INLINE).textAlign(TextAlign.End).maxLines(1)
                .fontFamily('monospace').fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
            }
            Text(row.text || ' ').layoutWeight(1)
              .maxLines(this.wrap ? MAX_WRAPPED_LINES : 1)
              .fontFamily('monospace').fontSize(UI_FONT_SECONDARY).copyOption(CopyOptions.LocalDevice)
              .onTextSelectionChange((): void => this.swipe?.cancel())
              .fontColor(this.index === this.targetPage && index === this.targetRow
                ? $r('app.color.accent') : $r('app.color.text_primary'))
          }
          .width('100%').alignItems(VerticalAlign.Top)
          .padding({ top: 1, bottom: 1 })
          .backgroundColor(index === this.activeRow() ? $r('app.color.bg_chip') : Color.Transparent)
        }
      }, (row: TextPageLineRow, index: number): string => this.pageRun + ':' + index + ':' + row.number)
    }
    .width(this.wrap ? '100%' : this.unwrappedWidth).height('100%').cachedCount(10)
    .contentEndOffset(this.endInset())
    .constraintSize({ minWidth: '100%' })
    .attributeModifier(paneSheetList<ListAttribute>(this.sheetScroll, this.list))
    .onScrollIndex(() => this.sheetScroll?.measure())
  }

  @Builder
  pager() {
    Row({ space: UI_SPACE_GROUP }) {
      UiIconButton({ label: this.string('v170_text_pages_previous'), glyph: $r('sys.symbol.chevron_left'),
        actionEnabled: !this.loading && this.index > 0, onAction: (): void => this.turnPage(-1) })
      Text((this.index + 1) + ' / ' + this.pages.count).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_secondary'))
      UiIconButton({ label: this.string('v170_text_pages_next'), glyph: $r('sys.symbol.chevron_right'),
        actionEnabled: !this.loading && this.index + 1 < this.pages.count, onAction: (): void => this.turnPage(1) })
    }
  }

  build() {
    Column({ space: UI_SPACE_TIGHT }) {
      this.documentToolbar()
      if (this.finding) this.findBar()
      Stack() {
        if (this.lookupFailed) {
          Column({ space: UI_SPACE_INLINE }) {
            Text($r('app.string.v171_readFailed')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_secondary'))
            UiActionButton({ label: $r('app.string.v160_action_retry'), onAction: (): void => { void this.open(); } })
          }
        } else if (this.rendered) {
          Scroll(this.document) {
            MarkdownBlockList({ blocks: this.blocks, onLayout: (): void => { this.sheetScroll?.measure(); },
              onSelect: (): void => this.swipe?.cancel() }).padding({ bottom: this.endInset() })
          }.width('100%').height('100%').align(Alignment.Top)
            .attributeModifier(paneSheetScroll(this.sheetScroll, this.document))
        } else {
          Scroll() { this.lines() }
            .scrollable(this.wrap ? ScrollDirection.None : ScrollDirection.Horizontal)
            .width('100%').height('100%').align(Alignment.TopStart)
            .onTouch((event: TouchEvent): void => { if (!this.wrap) this.swipe?.yieldTouch(event); })
        }
        if (this.loading) {
          LoadingProgress().width(UI_SPACE_PAGE).height(UI_SPACE_PAGE).color($r('app.color.accent'))
        }
        if (!this.lookupFailed && this.floatingInset > 0) {
          Row() { this.pager() }.height(UI_TOUCH_TARGET_MIN)
            .attributeModifier(new FloatingGlass(undefined, PREVIEW_CAPSULE_GLASS_LEVEL))
            .margin({ bottom: this.floatingInset }).layoutGravity(LocalizedAlignment.BOTTOM)
        }
      }.width('100%').layoutWeight(1)
      if (!this.lookupFailed && this.floatingInset === 0) {
        Row() { this.pager() }.width('100%').justifyContent(FlexAlign.Center)
      }
    }.width('100%').height('100%')
  }
}
