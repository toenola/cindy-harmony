import { latexToUnicodeApproximation } from '../core/messages/portable/taskPresentation';
import { RichValue, richGalleryMarkdown } from '../core/messages/RichAnswer';
import { UiActionButton } from './common/UiActions';
import { UI_SPACE_TIGHT } from './UiKit';
import { AppServices } from '../core/AppServices';
import { MdBlock, InlineToken, InlineTokenGroup, MdSelectableBlockGroup, MdSelectableTextBlock,
  groupInlineTokens, groupMarkdownSelectableBlocks, parseMarkdown } from '../core/messages/MarkdownParser';
import { buildMarkdownTableColumnWidths } from '../core/messages/MarkdownTableLayout';
import { RenderRichPart } from '../core/messages/MessageRender';
import { svgFenceLanguage } from '../core/messages/SvgFence';
import { readingFont, readingMultiplier } from '../core/settings/ReadingAppearance';
import { harmonyV12String } from '../core/HarmonyStrings';
import { DrawerGesture } from './common/TaskDrawer';
import { uiMenuOptions } from './common/UiOverlay';
import { brandOverlay } from './common/UiSurfaceModifiers';
import { SURFACE_SELECTED_OPACITY, UI_RADIUS_XS } from './common/UiSurfaceTokens';
import { uiFontSize, UI_FONT_CHAT_BODY, UI_CHAT_BODY_LINE_HEIGHT, UI_CHAT_PARAGRAPH_GAP, UI_FONT_TITLE_S, UI_FONT_LIST_TITLE,
  UI_FONT_CAPTION, UI_FONT_BODY, UI_FONT_SECONDARY, UI_RADIUS_CONTAINER, UI_RADIUS_CONTROL } from './UiKit';
import { SvgFenceBlock } from './SvgFenceBlock';
import { InlineMermaidPreview } from './InlineMermaidPreview';
import { RichAnswerView } from './RichAnswerView';

function normalizeMessageSessionLink(url: string): string {
  return url.replace(/^xdt-maker:\/\//i, 'cindy://');
}

export function richMessageImageUrls(parts: RenderRichPart[], edits: (key: number) => Map<string, RichValue>): string[] {
  const urls = new Set<string>();
  const add = (tokens: InlineToken[]): void => {
    tokens.forEach((token: InlineToken): void => { if (token.kind === 'image' && token.url) urls.add(token.url); });
  };
  parts.forEach((part: RenderRichPart): void => {
    const blocks = part.kind === 'rich' ? parseMarkdown(richGalleryMarkdown(part.source, part.complete, edits(part.key))) : part.mdBlocks;
    blocks.forEach((block: MdBlock): void => {
      add(block.inlineTokens);
      block.itemTokens.forEach(add);
      block.headerTokens.forEach(add);
      block.rowTokens.forEach((row: InlineToken[][]): void => row.forEach(add));
    });
  });
  return Array.from(urls);
}

@Builder
function plainMessageImage(token: InlineToken, _gallery: () => string[]) {
  if (token.value) Text('[' + token.value + ']').fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
}

@Builder
function emptyFileMenu(_url: string) {}

@Component
export struct MessageContent {
  @Prop diagramsActive: boolean = true;
  @Prop blocks: MdBlock[] = [];
  @Prop parts: RenderRichPart[] = [];
  @Prop readingSize: number = 0;
  @Prop selectable: boolean = true;
  @Prop allowBlockSelection: boolean = true;
  @Prop initialTableWidth: number = 0;
  @Prop constrainToParent: boolean = false;
  @Prop bodyColor: ResourceColor = $r('app.color.text_primary');
  @Prop menuId: number = -1;
  @Prop messageKey: string = '';
  @Prop stateKey: string = '';
  @Prop sendEnabled: boolean = false;
  @Prop sendRevision: number = 0;
  @State private tableViewports: Map<number, number> = new Map();
  @BuilderParam inlineImage: (token: InlineToken, gallery: () => string[]) => void = plainMessageImage;
  onDiagram: (source: string) => void = () => {};
  onCopy: (text: string, notice: string) => void = () => {};
  prepareTokens: (tokens: InlineToken[]) => InlineToken[] = (tokens: InlineToken[]): InlineToken[] => tokens;
  isSessionLink: (url: string) => boolean = () => false;
  sessionLabel: (token: InlineToken) => string = (token: InlineToken): string => token.value;
  isLocalLink: (url: string) => boolean = () => false;
  isBrowseableLink: (url: string) => boolean = () => false;
  @BuilderParam fileActions: (url: string) => void = emptyFileMenu;
  openFile: (token: InlineToken) => void = () => {};
  openLink: (url: string) => void = () => {};
  onMenu: (id: number) => void = () => {};
  parseRichMarkdown: (text: string, key: string) => MdBlock[] = (text: string): MdBlock[] => parseMarkdown(text);
  onSend: (text: string, id: string) => Promise<boolean> = async (): Promise<boolean> => false;
  private tableWidths: Map<MdBlock, number[]> = new Map();
  private seededWidth: number = 0;
  private markdownSelectableGroupCache: Map<MdBlock[], MdSelectableBlockGroup[]> = new Map();

  private blockCopyOption(): CopyOptions {
    return this.allowBlockSelection ? CopyOptions.LocalDevice : CopyOptions.None;
  }

  private blockSelectionMode(): TextSelectableMode {
    return this.allowBlockSelection ? TextSelectableMode.SELECTABLE_UNFOCUSABLE : TextSelectableMode.UNSELECTABLE;
  }

  private localized(key: string): string { return harmonyV12String(this.getUIContext().getHostContext(), key); }

  build() {
    Column() {
      if (this.parts.length > 0) this.richAnswerBody()
      else this.mdBlocks(this.blocks, this.selectable, this.constrainToParent)
    }.width(this.constrainToParent || this.parts.length > 0 ? '100%' : 'auto')
      .alignItems(HorizontalAlign.Start)
  }

  @Builder
  richAnswerMarkdown(text: string, key: string) {
    Column() {
      this.mdBlocks(this.parseRichMarkdown(text, key), this.selectable, true)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  richAnswerBody() {
    Column({ space: 16 }) {
      ForEach(this.parts, (part: RenderRichPart) => {
        if (part.kind === 'rich') {
          RichAnswerView({
            source: part.source,
            complete: part.complete,
            stateKey: this.stateKey + ":" + part.key,
            sendEnabled: this.sendEnabled,
            memory: AppServices.instance.richAnswerMemory,
            submissions: AppServices.instance.richAnswerSubmissions,
            onSend: (text: string, clientId: string): Promise<boolean> => this.onSend(text, clientId),
            sendRevision: this.sendRevision,
            renderMarkdown: (text: string, key: string): void => {
              this.richAnswerMarkdown(text, `${this.messageKey}:${part.key}:${key}`)
            },
          })
        } else if (part.mdBlocks.length > 0) {
          this.mdBlocks(part.mdBlocks, part.complete && this.selectable, true)
        }
      }, (part: RenderRichPart) => part.kind === 'rich'
        ? `${this.messageKey}:rich:${part.key}` : `${this.messageKey}:md:${part.key}:${part.source.length}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }


  private hasImageToken(tokens: InlineToken[]): boolean {
    for (let i = 0; i < tokens.length; i++) {
      if (tokens[i].kind === 'image') return true;
    }
    return false;
  }


  @Builder
  mdInlineContent(
    tokens: InlineToken[], fontSize: string,
    heading: boolean, secondary: boolean, constrainToParent: boolean = true,
  ) {
    Column({ space: 4 }) {
      ForEach(groupInlineTokens(tokens), (group: InlineTokenGroup) => {
        if (group.image !== null) {
          this.inlineImage(group.image, (): string[] => richMessageImageUrls(this.parts,
            (key: number): Map<string, RichValue> => AppServices.instance.richAnswerMemory.get(this.stateKey + ':' + key)))
        } else {
          this.inlineTokensText(
            group.tokens, fontSize, heading, secondary, constrainToParent)
        }
      }, (group: InlineTokenGroup) => `${group.key}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }


  @Builder
  mdBlocks(
    blocks: MdBlock[], selectable: boolean = true, constrainToParent: boolean = false,
  ) {
    Column({ space: UI_CHAT_PARAGRAPH_GAP }) {
      ForEach(this.markdownSelectableGroups(blocks), (group: MdSelectableBlockGroup) => {
        if (group.type === 'text_run') {
          this.selectableMarkdownTextRun(group.textBlocks, selectable, constrainToParent)
        } else if (group.block !== null) {
          this.mdBlock(group.block, constrainToParent)
        }
      }, (group: MdSelectableBlockGroup) => group.key)
    }
    .width(constrainToParent ? '100%' : 'auto')
    .alignItems(HorizontalAlign.Start)
  }


  private markdownSelectableGroups(blocks: MdBlock[]): MdSelectableBlockGroup[] {
    const cached = this.markdownSelectableGroupCache.get(blocks);
    if (cached !== undefined) return cached;

    if (this.markdownSelectableGroupCache.size >= 512) this.markdownSelectableGroupCache.clear();
    const groups = groupMarkdownSelectableBlocks(blocks);
    this.markdownSelectableGroupCache.set(blocks, groups);
    return groups;
  }


  @Builder
  selectableMarkdownTextRun(
    blocks: MdSelectableTextBlock[], selectable: boolean, constrainToParent: boolean = false,
  ) {
    Text() {
      ForEach(blocks, (block: MdSelectableTextBlock, index?: number) => {
        this.selectableMarkdownTextBlock(block, index ?? 0,
          (index ?? 0) > 0 && blocks[(index ?? 0) - 1]?.type === 'list_item')
      }, (block: MdSelectableTextBlock) => block.key)
    }
    .fontSize(readingFont(UI_FONT_CHAT_BODY, this.readingSize))
    .copyOption(selectable ? CopyOptions.LocalDevice : CopyOptions.None)
    .fontWeight(FontWeight.Regular)
    .fontColor(this.bodyColor)
    .textAlign(TextAlign.Start)

    .width(constrainToParent ? '100%' : 'auto')
    .wordBreak(WordBreak.BREAK_WORD)
    .lineBreakStrategy(LineBreakStrategy.HIGH_QUALITY)
    .alignSelf(ItemAlign.Stretch)
  }


  @Builder
  selectableMarkdownTextBlock(block: MdSelectableTextBlock, index: number, followsListItem: boolean) {
    if (index > 0) {
      Span('\n\n')
        .fontSize(readingFont('4fp', this.readingSize))
        .lineHeight(readingFont(followsListItem && block.type === 'list_item' ? '5fp' : '13fp', this.readingSize))
    }
    if (block.type === 'list_item') {
      Span(block.checked >= 0
        ? (block.checked === 1 ? '☑ ' : '☐ ')
        : (block.ordered ? `${block.marker} ` : '• '))
        .fontSize(readingFont(UI_FONT_CHAT_BODY, this.readingSize)).lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
        .fontWeight(FontWeight.Regular)
        .fontColor($r('app.color.text_secondary'))
    }
    this.selectableInlineTokenSpans(
      block.inlineTokens,
      block.type === 'heading' ? (block.level <= 1 ? UI_FONT_TITLE_S : UI_FONT_LIST_TITLE) : UI_FONT_CHAT_BODY,
      block.type === 'heading',
    )
  }


  @Builder
  selectableInlineTokenSpans(
    tokens: InlineToken[], fontSize: string, heading: boolean,
  ) {
    ForEach(this.prepareTokens(tokens), (t: InlineToken) => {
      if (t.kind === 'mention') {
        Span(t.value).fontColor(t.url === 'self' ? $r('app.color.chat_cta_text') : $r('sys.color.font_emphasize'))
          .fontWeight(t.url === 'plain' ? FontWeight.Regular : FontWeight.Medium)
          .fontSize(readingFont(fontSize, this.readingSize))
          .textBackgroundStyle({ color: t.url === 'self' ? $r('app.color.chat_cta') :
            t.url === 'plain' ? Color.Transparent : brandOverlay(SURFACE_SELECTED_OPACITY), radius: UI_RADIUS_XS })
      } else if (t.kind === 'code') {
        Span(t.value)
          .fontSize(readingFont(fontSize, this.readingSize)).lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .fontWeight(heading ? FontWeight.Medium : FontWeight.Regular)
          .fontFamily('monospace').fontColor($r('app.color.code_text'))
          .textBackgroundStyle({ color: $r('sys.color.comp_background_tertiary'), radius: 4 })
      } else if (t.kind === 'strong') {
        Span(t.value)
          .fontSize(readingFont(fontSize, this.readingSize)).lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .fontWeight(FontWeight.Bold).fontColor(this.bodyColor)
      } else if (t.kind === 'emphasis') {
        Span(t.value)
          .fontSize(readingFont(fontSize, this.readingSize)).lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .fontWeight(heading ? FontWeight.Medium : FontWeight.Regular)
          .fontStyle(FontStyle.Italic).fontColor(this.bodyColor)
      } else if (t.kind === 'strikethrough') {
        Span(t.value)
          .fontSize(readingFont(fontSize, this.readingSize)).lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .fontWeight(heading ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.bodyColor)
          .decoration({ type: TextDecorationType.LineThrough })
      } else if (t.kind === 'math') {
        Span(latexToUnicodeApproximation(t.value))
          .fontSize(readingFont(fontSize, this.readingSize)).lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .fontWeight(heading ? FontWeight.Medium : FontWeight.Regular)
          .fontFamily('serif').fontStyle(FontStyle.Italic)
          .fontColor($r('app.color.code_text'))
      } else if (t.kind === 'link' && this.isSessionLink(normalizeMessageSessionLink(t.url))) {
        Span(this.sessionLabel(t))
          .fontSize(readingFont(fontSize, this.readingSize)).lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .fontWeight(heading ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.bodyColor)
          .textBackgroundStyle({ color: $r('app.color.bg_chip') })
          .decoration({ type: TextDecorationType.Underline })
          .onClick(() => this.openLink(normalizeMessageSessionLink(t.url)))
      } else if (t.kind === 'link' && this.isLocalLink(t.url)) {
        Span(t.value)
          .fontSize(readingFont(fontSize, this.readingSize)).lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .fontWeight(heading ? FontWeight.Medium : FontWeight.Regular)
          .fontFamily('monospace').fontColor($r('app.color.code_text'))
          .textBackgroundStyle({ color: $r('app.color.bg_chip') })
          .decoration({ type: TextDecorationType.Underline })
          .onClick(() => void this.openFile(t))
          .gesture(LongPressGesture().onAction((): void => {
            if (t.resultSession !== undefined) { void this.openFile(t); return; }
            if (this.isBrowseableLink(t.url)) this.onMenu(t.seq);
          }))
          .bindMenu(t.resultSession === undefined && this.menuId >= 0 && this.menuId === t.seq, this.fileActions(t.url),
            uiMenuOptions((): void => { if (this.menuId === t.seq) this.onMenu(-1); }))
      } else if (t.kind === 'link') {
        Span(t.value)
          .fontSize(readingFont(fontSize, this.readingSize)).lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .fontWeight(heading ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.bodyColor)
          .decoration({ type: TextDecorationType.Underline })
          .onClick(() => this.openLink(t.url))
      } else {
        Span(t.value)
          .fontSize(readingFont(fontSize, this.readingSize)).lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .fontWeight(heading ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.bodyColor)
      }
    }, (t: InlineToken) => `${t.seq}`)
  }


  @Builder
  mdBlock(b: MdBlock, constrainToParent: boolean = false) {
    if (b.type === 'heading') {
      this.mdInlineContent(
        b.inlineTokens,
        b.level <= 1 ? UI_FONT_TITLE_S : UI_FONT_LIST_TITLE,
        true,
        false,
        constrainToParent,
      )
    } else if (b.type === 'paragraph') {
      if (this.hasImageToken(b.inlineTokens)) {
        this.mdInlineContent(b.inlineTokens, UI_FONT_CHAT_BODY, false, false, constrainToParent)
      } else {

        this.inlineTokensText(b.inlineTokens, UI_FONT_CHAT_BODY, false, false, constrainToParent)
      }
    } else if (b.type === 'list') {
      Column({ space: 5 }) {
        ForEach(b.items, (it: string, idx?: number) => {
          Row({ space: 6 }) {
            this.markdownListMarker(b, idx ?? 0)
            Column() {
              if (this.hasImageToken(b.itemTokens[idx ?? 0] ?? [])) {
                this.mdInlineContent(b.itemTokens[idx ?? 0] ?? [], UI_FONT_CHAT_BODY, false, false)
              } else {
                this.inlineTokensText(
                  b.itemTokens[idx ?? 0] ?? [], UI_FONT_CHAT_BODY, false, false, true)
              }
            }


            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }


          .alignSelf(ItemAlign.Stretch)
          .alignItems(VerticalAlign.Top)
        }, (it: string, idx?: number) => `${b.seq}:${idx ?? 0}:${it}`)
      }
      .padding({ top: 2, bottom: 2 })
    } else if (b.type === 'quote') {
      if (this.hasImageToken(b.inlineTokens)) {
        Row() {
          this.mdInlineContent(b.inlineTokens, UI_FONT_SECONDARY, false, true)
        }
        .width('100%')
        .padding({ left: 10 * readingMultiplier(this.readingSize) })
        .border({ width: { left: 3 }, color: { left: $r('app.color.border') } })
      } else {
        Row() {
          this.inlineTokensText(b.inlineTokens, UI_FONT_SECONDARY, false, true, true)
        }
          .padding({ left: 10 * readingMultiplier(this.readingSize) })
          .border({ width: { left: 3 }, color: { left: $r('app.color.border') } })
          .width('100%')
      }
    } else if (b.type === 'math') {
      this.richSourceBlock('公式', b.code, 'math')
    } else if (b.type === 'code' && b.lang.toLowerCase() === 'mermaid') {
      this.mermaidBlock(b.code, b.fenceClosed)
    } else if (b.type === 'code' && svgFenceLanguage(b.lang)) {
      SvgFenceBlock({
        source: b.code,
        selectable: this.allowBlockSelection,
        closed: b.fenceClosed,
        codeFontSize: readingFont(UI_FONT_SECONDARY, this.readingSize),
        onCopy: (source: string): void => this.onCopy(source, this.localized('v152_svg_copied')),
      })
    } else if (b.type === 'code'
      && (b.lang.toLowerCase() === 'math'
        || b.lang.toLowerCase() === 'latex' || b.lang.toLowerCase() === 'tex'
        || b.lang.toLowerCase() === 'html' || b.lang.toLowerCase() === 'diff')) {
      this.richSourceBlock(
        b.lang.toLowerCase() === 'html' ? 'HTML 预览'
          : (b.lang.toLowerCase() === 'diff' ? '变更内容' : '公式'),
        b.code,
        b.lang.toLowerCase(),
      )
    } else if (b.type === 'code') {
      Column({ space: UI_SPACE_TIGHT }) {
        Row() {
          Blank()
          UiActionButton({ label: $r('app.string.v152_svg_copy'), compact: true,
            onAction: (): void => this.onCopy(b.code, this.localized('v152_svg_copied')) })
        }.width('100%')
        Text(b.code)
          .wordBreak(WordBreak.BREAK_ALL)
          .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
          .fontFamily('monospace')
          .copyOption(this.blockCopyOption())
          .textSelectable(this.blockSelectionMode())
          .fontColor($r('app.color.code_text'))
          .padding(10)
          .backgroundColor($r('app.color.bg_code'))
          .border({ width: 1, color: $r('app.color.border') })
          .borderRadius(UI_RADIUS_CONTAINER)
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
    } else if (b.type === 'table') {
      this.tableBlock(b)
    } else if (b.type === 'divider') {
      Divider()
        .color($r('app.color.border'))
        .margin({ top: 6, bottom: 6 })
    }
  }


  @Builder
  markdownListMarker(b: MdBlock, index: number) {
    if ((b.itemChecked[index] ?? -1) >= 0) {
      Row() {
        if ((b.itemChecked[index] ?? 0) === 1) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(uiFontSize(11))
            .fontColor([$r('app.color.accent')])
        }
      }
      .width(17 * readingMultiplier(this.readingSize))
      .height(17)
      .justifyContent(FlexAlign.Center)
      .border({ width: 1, color: (b.itemChecked[index] ?? 0) === 1
        ? $r('app.color.accent') : $r('app.color.border') })
      .borderRadius(4)
      .margin({ top: 4 })
    } else {
      Text(b.itemOrdered[index] === true
        ? (b.itemMarkers[index] ?? `${index + 1}.`) : '•')
        .fontSize(readingFont(UI_FONT_CHAT_BODY, this.readingSize))
        .fontColor($r('app.color.text_secondary'))
    }
  }


  @Builder
  mermaidBlock(source: string, closed: boolean) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.doc_text'))
          .fontSize(uiFontSize(13)).fontColor([$r('app.color.text_secondary')])
        Text(this.localized('v135_mermaid_title')).fontSize(UI_FONT_CAPTION).fontWeight(FontWeight.Medium)
          .fontColor(this.bodyColor).layoutWeight(1)
      }.width('100%')
      Stack() {
        InlineMermaidPreview({ source: source, closed: closed, active: this.diagramsActive })
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
          .accessibilityText(this.localized('v171_diagram_open'))
          .onClick(() => {
            this.onDiagram(source);
          })
      }
      .width('100%')
      .height(220)
      .backgroundColor($r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_CONTROL)
      .clip(true)
    }
    .width('100%').padding(10).backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') }).borderRadius(UI_RADIUS_CONTAINER)
  }


  @Builder
  richSourceBlock(title: string, source: string, kind: string) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.doc_text'))
          .fontSize(uiFontSize(13)).fontColor([$r('app.color.text_secondary')])
        Text(title).fontSize(UI_FONT_CAPTION).fontWeight(FontWeight.Medium)
          .fontColor(this.bodyColor).layoutWeight(1)
        Text(kind === 'html' ? '静态安全模式' : '源码')
          .fontSize(uiFontSize(10)).fontColor($r('app.color.text_tertiary'))
      }.width('100%')
      Text(source)
        .fontSize(UI_FONT_SECONDARY)
        .fontFamily(kind === 'math' || kind === 'latex' || kind === 'tex' ? 'serif' : 'monospace')
        .copyOption(this.blockCopyOption())
        .textSelectable(this.blockSelectionMode())
        .fontColor($r('app.color.code_text'))
        .maxLines(24).textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%').padding(10).backgroundColor($r('app.color.bg_code'))
        .borderRadius(UI_RADIUS_CONTROL)
    }
    .width('100%').padding(10).backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') }).borderRadius(UI_RADIUS_CONTAINER)
  }


  private tableHeaderTokens(b: MdBlock, index: number): InlineToken[] {
    return b.headerTokens[index] ?? [];
  }


  private tableRowCellTokens(b: MdBlock, rowIndex: number, cellIndex: number): InlineToken[] {
    const row = b.rowTokens[rowIndex];
    return row === undefined ? [] : (row[cellIndex] ?? []);
  }


  private tableColumnWidths(b: MdBlock): number[] {
    if (this.seededWidth !== this.initialTableWidth) {
      this.seededWidth = this.initialTableWidth;
      this.tableWidths.clear();
    }
    const viewport = this.tableViewports.get(b.seq) ?? this.initialTableWidth;
    const compact = viewport <= 360;
    const saved = this.tableWidths.get(b);
    if (saved !== undefined) return saved;
    const widths = buildMarkdownTableColumnWidths(b.headerTokens, b.rowTokens, compact ? 96 : 112, 220, viewport);
    this.tableWidths.set(b, widths);
    return widths;
  }


  private tableColumnIndexes(b: MdBlock): number[] {
    const count = this.tableColumnWidths(b).length;
    const out: number[] = [];
    for (let i = 0; i < count; i++) out.push(i);
    return out;
  }


  private tableContentWidth(b: MdBlock): number {
    const widths = this.tableColumnWidths(b);
    let total = 0;
    for (let i = 0; i < widths.length; i++) total += widths[i];
    return total;
  }


  @Builder
  tableBlock(b: MdBlock) {
    Scroll() {
      Column() {
        Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Stretch }) {
          ForEach(this.tableColumnIndexes(b), (hIndex: number) => {
            Row() {
              if (this.hasImageToken(this.tableHeaderTokens(b, hIndex))) {
                this.mdInlineContent(this.tableHeaderTokens(b, hIndex), UI_FONT_BODY, false, false)
              } else {
                this.inlineTokensText(
                  this.tableHeaderTokens(b, hIndex), UI_FONT_BODY, false, false, true)
              }
            }
            .width(this.tableColumnWidths(b)[hIndex])
            .alignItems(VerticalAlign.Top)
            .padding({ left: 10, right: 10, top: 7, bottom: 7 })
            .backgroundColor($r('app.color.bg_chip'))
            .border({
              width: { left: hIndex === 0 ? 1 : 0, top: 1, right: 1, bottom: 1 },
              color: $r('app.color.border'),
            })
          }, (hIndex: number) => `${b.seq}-h-${hIndex}`)
        }
        .width(this.tableContentWidth(b))

        ForEach(b.rows, (row: string[], rowIndex?: number) => {
          Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Stretch }) {
            ForEach(this.tableColumnIndexes(b), (cellIndex: number) => {
              Row() {
                if (this.hasImageToken(this.tableRowCellTokens(b, rowIndex ?? 0, cellIndex))) {
                  this.mdInlineContent(
                    this.tableRowCellTokens(b, rowIndex ?? 0, cellIndex), UI_FONT_BODY, false, false)
                } else {
                  this.inlineTokensText(
                    this.tableRowCellTokens(b, rowIndex ?? 0, cellIndex),
                    UI_FONT_BODY, false, false, true)
                }
              }
              .width(this.tableColumnWidths(b)[cellIndex])

              .alignItems(VerticalAlign.Top)
              .padding({ left: 10, right: 10, top: 7, bottom: 7 })
              .border({
                width: { left: cellIndex === 0 ? 1 : 0, right: 1, bottom: 1 },
                color: $r('app.color.border'),
              })
            }, (cellIndex: number) => `${b.seq}-${rowIndex ?? 0}-${cellIndex}`)
          }
          .width(this.tableContentWidth(b))
        }, (row: string[], rowIndex?: number) => `${b.seq}-r-${rowIndex ?? 0}`)
      }
      .width(this.tableContentWidth(b))
    }
    .width('100%')
    .onTouch((event: TouchEvent) => DrawerGesture.reserve(event))
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .align(Alignment.TopStart)

    .clipContent(ContentClipMode.CONTENT_ONLY)
    .onAreaChange((_previous: Area, area: Area): void => {
      const width = Number(area.width);
      if (this.tableViewports.get(b.seq) === width) return;
      this.tableWidths.delete(b);
      this.tableViewports.set(b.seq, width);
    })
  }


  @Builder
  inlineTokensText(
    tokens: InlineToken[], fontSize: string,
    heading: boolean, secondary: boolean, constrainToParent: boolean = false,
  ) {
    Text() {
      ForEach(this.prepareTokens(tokens), (t: InlineToken) => {
        if (t.kind === 'mention') {
        Span(t.value).fontColor(t.url === 'self' ? $r('app.color.chat_cta_text') : $r('sys.color.font_emphasize'))
          .fontWeight(t.url === 'plain' ? FontWeight.Regular : FontWeight.Medium)
          .fontSize(readingFont(fontSize, this.readingSize))
          .textBackgroundStyle({ color: t.url === 'self' ? $r('app.color.chat_cta') :
            t.url === 'plain' ? Color.Transparent : brandOverlay(SURFACE_SELECTED_OPACITY), radius: UI_RADIUS_XS })
      } else if (t.kind === 'code') {
          Span(t.value)
            .fontFamily('monospace')
            .fontColor($r('app.color.code_text'))
            .textBackgroundStyle({ color: $r('sys.color.comp_background_tertiary'), radius: 4 })
        } else if (t.kind === 'strong') {
          Span(t.value)
            .fontWeight(FontWeight.Bold)
        } else if (t.kind === 'emphasis') {
          Span(t.value)
            .fontStyle(FontStyle.Italic)
        } else if (t.kind === 'strikethrough') {
          Span(t.value)
            .decoration({ type: TextDecorationType.LineThrough })
        } else if (t.kind === 'math') {
          Span(latexToUnicodeApproximation(t.value))
            .fontFamily('serif')
            .fontStyle(FontStyle.Italic)
            .fontColor($r('app.color.code_text'))
        } else if (t.kind === 'link' && this.isSessionLink(normalizeMessageSessionLink(t.url))) {
          Span(this.sessionLabel(t))
            .fontColor(this.bodyColor)
            .textBackgroundStyle({ color: $r('app.color.bg_chip') })
            .decoration({ type: TextDecorationType.Underline })
            .onClick(() => this.openLink(normalizeMessageSessionLink(t.url)))
        } else if (t.kind === 'link' && this.isLocalLink(t.url)) {


          Span(t.value)
            .fontFamily('monospace')
            .fontColor($r('app.color.code_text'))
            .textBackgroundStyle({ color: $r('app.color.bg_chip') })
            .decoration({ type: TextDecorationType.Underline })
            .onClick(() => void this.openFile(t))
          .gesture(LongPressGesture().onAction((): void => {
            if (t.resultSession !== undefined) { void this.openFile(t); return; }
            if (this.isBrowseableLink(t.url)) this.onMenu(t.seq);
          }))
          .bindMenu(t.resultSession === undefined && this.menuId >= 0 && this.menuId === t.seq, this.fileActions(t.url),
            uiMenuOptions((): void => { if (this.menuId === t.seq) this.onMenu(-1); }))
        } else if (t.kind === 'link') {
          Span(t.value)
            .fontColor(this.bodyColor)
            .decoration({ type: TextDecorationType.Underline })
            .onClick(() => this.openLink(t.url))
        } else {
          Span(t.value)
        }
      }, (t: InlineToken) => `${t.seq}`)
    }
    .fontSize(readingFont(fontSize, this.readingSize))
    .lineHeight(fontSize === UI_FONT_CHAT_BODY ? readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize) : 0)
    .copyOption(this.blockCopyOption())
    .textSelectable(this.blockSelectionMode())
    .fontWeight(heading ? FontWeight.Medium : FontWeight.Regular)
    .fontColor(secondary ? $r('app.color.text_secondary') : this.bodyColor)
    .textAlign(TextAlign.Start)


    .width(constrainToParent ? '100%' : 'auto')
    .wordBreak(WordBreak.BREAK_WORD)
    .lineBreakStrategy(LineBreakStrategy.HIGH_QUALITY)
    .alignSelf(ItemAlign.Stretch)
  }

}
