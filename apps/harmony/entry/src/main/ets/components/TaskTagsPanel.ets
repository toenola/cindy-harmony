import { GlassCard } from './common/GlassCard';
import { UI_FONT_BODY, UI_SPACE_PAGE, UI_SPACE_GROUP, UI_TOUCH_TARGET_MIN } from './UiKit';
import { AppServices } from '../core/AppServices';
import { harmonyV12String } from '../core/HarmonyStrings';
import { TaskTag, taskTagEditRevision, taskTagErrorKey, taskTagNameKey } from '../core/tasks/homeActions';
import { TagCatalog, tagCatalog, runTags, tagColor } from '../core/tasks/TaskTagStore';
import { readObj, readStr } from '../core/tasks/TaskModels';
import { UiActionButton } from './common/UiActions';
import { uiConfirm, uiConfirmCopy, uiToast } from './common/UiOverlay';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';

export function tagName(context: UIContext, tag: TaskTag): string {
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

@Component
export struct TaskTagsPanel {
  deviceId: string = '';
  sessionId: string = '';
  @State private catalog: TagCatalog = new TagCatalog();
  @State private chosen: TaskTag[] = [];
  @State private nameText: string = '';
  @State private tint: string = '';
  @State private sorting: boolean = false;
  @State private editor: boolean = false;
  @State private busy: boolean = false;
  @State private online: boolean = false;
  @State private failure: string = '';
  @State private pending: string = '';
  private original: TaskTag | null = null;
  private owner: string = '';
  private alive: boolean = false;
  private off: Array<() => void> = [];
  private copy(key: string): string { return harmonyV12String(this.getUIContext().getHostContext(), 'v160_action_' + key); }
  private active(): boolean { return this.alive && this.owner === AppServices.instance.moduleScope; }
  private sync(): void {
    const app = AppServices.instance;
    this.online = this.active() && app.client.getStatus() === 'online' && app.tasks.deviceList.some((device: PresenceSnapshot): boolean =>
      device.deviceId === this.deviceId && device.online && device.remoteControlEnabled);
    this.catalog = this.active() ? tagCatalog(this.deviceId) : new TagCatalog();
    this.chosen = this.active() ? app.tasks.findSessionById(this.sessionId, this.deviceId)?.tags ?? [] : [];
  }
  aboutToAppear(): void {
    const app = AppServices.instance;
    this.owner = app.moduleScope; this.alive = true;
    const update = (): void => {
      const before = this.online; this.sync();
      if (!before && this.online) void this.load();
    };
    this.off.push(app.tasks.onChanged(update), app.onStatus(update), app.auth.onChanged(update),
      app.onModulePush((device: string, channel: string): void => {
        if (device === this.deviceId && channel === 'local-db:task-tags:changed') this.sync();
      }));
    update();
  }
  aboutToDisappear(): void { this.alive = false; this.off.forEach((fn: () => void): void => fn()); }
  private async run(request: Record<string, Object>): Promise<Record<string, Object> | null> {
    if (!this.online || this.busy || !this.active()) return null;
    this.busy = true; this.failure = '';
    try {
      const result = await runTags(this.deviceId, request, (): boolean => this.active());
      if (!this.active()) return null;
      this.sync(); return result;
    } catch (err) {
      if (this.active()) this.failure = taskTagErrorKey(err as Error, readStr(request, 'action'));
      return null;
    } finally {
      this.busy = false;
      if (this.failure === 'conflict' && request['action'] !== 'get') void this.load();
    }
  }
  private async load(): Promise<void> {
    const req: Record<string, Object> = { 'action': 'get', 'sessionIds': [this.sessionId] };
    const conflict = this.failure === 'conflict';
    if (await this.run(req) && conflict) this.failure = 'conflict';
  }
  private selected(tag: TaskTag): boolean { return this.chosen.some((row: TaskTag): boolean => row.id === tag.id); }
  private async attach(id: string, remove: boolean): Promise<boolean> {
    const req: Record<string, Object> = { 'action': remove ? 'detach' : 'attach', 'sessionIds': [this.sessionId], 'tagIds': [id] };
    return !!await this.run(req);
  }
  private move(index: number, to: number): void {
    if (index === to) return;
    const original = this.catalog.tags.map((tag: TaskTag): string => tag.id), order = original.slice();
    order.splice(to, 0, order.splice(index, 1)[0]);
    const request: Record<string, Object> = { 'action': 'reorder', 'tagIds': order, 'expectedOrder': original };
    void this.run(request);
  }
  private edit(tag: TaskTag | null): void {
    this.original = tag; this.editor = true; this.pending = '';
    this.nameText = tag ? tagName(this.getUIContext(), tag) : '';
    this.tint = tag ? (tag.color === 'none' ? 'white' : tag.color) : this.catalog.colors[0];
  }
  private async save(): Promise<void> {
    const tag = this.original;
    if (!this.pending) {
      const request: Record<string, Object> = { 'action': tag ? 'update' : 'create' };
      if (tag) {
        request['revision'] = taskTagEditRevision(tag, this.catalog.tags); request['tagId'] = tag.id;
        if (this.nameText !== tagName(this.getUIContext(), tag)) {
          request['name'] = this.nameText; request['nameCustomized'] = true;
        }
      } else request['name'] = this.nameText;
      if (this.catalog.colors.includes(this.tint)) request['color'] = this.tint;
      if (!await this.run(request)) return;
      if (!tag) this.pending = this.catalog.tags.find((item: TaskTag): boolean => item.name === this.nameText.trim())?.id ?? '';
    }
    if (this.pending && !await this.attach(this.pending, false)) return;
    this.pending = ''; this.editor = false;
  }
  private async removeTag(): Promise<void> {
    if (!this.original) return;
    const request: Record<string, Object> = { 'action': 'previewDelete', 'tagId': this.original.id };
    const result = await this.run(request);
    if (!result?.['deletion']) return;
    const deletion = readObj(result, 'deletion');
    if (!await uiConfirm(this.getUIContext(), uiConfirmCopy(this.nameText,
      this.copy('affected').replace('{n}', String(deletion['count'])), this.copy('delete'), this.copy('cancel'), true))) return;
    request['action'] = 'delete'; request['revision'] = deletion['revision']; request['expectedCount'] = deletion['count'];
    if (await this.run(request)) this.editor = false;
  }
  build() {
    Scroll() {
      Column({ space: 10 }) {
        if (!this.online || this.failure) {
          Text(this.copy(this.online ? this.failure : 'offline')).fontColor($r('app.color.text_secondary'))
          if (this.online && this.failure !== 'unavailable') {
            UiActionButton({ label: this.copy('retry'), onAction: (): void => { void this.load(); } })
          }
        }
        if (this.editor) {
          TextInput({ text: this.nameText, placeholder: this.copy('name') }).enabled(!this.pending && !this.busy)
            .onChange((value: string): void => { this.nameText = value; })
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.catalog.colors, (color: string) => {
              Circle().width(28).height(28).fill(tagColor(color)).margin(8)
                .stroke(this.tint === color ? $r('app.color.accent') : $r('app.color.border')).strokeWidth(this.tint === color ? 3 : 1)
                .accessibilityText(this.copy(color)).onClick((): void => { this.tint = color; })
            }, (color: string) => color + this.tint)
          }.enabled(!this.pending && !this.busy)
          Row() {
            UiActionButton({ label: this.copy('cancel'), actionEnabled: !this.busy, onAction: (): void => { this.editor = false; } })
            if (this.original) {
              UiActionButton({ label: this.copy('delete'), actionEnabled: this.online && !this.busy,
                onAction: (): void => { void this.removeTag(); } })
            }
            UiActionButton({ label: this.copy(this.pending ? 'attach' : 'save'),
              actionEnabled: this.online && !this.busy && !!this.nameText.trim() && (this.catalog.colors.includes(this.tint)
                || (this.original?.color === 'none' && this.tint === 'white')), onAction: (): void => { void this.save(); } })
          }
        } else {
          Row() {
            if (this.catalog.tags.length > 1) {
              Button(this.sorting ? $r('app.string.relay_done') : $r('app.string.v138_sort'))
                .buttonStyle(ButtonStyleMode.TEXTUAL).enabled(!this.busy && (this.sorting || this.online))
                .onClick(() => { this.sorting = !this.sorting; })
            }
            Blank()
            if (!this.sorting) {
              Button(this.copy('create')).buttonStyle(ButtonStyleMode.TEXTUAL)
                .enabled(this.online && !this.busy && this.failure !== 'unavailable').onClick(() => this.edit(null))
            }
          }.width('100%')
          if (this.catalog.tags.length) {
            GlassCard() {
              List() {
                ForEach(this.catalog.tags, (tag: TaskTag) => {
                  ListItem() {
                    Row({ space: UI_SPACE_GROUP }) {
                      Circle().width(16).height(16).fill(tagColor(tag.color)).stroke($r('app.color.border')).strokeWidth(1)
                      Text(tagName(this.getUIContext(), tag)).fontColor($r('app.color.text_primary')).fontSize(UI_FONT_BODY)
                        .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                      if (this.sorting) {
                        SymbolGlyph($r('sys.symbol.list_bullet')).fontSize(18).fontColor([$r('app.color.text_secondary')])
                      } else if (this.selected(tag)) {
                        SymbolGlyph($r('sys.symbol.checkmark')).fontSize(16).fontColor([$r('app.color.accent')])
                      }
                    }.width('100%').height(UI_TOUCH_TARGET_MIN).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
                    .onClick(() => { if (!this.sorting) this.edit(tag); })
                  }
                }, (tag: TaskTag) => JSON.stringify([tag, this.selected(tag)]))
                .onMove(this.sorting ? (from: number, to: number): void => this.move(from, to) : undefined)
              }.width('100%').height(this.catalog.tags.length * UI_TOUCH_TARGET_MIN)
              .divider({ strokeWidth: 0.5, color: $r('app.color.border'), startMargin: UI_SPACE_PAGE })
              .enabled(this.online && !this.busy)
            }
          }
        }
      }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
    }.width('100%')
  }
}
