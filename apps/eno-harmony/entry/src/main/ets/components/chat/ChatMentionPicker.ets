import { UiListRow } from '../common/UiList';
import { FloatingGlassList } from '../common/UiSurfaceModifiers';
import { GROUP_MENTION_PICKER_HEIGHT } from '../common/UiSurfaceTokens';
import { UI_SPACE_PAGE } from '../UiKit';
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
  @Prop @Watch('queryChanged') query: string = '';
  onPick: (option: GroupMentionOption) => void = (): void => {};
  private scroller: Scroller = new Scroller();

  private queryChanged(): void { this.scroller.scrollEdge(Edge.Top); }

  build() {
    if (this.options.length) {
      Scroll(this.scroller) {
        Column() {
          ForEach(this.options, (option: GroupMentionOption) => {
            if (option.dividerBefore) {
              Divider().color($r('app.color.border')).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
            }
            UiListRow({ label: option.label, value: mentionHint(option.hint), onRowClick: (): void => this.onPick(option) })
          }, (option: GroupMentionOption): string => JSON.stringify([option.id, option.label, option.hint, option.dividerBefore]))
        }.width('100%')
      }.constraintSize({ maxHeight: GROUP_MENTION_PICKER_HEIGHT }).width('100%').margin({ top: this.topGap })
        .attributeModifier(new FloatingGlassList())
    }
  }
}
