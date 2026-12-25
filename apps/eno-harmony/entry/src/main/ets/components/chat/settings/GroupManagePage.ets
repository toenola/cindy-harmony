import { ChatJoinSettings } from '../ChatJoinSettings';
import { ChatSlowmode } from '../ChatSlowmode';
import { UI_FONT_BODY, UI_SPACE_PAGE } from '../../UiKit';
import { GlassListDivider } from '../../common/GlassListDivider';
import { UiCard, UiListGroup, UiListRow } from '../../common/UiList';
import { GROUP_HINT_LINES, GroupChoice, GroupChoiceRow, GroupNote } from './GroupSettingsRows';
import { GroupSettingsData, GroupSettingsInput } from './GroupSettingsModel';

const TOPIC_POST_CHOICES: GroupChoice[] = [
  { id: 'all', label: $r('app.string.group169_topic_post_all') },
  { id: 'managers', label: $r('app.string.group169_topic_post_managers') },
];
const REPLY_CHOICES: GroupChoice[] = [
  { id: 'mentioned', label: $r('app.string.group169_reply_mentioned') },
  { id: 'all', label: $r('app.string.group169_reply_all') },
];
const SPEAKING_CHOICES: GroupChoice[] = [
  { id: 'auto', label: $r('app.string.group169_speaking_auto') },
  { id: 'sequential', label: $r('app.string.group169_speaking_sequential') },
];

@Component
export struct GroupManagePage {
  @Require @Prop data: GroupSettingsData;
  @Prop busy: boolean = false;
  onEdit: () => void = (): void => {};
  onOpenRequests: () => void = (): void => {};
  onUpdate: (input: GroupSettingsInput) => void = (): void => {};
  onTopicMode: (topicMode: boolean) => void = (): void => {};
  onArchive: (archive: boolean) => void = (): void => {};

  private editable(): boolean { return this.data.writable && !this.busy; }

  private replyHint(): Resource {
    if (this.data.responseMode !== 'all') return $r('app.string.group169_reply_mentioned_note');
    if (this.data.topicMode) return $r('app.string.group169_reply_topic_note');
    return this.data.singleSpeaker ? $r('app.string.group169_reply_queue_note') : $r('app.string.group169_reply_note');
  }

  private toggle(field: string, value: boolean): void {
    const input: GroupSettingsInput = {};
    input[field] = value;
    this.onUpdate(input);
  }

  @Builder
  private topics() {
    UiListGroup({ heading: $r('app.string.group169_topic_mode') }) {
      UiListRow({ label: $r('app.string.group169_topic_mode'), detail: $r('app.string.group169_topic_mode_hint'), detailLines: GROUP_HINT_LINES,
        switchValue: this.data.topicMode, rowEnabled: this.editable(),
        onRowClick: (): void => this.onTopicMode(!this.data.topicMode) })
      if (this.data.topicMode) {
        GlassListDivider({ start: UI_SPACE_PAGE })
        GroupChoiceRow({ label: $r('app.string.group169_topic_post'), detail: this.data.topicPostPermission === 'managers' ?
          $r('app.string.group169_topic_post_managers_hint') : $r('app.string.group169_topic_post_all_hint'),
          current: this.data.topicPostPermission, options: TOPIC_POST_CHOICES,
          rowEnabled: this.editable(), onChoose: (id: string): void => this.onUpdate({ 'topicPostPermission': id }) })
        if (this.data.support.slowmode) {
          GlassListDivider({ start: UI_SPACE_PAGE })
          ChatSlowmode({ label: $r('app.string.link162_topicPostSlowmode'), detail: $r('app.string.group169_slow_topic_hint'),
            busy: !this.editable(), seconds: this.data.topicPostSlowmodeSeconds,
            change: (seconds: number): void => this.onUpdate({ 'topicPostSlowmodeSeconds': seconds }) })
          GlassListDivider({ start: UI_SPACE_PAGE })
          ChatSlowmode({ label: $r('app.string.link162_topicReplySlowmode'), detail: $r('app.string.group169_slow_reply_hint'),
            busy: !this.editable(), seconds: this.data.slowmodeSeconds,
            change: (seconds: number): void => this.onUpdate({ 'slowmodeSeconds': seconds }) })
        }
      }
    }
  }

  private messageInterval(): boolean { return this.data.support.slowmode && !this.data.topicMode; }

  @Builder
  private memberPermissions() {
    if (this.messageInterval() || this.data.support.memberInvites || this.data.support.memberMentionAll) {
      UiListGroup({ heading: $r('app.string.group169_member_permissions') }) {
        if (this.messageInterval()) {
          ChatSlowmode({ label: $r('app.string.group169_slow_message'), detail: $r('app.string.group169_slow_message_hint'),
            busy: !this.editable(), seconds: this.data.slowmodeSeconds,
            change: (seconds: number): void => this.onUpdate({ 'slowmodeSeconds': seconds }) })
        }
        if (this.messageInterval() && this.data.support.memberInvites) { GlassListDivider({ start: UI_SPACE_PAGE }) }
        if (this.data.support.memberInvites) {
          UiListRow({ label: $r('app.string.group169_member_invites'), switchValue: this.data.allowMemberInvites, rowEnabled: this.editable(),
            detail: $r('app.string.group169_member_invites_hint'), detailLines: GROUP_HINT_LINES,
            onRowClick: (): void => this.toggle('allowMemberInvites', !this.data.allowMemberInvites) })
        }
        if ((this.messageInterval() || this.data.support.memberInvites) && this.data.support.memberMentionAll) {
          GlassListDivider({ start: UI_SPACE_PAGE })
        }
        if (this.data.support.memberMentionAll) {
          UiListRow({ label: $r('app.string.group169_member_mention_all'), switchValue: this.data.allowMemberMentionAll, rowEnabled: this.editable(),
            detail: $r('app.string.group169_member_mention_all_hint'), detailLines: GROUP_HINT_LINES,
            onRowClick: (): void => this.toggle('allowMemberMentionAll', !this.data.allowMemberMentionAll) })
        }
      }
    }
  }

  @Builder
  private replies() {
    UiListGroup({ heading: $r('app.string.group169_replies') }) {
      if (this.data.support.assistant) {
        UiListRow({ label: $r('app.string.group169_assistant'), detail: $r('app.string.group169_assistant_hint'), detailLines: GROUP_HINT_LINES,
          switchValue: this.data.assistantEnabled, rowEnabled: this.data.assistantWritable && !this.busy,
          onRowClick: (): void => this.toggle('assistant', !this.data.assistantEnabled) })
        GlassListDivider({ start: UI_SPACE_PAGE })
      }
      GroupChoiceRow({ label: $r('app.string.group169_reply_mode'), detail: this.replyHint(), current: this.data.responseMode,
        options: REPLY_CHOICES, rowEnabled: this.editable(), onChoose: (id: string): void => this.onUpdate({ 'responseMode': id }) })
      if (this.data.support.replyInThread && !this.data.topicMode) {
        GlassListDivider({ start: UI_SPACE_PAGE })
        UiListRow({ label: $r('app.string.group169_reply_thread'), detail: $r('app.string.group169_reply_thread_hint'), detailLines: GROUP_HINT_LINES,
          switchValue: this.data.replyInThread, rowEnabled: this.editable(),
          onRowClick: (): void => this.toggle('botReplyInThread', !this.data.replyInThread) })
      }
      if (this.data.support.mentionAllBots && this.data.owner) {
        GlassListDivider({ start: UI_SPACE_PAGE })
        UiListRow({ label: $r('app.string.group169_mention_bots'), detail: $r('app.string.group169_mention_bots_hint'), detailLines: GROUP_HINT_LINES,
          switchValue: this.data.allowMentionAllBots, rowEnabled: this.editable(),
          onRowClick: (): void => this.toggle('allowMentionAllBots', !this.data.allowMentionAllBots) })
      }
      if (this.data.support.speakingMode) {
        GlassListDivider({ start: UI_SPACE_PAGE })
        GroupChoiceRow({ label: $r('app.string.group169_speaking'), detail: this.data.speakingMode === 'sequential' ?
          $r('app.string.group169_speaking_sequential_note') : $r('app.string.group169_speaking_auto_note'),
          current: this.data.speakingMode, options: SPEAKING_CHOICES,
          rowEnabled: this.editable(), onChoose: (id: string): void => this.onUpdate({ 'speakingMode': id }) })
      }
    }
  }

  build() {
    Column({ space: UI_SPACE_PAGE }) {
      if (this.data.archived) {
        UiCard() {
          Text($r('app.string.group169_archived')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_secondary'))
        }
        if (this.data.support.restore) {
          UiListGroup({ heading: '', headingHidden: true }) {
            UiListRow({ label: $r('app.string.group169_unarchive'), detail: $r('app.string.group169_unarchive_hint'),
              detailLines: GROUP_HINT_LINES, rowEnabled: this.data.online && !this.busy,
              onRowClick: (): void => this.onArchive(false) })
          }
        }
      } else {
        if (this.data.support.rename && !this.data.support.about) {
          UiListGroup({ heading: '', headingHidden: true }) {
            UiListRow({ label: $r('app.string.group169_name'), value: this.data.name, showChevron: true, rowEnabled: this.editable(),
              onRowClick: (): void => this.onEdit() })
          }
        }
        if (this.data.support.joinControl && this.data.joinPolicy) {
          ChatJoinSettings({ policy: this.data.joinPolicy, busy: this.busy, writable: this.data.joinWritable,
            onOpenRequests: (): void => this.onOpenRequests(),
            onUpdate: (input: Record<string, Object>): void => this.onUpdate(input) })
        }
        if (this.data.support.topicMode) { this.topics() }
        this.memberPermissions()
        this.replies()
        if (this.data.projectShown) {
          UiListGroup({ heading: '', headingHidden: true }) {
            UiListRow({ label: $r('app.string.group169_project'), detail: $r('app.string.group169_project_hint'),
              detailLines: GROUP_HINT_LINES, value: this.data.projectName || $r('app.string.group169_project_auto') })
          }
        }
        if (this.data.support.archive) {
          UiListGroup({ heading: '', headingHidden: true }) {
            UiListRow({ label: $r('app.string.group169_archive'), detail: $r('app.string.group169_archive_hint'),
              detailLines: GROUP_HINT_LINES, destructive: true, rowEnabled: this.editable(),
              onRowClick: (): void => this.onArchive(true) })
          }
        }
      }
      GroupNote({ note: $r('app.string.group169_manage_caption') })
    }.width('100%')
  }
}
