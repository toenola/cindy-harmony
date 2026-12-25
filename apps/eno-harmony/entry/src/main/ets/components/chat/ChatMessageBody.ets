import { pasteboard } from '@kit.BasicServicesKit';
import { AppServices } from '../../core/AppServices';
import { ChatMentionSegment, parseBotGroupAttachmentLinkHref } from '../../core/chat/groupCards';
import { InlineToken, MdBlock, parseMarkdown } from '../../core/messages/MarkdownParser';
import { RenderRichPart, buildRichParts } from '../../core/messages/MessageRender';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { MessageContent } from '../MessageContent';
import { UI_FONT_CAPTION } from '../UiKit';
import { openPrLink } from '../SessionPrLinks';

@Component
export struct ChatMessageBody {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @Prop content: string = '';
  @Prop messageKey: string = '';
  @Prop rich: boolean = false;
  @Prop plain: boolean = false;
  @Prop availableWidth: number = 0;
  @Prop canSend: boolean = false;
  @Prop bodyColor: ResourceColor = $r('app.color.text_primary');
  mentions: (text: string) => ChatMentionSegment[] = (): ChatMentionSegment[] => [];
  onPublicImage: (url: string, gallery: string[]) => void = () => {};
  onAttachmentLink: (id: string) => void = () => {};
  onDiagram: (source: string) => void = () => {};
  onSend: (text: string, id: string) => Promise<boolean> = async (): Promise<boolean> => false;

  private parsedText: string = '';
  private parsedRich: boolean = false;
  private parsedPlain: boolean = false;
  private parsedBlocks: MdBlock[] = [];
  private parsedParts: RenderRichPart[] = [];
  private blocks(): MdBlock[] {
    if (this.parsedText !== this.content || this.parsedRich !== this.rich || this.parsedPlain !== this.plain) {
      this.parsedText = this.content;
      this.parsedRich = this.rich;
      this.parsedPlain = this.plain;
      this.parsedParts = this.rich && !this.plain ? buildRichParts(this.messageKey, this.content, false) : [];
      this.parsedBlocks = this.plain ? this.literalBlocks() :
        this.parsedParts.length ? [] : parseMarkdown(this.content, !this.rich);
    }
    return this.parsedBlocks;
  }

  private literalBlocks(): MdBlock[] {
    const block = new MdBlock();
    block.type = 'paragraph';
    block.text = this.content;
    const token = new InlineToken();
    token.kind = 'text';
    token.value = this.content;
    block.inlineTokens = [token];
    return [block];
  }

  @Builder
  publicImage(token: InlineToken, gallery: () => string[]) {
    if (this.parts().length > 0 && /^https:\/\//i.test(token.url)) {
      Image(token.url).width(token.width > 0 ? Math.min(token.width, 260) : 220)
        .aspectRatio(token.width > 0 && token.height > 0 ? token.width / token.height : 4 / 3)
        .constraintSize({ maxWidth: '100%' }).objectFit(ImageFit.Contain)
        .accessibilityText(token.value).onClick((): void => this.onPublicImage(token.url, gallery().filter((url: string): boolean => /^https:\/\//i.test(url))))
    } else {
      Text(token.value ? '[' + token.value + ']' : $r('app.string.v133_process_image'))
        .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
        .fontColor($r('app.color.text_secondary')).textSelectable(TextSelectableMode.UNSELECTABLE)
    }
  }

  private parts(): RenderRichPart[] {
    this.blocks();
    return this.parsedParts;
  }

  private prepareTokens(tokens: InlineToken[]): InlineToken[] {
    const result: InlineToken[] = [];
    for (const token of tokens) {
      if (token.kind !== 'text' && token.kind !== 'strong') { result.push(token); continue; }
      const parts = this.mentions(token.value);
      if (!parts.some((part: ChatMentionSegment): boolean => part.tone !== 'text')) { result.push(token); continue; }
      parts.forEach((part: ChatMentionSegment, i: number): void => {
        const view = new InlineToken();
        view.seq = -(token.seq * 10000 + i + 1);
        view.kind = part.tone === 'text' ? token.kind : 'mention';
        view.value = part.text;
        view.url = part.tone;
        result.push(view);
      });
    }
    return result;
  }

  build() {
    MessageContent({
      blocks: this.blocks(), parts: this.parts(), readingSize: this.readingSize, selectable: false,
      allowBlockSelection: false, initialTableWidth: this.availableWidth,
      inlineImage: (token: InlineToken, gallery: () => string[]): void => this.publicImage(token, gallery),
      constrainToParent: this.blocks().some((block: MdBlock): boolean => block.type === 'table'),
      messageKey: this.messageKey, stateKey: AppServices.instance.auth.cacheAccountId + ':' + this.messageKey,
      bodyColor: this.bodyColor, sendEnabled: this.canSend, onSend: this.onSend,
      prepareTokens: (tokens: InlineToken[]): InlineToken[] => this.prepareTokens(tokens),
      onDiagram: this.onDiagram,
      openLink: (url: string): void => {
        const id = parseBotGroupAttachmentLinkHref(url);
        if (id) this.onAttachmentLink(id);
        else if (/^https?:\/\//i.test(url)) openPrLink(this.getUIContext(), url);
      },
      onCopy: (text: string): void => {
        void pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text));
      },
    })
  }
}
