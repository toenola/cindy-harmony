import { ChatJoinSettings } from '../ChatJoinSettings';
import { ChatSlowmode } from '../ChatSlowmode';
import { UI_FONT_BODY, UI_SPACE_PAGE } from '../../UiKit';
import { GlassListDivider } from '../../common/GlassListDivider';
import { UiCard, UiListGroup, UiListRow } from '../../common/UiList';
import { GroupChoice, GroupChoiceRow, GroupNote } from './GroupSettingsRows';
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
    UiListGroup({ heading: $r('app.string.group169_topic_mode'), footer: $r('app.string.group169_topic_mode_hint') }) {
      UiListRow({ label: $r('app.string.group169_topic_mode'), switchValue: this.data.topicMode, rowEnabled: this.editable(),
        onRowClick: (): void => this.onTopicMode(!this.data.topicMode) })
      if (this.data.topicMode) {
        GlassListDivider({ start: UI_SPACE_PAGE })
        GroupChoiceRow({ label: $r('app.string.group169_topic_post'), current: this.data.topicPostPermission, options: TOPIC_POST_CHOICES,
          rowEnabled: this.editable(), onChoose: (id: string): void => this.onUpdate({ 'topicPostPermission': id }) })
      }
    }
  }

  @Builder
  private intervals() {
    UiListGroup({ heading: $r('app.string.link162_slowmodeSection'),
      footer: this.data.topicMode ? $r('app.string.group169_slow_topic_hint') : $r('app.string.group169_slow_message_hint') }) {
      if (this.data.topicMode) {
        ChatSlowmode({ label: $r('app.string.link162_topicPostSlowmode'), busy: !this.editable(), seconds: this.data.topicPostSlowmodeSeconds,
          change: (seconds: number): void => this.onUpdate({ 'topicPostSlowmodeSeconds': seconds }) })
        GlassListDivider({ start: UI_SPACE_PAGE })
      }
      ChatSlowmode({ label: this.data.topicMode ? $r('app.string.link162_topicReplySlowmode') : $r('app.string.link162_messageSlowmode'),
        busy: !this.editable(), seconds: this.data.slowmodeSeconds,
        change: (seconds: number): void => this.onUpdate({ 'slowmodeSeconds': seconds }) })
    }
  }

  @Builder
  private memberPermissions() {
    if (this.data.support.memberInvites) {
      UiListGroup({ heading: $r('app.string.group169_member_permissions'), footer: $r('app.string.group169_member_invites_hint') }) {
        UiListRow({ label: $r('app.string.group169_member_invites'), switchValue: this.data.allowMemberInvites, rowEnabled: this.editable(),
          onRowClick: (): void => this.toggle('allowMemberInvites', !this.data.allowMemberInvites) })
      }
    }
    if (this.data.support.memberMentionAll) {
      UiListGroup({ heading: $r('app.string.group169_member_permissions'), headingHidden: this.data.support.memberInvites,
        footer: $r('app.string.group169_member_mention_all_hint') }) {
        UiListRow({ label: $r('app.string.group169_member_mention_all'), switchValue: this.data.allowMemberMentionAll, rowEnabled: this.editable(),
          onRowClick: (): void => this.toggle('allowMemberMentionAll', !this.data.allowMemberMentionAll) })
      }
    }
  }

  @Builder
  private replies() {
    UiListGroup({ heading: $r('app.string.group169_replies'), footer: this.replyHint() }) {
      GroupChoiceRow({ label: $r('app.string.group169_reply_mode'), current: this.data.responseMode, options: REPLY_CHOICES,
        rowEnabled: this.editable(), onChoose: (id: string): void => this.onUpdate({ 'responseMode': id }) })
    }
    if (this.data.support.replyInThread && !this.data.topicMode) {
      UiListGroup({ heading: '', headingHidden: true, footer: $r('app.string.group169_reply_thread_hint') }) {
        UiListRow({ label: $r('app.string.group169_reply_thread'), switchValue: this.data.replyInThread, rowEnabled: this.editable(),
          onRowClick: (): void => this.toggle('botReplyInThread', !this.data.replyInThread) })
      }
    }
    if (this.data.support.assistant) {
      UiListGroup({ heading: '', headingHidden: true, footer: $r('app.string.group169_assistant_hint') }) {
        UiListRow({ label: $r('app.string.group169_assistant'), switchValue: this.data.assistantEnabled,
          rowEnabled: this.data.assistantWritable && !this.busy,
          onRowClick: (): void => this.toggle('assistant', !this.data.assistantEnabled) })
      }
    }
    if (this.data.support.mentionAllBots && this.data.owner) {
      UiListGroup({ heading: '', headingHidden: true, footer: $r('app.string.group169_mention_bots_hint') }) {
        UiListRow({ label: $r('app.string.group169_mention_bots'), switchValue: this.data.allowMentionAllBots, rowEnabled: this.editable(),
          onRowClick: (): void => this.toggle('allowMentionAllBots', !this.data.allowMentionAllBots) })
      }
    }
    if (this.data.support.speakingMode) {
      UiListGroup({ heading: '', headingHidden: true, footer: this.data.speakingMode === 'sequential' ?
        $r('app.string.group169_speaking_sequential_note') : $r('app.string.group169_speaking_auto_note') }) {
        GroupChoiceRow({ label: $r('app.string.group169_speaking'), current: this.data.speakingMode, options: SPEAKING_CHOICES,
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
          UiListGroup({ heading: '', headingHidden: true, footer: $r('app.string.group169_unarchive_hint') }) {
            UiListRow({ label: $r('app.string.group169_unarchive'), rowEnabled: this.data.online && !this.busy,
              onRowClick: (): void => this.onArchive(false) })
          }
        }
      } else {
        if (this.data.support.rename) {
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
        if (this.data.support.slowmode) { this.intervals() }
        this.memberPermissions()
        this.replies()
        if (this.data.projectShown) {
          UiListGroup({ heading: '', headingHidden: true, footer: $r('app.string.group169_project_hint') }) {
            UiListRow({ label: $r('app.string.group169_project'), value: this.data.projectName || $r('app.string.group169_project_auto') })
          }
        }
        if (this.data.support.archive) {
          UiListGroup({ heading: '', headingHidden: true, footer: $r('app.string.group169_archive_hint') }) {
            UiListRow({ label: $r('app.string.group169_archive'), rowEnabled: this.editable(),
              onRowClick: (): void => this.onArchive(true) })
          }
        }
      }
      GroupNote({ note: $r('app.string.group169_manage_caption'), centered: true })
    }.width('100%')
  }
}
