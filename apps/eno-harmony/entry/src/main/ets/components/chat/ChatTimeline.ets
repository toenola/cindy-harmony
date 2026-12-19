import { ChatReactionBar } from './ChatReactions';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { bubbleColors } from '../../core/settings/UserBubble';
import { BubbleColors } from '../../core/settings/display';
import { DEFAULT_READING_SIZE, READING_SIZE_KEY, readingFont } from '../../core/settings/ReadingAppearance';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_RADIUS_CONTENT, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT,
  UI_TOUCH_TARGET_MIN } from '../UiKit';
import { ChatMentionSegment, chatMentionSegments } from '../../core/chat/groupCards';
import { CHAT_BROADCAST_DARK_OPACITY, SURFACE_SELECTED_OPACITY, UI_RADIUS_XS } from '../common/UiSurfaceTokens';
import { brandOverlay, UiCardSurface } from '../common/UiSurfaceModifiers';
import { chatCards, ChatCardView } from '../../core/chat/ChatCards';
import { ChatMessage, ChatMember, ChatBlock, ChatReaction, chatMessageText } from '../../core/chat/ChatModels';
import { chatQuotePreview } from '../../core/chat/ChatQuote';
import { chatActionStrings } from '../../core/chat/ChatStrings';
import { ChatStrings } from '../../core/chat/ChatStrings';

@Component
export struct ChatTimeline {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  author: (m: ChatMessage) => string = (m: ChatMessage): string => m.author.name;
  @Prop memberRevision: number = 0;
  @Prop members: ChatMember[] = [];
  @Prop viewerId: string = '';
  @StorageProp('cindyUserBubble') preference: string = 'default';
  @StorageProp('cindyColorMode') mode: number = -1;

  private colorsFor(message: ChatMessage): BubbleColors | null {
    return this.viewerId && this.viewerId === message.authorId && !message.deleted ?
      bubbleColors(this.preference, this.mode) : null;
  }

  @Prop locale: string = 'zh-CN';
  @Prop canReact: boolean = true;
  @Prop interactive: boolean = true;
  @Prop allowTopics: boolean = true;
  @Prop initialIndex: number = 0;
  @Prop @Watch('locate') targetMessage: string = '';
  private scroller: Scroller = new Scroller();
  private visible: Set<string> = new Set();
  onCard: (message: ChatMessage) => void = (_m: ChatMessage): void => {};
  onQuote: (message: ChatMessage) => void = (_m: ChatMessage): void => {};
  onAddReaction: (message: ChatMessage) => void = (_m: ChatMessage): void => {};
  onUserScroll: () => boolean = (): boolean => false;
  onViewport: (ids: string[], atEnd: boolean, first: number) => void = (_ids: string[], _atEnd: boolean, _first: number): void => {};
  private first: number = 0;
  private end: number = -1;
  private targetIndex(): number {
    return this.messages.findIndex((m: ChatMessage): boolean => m.id === this.targetMessage);
  }
  private locate(): void {
    const index = this.targetIndex();
    if (index >= 0) this.scroller.scrollToIndex(index, false, ScrollAlign.CENTER);
  }
  @Prop messages: ChatMessage[] = [];
  @Prop labels: ChatStrings = new ChatStrings();
  canLock: (message: ChatMessage) => boolean = (): boolean => false;
  toggleLock: (message: ChatMessage) => void = (): void => {};
  onTopic: (message: ChatMessage) => void = (_m: ChatMessage): void => {};
  onMention: (message: ChatMessage) => void = (_m: ChatMessage): void => {};
  onMedia: (id: string) => void = (_id: string): void => {};
  onDetails: (id: string, emoji: string) => void = (): void => {};
  onReact: (message: ChatMessage, reaction: ChatReaction) => void = (_m: ChatMessage, _r: ChatReaction): void => {};
  private segments(message: ChatMessage): ChatMentionSegment[] {
    if (message.deleted) return [{ text: this.labels.removed, tone: 'text' }];
    const result: ChatMentionSegment[] = [];
    message.content.forEach((block: ChatBlock, index: number) => {
      if (index) result.push({ text: '\n', tone: 'text' });
      if (block.namespace === 'cindy.quote') {
        result.push({ text: chatQuotePreview(block, this.messages, this.labels.removed), tone: 'text' });
      } else {
        const text = block.text ?? block.fallback ?? block.caption ?? '';
        if (this.interactive) result.push(...chatMentionSegments(text, message, this.members, this.viewerId));
        else result.push({ text, tone: 'text' });
      }
    });
    return result;
  }

  build() {
    List({ space: UI_SPACE_PAGE, scroller: this.scroller, initialIndex: this.targetIndex() >= 0 ? this.targetIndex() : this.initialIndex }) {
      ForEach(this.messages, (message: ChatMessage) => {
        ListItem() {
          Column({ space: UI_SPACE_INLINE }) {
            Text(this.author(message)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
              .gesture(LongPressGesture({ repeat: false }).onAction((): void => this.onMention(message)))
            Text() {
              ForEach(this.segments(message), (part: ChatMentionSegment) => {
                if (part.tone === 'text') {
                  Span(part.text)
                } else if (part.tone === 'plain') {
                  Span(part.text).fontColor($r('sys.color.font_emphasize'))
                } else {
                  Span(part.text).fontWeight(FontWeight.Medium)
                    .fontColor(part.tone === 'self' ? $r('app.color.chat_cta_text') : $r('sys.color.font_emphasize'))
                    .textBackgroundStyle({ color: part.tone === 'self' ? $r('app.color.chat_cta') :
                      brandOverlay(this.mode === 0 ? CHAT_BROADCAST_DARK_OPACITY : SURFACE_SELECTED_OPACITY),
                      radius: UI_RADIUS_XS })
                }
              })
            }.fontSize(readingFont(UI_FONT_BODY, this.readingSize))
              .fontColor(this.colorsFor(message)?.foreground ?? $r('app.color.text_primary'))
              .backgroundColor(this.colorsFor(message)?.background ?? Color.Transparent)
              .padding(this.colorsFor(message) ? UI_SPACE_GROUP : 0).borderRadius(UI_RADIUS_CONTENT).copyOption(CopyOptions.LocalDevice).width('100%')
            if (!message.deleted) {
              ForEach(chatCards(message), (card: ChatCardView) => {
                Column({ space: UI_SPACE_TIGHT }) {
                  Text(card.title).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary')).maxLines(3)
                  if (card.summary) { Text(card.summary).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')) }
                }.width('100%').padding(UI_SPACE_GROUP).attributeModifier(new UiCardSurface(false, true))
                .onClick((): void => this.onCard(message))
              }, (card: ChatCardView): string => card.key)
              ForEach(message.content.filter((block: ChatBlock): boolean => block.type === 'media' && !!block.mediaId), (block: ChatBlock) => {
                UiActionButton({ label: block.caption ?? this.labels.message, compact: true, kind: UiActionKind.Primary,
                  onAction: (): void => this.onMedia(block.mediaId ?? '') })
              }, (block: ChatBlock): string => block.mediaId ?? '')
              if (message.reactions?.length && this.interactive) {
                ChatReactionBar({ reactions: message.reactions,
                  onToggle: (reaction: ChatReaction) => { if (this.canReact) this.onReact(message, reaction); },
                  onDetails: (emoji: string) => this.onDetails(message.id, emoji) })
              }
              if (this.interactive) { Flex({ wrap: FlexWrap.Wrap }) {
                if (message.locked) {
                  Text($r('app.string.link162_lockedBadge')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
                    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
                }
                if (this.canLock(message)) {
                  UiActionButton({ label: message.locked ? $r('app.string.link162_unlockTopic') : $r('app.string.link162_lockTopic'),
                    compact: true, onAction: (): void => this.toggleLock(message) })
                }
                if (this.allowTopics) {
                  UiActionButton({ label: `${this.labels.topic}${message.replyCount ? ` · ${message.replyCount}` : ''}`, compact: true,
                    onAction: (): void => this.onTopic(message) })
                }
                UiActionButton({ label: chatActionStrings(this.locale).quote, compact: true, onAction: (): void => this.onQuote(message) })
                if (this.canReact) {
                  UiActionButton({ label: chatActionStrings(this.locale).react, compact: true, onAction: (): void => this.onAddReaction(message) })
                }
              }.width('100%') }
            }
          }.alignItems(HorizontalAlign.Start).width('100%').padding(UI_SPACE_GROUP)
          .border({ width: this.targetMessage === message.id ? 1 : 0, color: $r('app.color.accent') })
        }.onVisibleAreaChange([0, 0.5, 1], (visible: boolean, ratio: number): void => {
          if (visible && ratio >= 0.5) this.visible.add(message.id); else this.visible.delete(message.id);
          this.onViewport(Array.from(this.visible), this.end >= this.messages.length - 1, this.first);
        })
      }, (message: ChatMessage): string => JSON.stringify([message, this.memberRevision, this.canLock(message), this.author(message), this.viewerId, this.canReact, this.preference, this.mode, this.locale, this.targetMessage === message.id]))
    }.onScrollIndex((start: number, end: number): void => { this.first = start; this.end = end; this.onViewport(Array.from(this.visible), end >= this.messages.length - 1, start); })
    .onWillScroll((_offset: number, _state: ScrollState, source: ScrollSource): void => {
      const user = source === ScrollSource.DRAG || source === ScrollSource.SCROLL_BAR || source === ScrollSource.OTHER_USER_INPUT;
      if (user && this.onUserScroll() && this.end >= this.messages.length - 1) {
        this.onViewport(Array.from(this.visible), true, this.first);
      }
    })
    .width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
  }
}
