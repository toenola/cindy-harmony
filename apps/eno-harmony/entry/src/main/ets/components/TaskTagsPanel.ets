import { harmonyV12String } from '../core/HarmonyStrings';
import { TaskTag, taskTagErrorKey, taskTagNameKey } from '../core/tasks/homeActions';
import { runTags, tagColor } from '../core/tasks/TaskTagStore';
import { uiToast } from './common/UiOverlay';

function tagName(context: UIContext, tag: TaskTag): string {
  const key = taskTagNameKey(tag);
  return key ? harmonyV12String(context.getHostContext(), 'v160_action_' + key.split('.')[1]) : tag.name;
}

@Component
export struct TaskTagDots {
  @Prop tags: TaskTag[] = [];
  build() {
    Row({ space: 3 }) {
      ForEach(this.tags.slice(0, 4), (tag: TaskTag) => {
        Circle().width(10).height(10).fill(tagColor(tag.color)).stroke($r('app.color.border')).strokeWidth(1)
          .accessibilityText(tagName(this.getUIContext(), tag))
      }, (tag: TaskTag) => JSON.stringify(tag))
    }
  }
}

@Component
export struct TaskTagShortcuts {
  @Prop shortcuts: TaskTag[] = [];
  @Prop selected: TaskTag[] = [];
  @Prop online: boolean = false;
  deviceId: string = '';
  sessionId: string = '';
  dismiss: () => void = () => {};
  current: () => boolean = () => false;

  private chosen(tag: TaskTag): boolean {
    return this.selected.some((item: TaskTag) => item.id === tag.id);
  }

  private async flip(tag: TaskTag): Promise<void> {
    const context = this.getUIContext();
    const current = this.current;
    const device = this.deviceId;
    const action = this.chosen(tag) ? 'detach' : 'attach';
    const request: Record<string, Object> = { 'action': action, 'tagIds': [tag.id], 'sessionIds': [this.sessionId] };
    this.dismiss();
    try { await runTags(device, request, current); }
    catch (err) {
      if (current()) uiToast(context, harmonyV12String(context.getHostContext(), 'v160_action_' + taskTagErrorKey(err as Error, action)));
    }
  }

  build() {
    Row() {
      ForEach(this.shortcuts.slice(0, 6), (tag: TaskTag) => {
        Circle().width(22).height(22).margin(6).fill(tagColor(tag.color))
          .stroke(this.chosen(tag) ? $r('app.color.accent') : $r('app.color.border'))
          .strokeWidth(2).accessibilityText(tagName(this.getUIContext(), tag)).enabled(this.online)
          .onClick((): void => { void this.flip(tag); })
      }, (tag: TaskTag) => JSON.stringify([tag, this.chosen(tag)]))
    }
  }
}
