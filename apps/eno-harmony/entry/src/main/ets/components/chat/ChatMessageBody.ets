import { UiListRow } from '../common/UiList';
import { ChatBlock } from '../../core/chat/ChatModels';
import { ChatPlugins, pluginBubble } from '../../core/chat/ChatPlugins';
import { SharePlugin, groupPluginPresentation } from '../../core/chat/groupCards';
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
  @Prop diagramsActive: boolean = true;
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

  @Prop pluginBlocks: ChatBlock[] = [];
  @State private plugins: SharePlugin[] = [];
  @State private deniedScope: string = '';
  @State private pluginRetry: boolean = false;
  @State private caption?: string = undefined;
  @State private expandedPlugin: string = '';
  private revision: number = 0;

  aboutToAppear(): void {
    if (this.pluginBlocks.length || this.content.includes('/s/') || this.content.includes('[[cindy:org-plugin:')) {
      void this.resolvePlugins();
    }
  }

  aboutToDisappear(): void { this.revision++; }

  private async resolvePlugins(): Promise<void> {
    const ticket = ++this.revision;
    this.pluginRetry = false;
    this.deniedScope = '';
    const preview = pluginBubble(this.content, this.pluginBlocks);
    if (!preview.id && !preview.urls.length) return;
    const app = AppServices.instance;
    const epoch = app.auth.sessionEpoch;
    const reader = new ChatPlugins(app.auth);
    const items: SharePlugin[] = [];
    const links: Record<string, Object>[] = [];
    if (preview.id) {
      this.caption = preview.caption;
      const item = await reader.preview(preview.scope, preview.id, '');
      if (ticket !== this.revision || epoch !== app.auth.sessionEpoch) return;
      if (item) {
        items.push(item);
      } else if (item === null) this.deniedScope = preview.scope;
      else this.pluginRetry = true;
    }
    for (const url of preview.urls) {
      const item = await reader.preview('public', '', url).catch((): null => null);
      if (ticket !== this.revision || epoch !== app.auth.sessionEpoch) return;
      if (!item) continue;
      const link: Record<string, Object> = { 'url': url };
      links.push(link);
      if (!items.some((row: SharePlugin): boolean => row.pluginId === item.pluginId)) items.push(item);
    }
    if (links.length) this.caption = groupPluginPresentation(this.caption ?? this.content, undefined, links)?.caption;
    this.plugins = items;
  }

  private parsedText: string = '';
  private parsedRich: boolean = false;
  private parsedPlain: boolean = false;
  private parsedBlocks: MdBlock[] = [];
  private parsedParts: RenderRichPart[] = [];
  private blocks(): MdBlock[] {
    if (this.parsedText !== (this.caption ?? this.content) || this.parsedRich !== this.rich || this.parsedPlain !== this.plain) {
      this.parsedText = (this.caption ?? this.content);
      this.parsedRich = this.rich;
      this.parsedPlain = this.plain;
      this.parsedParts = this.rich && !this.plain ? buildRichParts(this.messageKey, (this.caption ?? this.content), false) : [];
      this.parsedBlocks = this.plain ? this.literalBlocks() :
        this.parsedParts.length ? [] : parseMarkdown((this.caption ?? this.content), !this.rich);
    }
    return this.parsedBlocks;
  }

  private literalBlocks(): MdBlock[] {
    const block = new MdBlock();
    block.type = 'paragraph';
    block.text = (this.caption ?? this.content);
    const token = new InlineToken();
    token.kind = 'text';
    token.value = (this.caption ?? this.content);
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
    Column() {
      if (this.caption ?? this.content) {
        this.messageText()
      }
      if (this.deniedScope) {
        UiListRow({ label: this.deniedScope === 'organization' ? $r('app.string.v171_organizationPluginDenied') :
          $r('app.string.v171_pluginNotFound') })
      } else if (this.pluginRetry) {
        UiListRow({ label: $r('app.string.vh_retry'), onRowClick: (): void => { void this.resolvePlugins(); } })
      }
      ForEach(this.plugins, (item: SharePlugin) => {
        UiListRow({ label: item.name, detail: item.description, detailLines: this.expandedPlugin === item.pluginId ? 100 : 2,
          value: $r('app.string.v171_pluginDetails'), onRowClick: (): void => {
            this.expandedPlugin = this.expandedPlugin === item.pluginId ? '' : item.pluginId;
          } })
      }, (item: SharePlugin): string => item.pluginId)
    }.alignItems(HorizontalAlign.Start)
  }

  @Builder
  private messageText() {
    MessageContent({ diagramsActive: this.diagramsActive,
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
