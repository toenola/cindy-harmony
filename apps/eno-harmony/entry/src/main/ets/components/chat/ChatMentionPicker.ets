import { uiAccessibleString } from '../common/UiAccessibility';
import { UiActionButton } from '../common/UiActions';
import { UiListRow } from '../common/UiList';
import { DrawerGesture } from '../common/TaskDrawer';
import { FloatingGlassList } from '../common/UiSurfaceModifiers';
import { GROUP_MENTION_PICKER_HEIGHT } from '../common/UiSurfaceTokens';
import { UI_SPACE_INLINE, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from '../UiKit';
import type { GroupMentionOption } from '../../core/chat/groupMentionPicker';

function mentionHint(hint: string): Resource | undefined {
  switch (hint) {
    case 'all': return $r('app.string.g2_mention_all_hint');
    case 'assistant': return $r('app.string.g2_mention_group_buddy');
    case 'ownBuddy': return $r('app.string.g2_mention_my_buddy');
    case 'buddy': return $r('app.string.g2_mention_buddy');
    case 'owner': return $r('app.string.g2_role_owner');
    case 'admin': return $r('app.string.g2_role_admin');
    case 'thread': return $r('app.string.g2_mention_in_thread');
    case 'recent': return $r('app.string.g2_mention_recent');
    default: return undefined;
  }
}

@Component
export struct ChatMentionPicker {
  @Prop options: GroupMentionOption[] = [];
  @Prop topGap: number = 0;
  @Prop availableHeight: number = 0;
  @Prop @Watch('queryChanged') query: string = '';
  onPick: (option: GroupMentionOption) => void = (): void => {};
  private scroller: Scroller = new Scroller();

  private queryChanged(): void { this.scroller.scrollTo({ xOffset: 0, yOffset: 0 }); }

  private gap(): number { return Math.max(0, Math.min(this.topGap, this.availableHeight)); }

  private listHeight(): number {
    return Math.max(0, Math.min(GROUP_MENTION_PICKER_HEIGHT, this.availableHeight - this.topGap));
  }

  private strip(): boolean {
    return this.options.length > 1 && this.listHeight() < 2 * UI_TOUCH_TARGET_MIN;
  }

  private stripLabel(option: GroupMentionOption): string {
    const hint = ['all', 'assistant', 'ownBuddy'].includes(option.hint)
      ? uiAccessibleString(this.getUIContext(), mentionHint(option.hint)) : '';
    return hint ? option.label + ' · ' + hint : option.label;
  }

  build() {
    if (this.options.length) {
      Scroll(this.scroller) {
        if (this.strip()) {
          Row() {
            ForEach(this.options, (option: GroupMentionOption) => {
              UiActionButton({ compact: true, label: this.stripLabel(option), onAction: (): void => this.onPick(option) })
            }, (option: GroupMentionOption): string => JSON.stringify([option.id, option.label, option.hint]))
          }.padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
          .onTouch((event: TouchEvent) => DrawerGesture.reserve(event))
        } else {
          Column() {
            ForEach(this.options, (option: GroupMentionOption) => {
              if (option.dividerBefore) {
                Divider().color($r('app.color.border')).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
              }
              UiListRow({ label: option.label, value: mentionHint(option.hint), onRowClick: (): void => this.onPick(option) })
            }, (option: GroupMentionOption): string => JSON.stringify([option.id, option.label, option.hint, option.dividerBefore]))
          }.width('100%')
        }
      }.scrollable(this.strip() ? ScrollDirection.Horizontal : ScrollDirection.Vertical)
        .align(this.strip() ? Alignment.Start : Alignment.Top)
        .scrollBar(this.strip() ? BarState.Off : BarState.Auto)
        .constraintSize({ maxHeight: this.listHeight() }).width('100%').margin({ top: this.gap() })
        .attributeModifier(new FloatingGlassList())
    }
  }
}
