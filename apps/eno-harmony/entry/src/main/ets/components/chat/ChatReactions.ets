import { ChatReaction } from '../../core/chat/ChatModels';
import { ChatReactor, CHAT_REACTORS_LIMIT } from '../../core/chat/ChatServerApi';
import { GlassCard } from '../common/GlassCard';
import { GlassListDivider } from '../common/GlassListDivider';
import { UiSheetActionRow } from '../common/UiOverlay';
import { UiPaneSheet, UiPaneSheetDetent } from '../common/UiPaneSheet';
import { brandOverlay, surfaceSelectionFill } from '../common/UiSurfaceModifiers';
import { CHAT_REACTION_SIZE, CHAT_REACTION_INSET, CHAT_REACTION_BORDER_OPACITY,
  LOCAL_STATUS_BORDER_WIDTH, UI_RADIUS_CAPSULE } from '../common/UiSurfaceTokens';
import { UI_FONT_BODY, UI_FONT_SECONDARY, UI_SPACE_TIGHT, UI_SPACE_INLINE, UI_SPACE_GROUP, UI_SPACE_PAGE,
  UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
struct ReactionChip {
  @Prop emoji: string = '';
  @Prop count: number = 0;
  @Prop selected: boolean = false;
  onTap: () => void = (): void => {};
  onHold: () => void = (): void => {};

  build() {
    Row({ space: UI_SPACE_TIGHT }) {
      if (this.emoji) {
        Text(this.emoji).fontSize(UI_FONT_BODY)
      }
      Text(this.emoji ? String(this.count) : `+${this.count}`).fontSize(UI_FONT_SECONDARY)
        .fontColor(this.selected ? $r('sys.color.font_emphasize') : $r('app.color.text_secondary'))
    }
    .constraintSize({ minHeight: CHAT_REACTION_SIZE })
    .padding({ left: CHAT_REACTION_INSET, right: CHAT_REACTION_INSET })
    .backgroundColor(this.selected ? surfaceSelectionFill(true) : $r('app.color.bg_chip'))
    .border({ radius: UI_RADIUS_CAPSULE, width: LOCAL_STATUS_BORDER_WIDTH,
      color: this.selected ? brandOverlay(CHAT_REACTION_BORDER_OPACITY) : Color.Transparent })
    .accessibilityGroup(true)
    .accessibilityText(this.emoji ? $r('app.string.v165_reaction_badgeLabel', this.emoji, this.count) :
      $r('app.string.v165_reaction_moreLabel', this.count))
    .gesture(GestureGroup(GestureMode.Exclusive,
      LongPressGesture({ repeat: false }).onAction(() => this.onHold()),
      TapGesture().onAction(() => this.onTap())))
  }
}

@Component
export struct ChatReactionBar {
  @Prop reactions: ChatReaction[] = [];
  onToggle: (reaction: ChatReaction) => void = (): void => {};
  onDetails: (emoji: string) => void = (): void => {};

  build() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.reactions.length > 4 ? this.reactions.slice(0, 3) : this.reactions, (reaction: ChatReaction) => {
        ReactionChip({ emoji: reaction.emoji, count: reaction.count, selected: reaction.me,
          onTap: () => this.onToggle(reaction), onHold: () => this.onDetails(reaction.emoji) })
          .margin({ right: UI_SPACE_INLINE, bottom: UI_SPACE_TIGHT })
      })
      if (this.reactions.length > 4) {
        ReactionChip({ count: this.reactions.length - 3, onTap: () => this.onDetails(this.reactions[0].emoji) })
      }
    }.width('100%')
  }
}

@Component
export struct ChatReactionSheet {
  @Prop @Watch('syncSelection') messageId: string = '';
  @Prop @Watch('syncSelection') reactions: ChatReaction[] = [];
  @Prop viewerId: string = '';
  @Prop interactive: boolean = true;
  @State emoji: string = '';
  @State private rows: ChatReactor[] = [];
  @State private loading: boolean = false;
  @State private failed: boolean = false;
  private generation: number = 0;
  private selection: string = '';
  load: (emoji: string, current: () => boolean) => Promise<ChatReactor[]> = async () => [];
  onClose: () => void = (): void => {};
  onToggle: (reaction: ChatReaction) => void = (): void => {};

  aboutToAppear(): void { this.syncSelection(); }
  aboutToDisappear(): void { this.generation++; this.selection = ''; }

  private selected(): ChatReaction {
    return this.reactions.find((item: ChatReaction) => item.emoji === this.emoji) ?? this.reactions[0];
  }

  private syncSelection(): void {
    if (!this.reactions.length) {
      this.onClose();
      return;
    }
    const reaction = this.selected();
    this.emoji = reaction.emoji;
    const key = JSON.stringify([this.messageId, reaction.emoji]);
    if (this.selection === key) return;
    this.selection = key;
    void this.read();
  }

  private async read(): Promise<void> {
    const generation = ++this.generation;
    const current = (): boolean => generation === this.generation;
    this.rows = [];
    this.failed = false;
    this.loading = true;
    try {
      const rows = await this.load(this.emoji, current);
      if (current()) this.rows = rows;
    } catch (_) {
      if (current()) this.failed = true;
    } finally {
      if (current()) this.loading = false;
    }
  }

  @Builder
  member(row: ChatReactor) {
    Row({ space: UI_SPACE_GROUP }) {
      Text(Array.from(row.name)[0] ?? '?').fontSize(UI_FONT_BODY)
        .fontColor($r('sys.color.font_emphasize')).textAlign(TextAlign.Center)
        .width(CHAT_REACTION_SIZE).height(CHAT_REACTION_SIZE)
        .borderRadius(UI_RADIUS_CAPSULE).backgroundColor($r('app.color.bg_chip'))
      Text(row.name || $r('app.string.v165_reaction_unknownMember')).fontSize(UI_FONT_BODY)
        .fontColor($r('app.color.text_primary')).layoutWeight(1)
      if (row.id === this.viewerId) {
        Text($r('app.string.v165_reaction_you'))
          .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      }
    }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
  }

  @Builder
  private contents() {
    if (this.reactions.length) {
      Column({ space: UI_SPACE_GROUP }) {
        Scroll() {
          Row({ space: UI_SPACE_INLINE }) {
            ForEach(this.reactions, (reaction: ChatReaction) => {
              ReactionChip({ emoji: reaction.emoji, count: reaction.count, selected: this.emoji === reaction.emoji,
                onTap: () => { this.emoji = reaction.emoji; this.syncSelection(); } })
            })
          }.constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start)
        if (this.interactive) {
          UiSheetActionRow({ label: this.selected().me ? $r('app.string.v165_reaction_removeMine') :
            $r('app.string.v165_reaction_addMine', this.emoji),
            symbol: this.selected().me ? $r('sys.symbol.minus_circle') : $r('sys.symbol.plus_circle'),
            onAction: () => { this.onToggle(this.selected()); this.onClose(); } })
        }
        if (this.loading) {
          LoadingProgress().width(CHAT_REACTION_SIZE).height(CHAT_REACTION_SIZE)
        } else if (this.failed) {
          Text($r('app.string.v165_reaction_loadReactorsFailed')).fontColor($r('app.color.text_secondary'))
        } else if (this.rows.length) {
          GlassCard() {
            ForEach(this.rows, (row: ChatReactor, index: number) => {
              if (index > 0) {
                GlassListDivider({ start: UI_SPACE_PAGE + CHAT_REACTION_SIZE + UI_SPACE_GROUP })
              }
              this.member(row)
            })
          }
          if (this.rows.length === CHAT_REACTORS_LIMIT && this.selected().count > this.rows.length) {
            Text(this.selected().count - this.rows.length === 1 ? $r('app.string.v165_reaction_remaining_one', 1) :
              $r('app.string.v165_reaction_remaining_other', this.selected().count - this.rows.length))
              .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          }
        }
      }.width('100%').padding(UI_SPACE_PAGE)
    }
  }

  build() {
    UiPaneSheet({ heading: $r('app.string.v165_reaction_detailsTitle'), detent: UiPaneSheetDetent.Medium,
      canExpand: true, onRequestClose: this.onClose, content: (): void => this.contents() })
  }
}
