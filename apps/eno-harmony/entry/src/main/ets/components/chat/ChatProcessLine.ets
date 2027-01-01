import { AppServices } from '../../core/AppServices';
import { ChatOwnedTaskTarget } from '../../core/chat/ChatCards';
import { GroupProcessSegment, loadGroupProcess } from '../../core/chat/groupCards';
import { DlInvokeOptions } from '../../core/device-link/DlClient';
import { formatHistoryWorkLine } from '../../core/messages/HistoryLinePresentation';
import { readStr } from '../../core/tasks/TaskModels';
import { unwrapInvokeResult } from '../../core/tasks/TaskStore';
import { ChatMessageBody } from './ChatMessageBody';
import { UiActionButton } from '../common/UiActions';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { GROUP_PROCESS_RAIL_INSET } from '../common/UiSurfaceTokens';
import { UI_FONT_CAPTION, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN,
  uiAnimateState, uiRevealTransition } from '../UiKit';

export class ChatProcessMemory {
  expanded: boolean = false;
  loaded: boolean = false;
  measuredDuration: number = -1;
  segments: GroupProcessSegment[] = [];
  opened: Set<string> = new Set();
}

@Component
struct ChatProcessWork {
  segment: GroupProcessSegment = { id: '', kind: 'work', text: '', lines: [] };
  opened: Set<string> = new Set();
  @State private expanded: boolean = false;
  onDisclosure: () => void = () => {};

  aboutToAppear(): void { this.expanded = this.opened.has(this.segment.id); }

  private toggle(): void {
    this.onDisclosure();
    uiAnimateState(this.getUIContext(), (): void => { this.expanded = !this.expanded; });
    if (this.expanded) this.opened.add(this.segment.id); else this.opened.delete(this.segment.id);
  }

  private lineText(line: Record<string, Object>): string {
    const context = this.getUIContext().getHostContext();
    return formatHistoryWorkLine(line, (key: string, args: string[]): string => harmonyV12String(context, key, ...args));
  }

  @Builder
  private toolLine(line: Record<string, Object>) {
    Row({ space: UI_SPACE_INLINE }) {
      SymbolGlyph(line['hasError'] === true ? $r('sys.symbol.exclamationmark_circle') : $r('sys.symbol.checkmark'))
        .fontSize(UI_FONT_CAPTION)
        .fontColor([line['hasError'] === true ? $r('app.color.danger') : $r('app.color.text_tertiary')])
      Text(this.lineText(line)).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
    }.width('100%')
  }

  build() {
    Column() {
      if (this.segment.title) {
        Row({ space: UI_SPACE_INLINE }) {
          SymbolGlyph($r('sys.symbol.code')).fontSize(UI_FONT_CAPTION).fontColor([$r('app.color.text_secondary')])
          Text(this.lineText(this.segment.title)).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
          SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
            .fontSize(UI_FONT_CAPTION).fontColor([$r('app.color.text_tertiary')])
        }.constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .onClick((): void => this.toggle())
        if (this.expanded) {
          Column({ space: UI_SPACE_INLINE }) {
            ForEach(this.segment.lines, (line: Record<string, Object>) => { this.toolLine(line) },
              (line: Record<string, Object>): string => readStr(line, 'key'))
          }.width('100%').padding({ left: UI_SPACE_PAGE, bottom: UI_SPACE_INLINE }).transition(uiRevealTransition())
        }
      } else {
        Row({ space: UI_SPACE_INLINE }) {
          SymbolGlyph($r('sys.symbol.wand_and_stars')).fontSize(UI_FONT_CAPTION).fontColor([$r('app.color.text_secondary')])
          Text($r('app.string.group169_process_thought')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct ChatProcessLine {
  @Prop diagramsActive: boolean = true;
  @Prop duration: number = -1;
  memory: ChatProcessMemory = new ChatProcessMemory();
  target: () => ChatOwnedTaskTarget | null = () => null;
  onPublicImage: (url: string, gallery: string[]) => void = () => {};
  @Prop @Watch('foregroundChanged') foreground: boolean = true;
  @State private expanded: boolean = false;
  onDisclosure: () => void = () => {};
  @State private pending: boolean = false;
  @State private failed: boolean = false;
  @State private loaded: boolean = false;
  @State private measuredDuration: number = -1;
  @State private segments: GroupProcessSegment[] = [];
  private request: number = 0;

  aboutToAppear(): void {
    this.expanded = this.memory.expanded;
    this.loaded = this.memory.loaded;
    this.measuredDuration = this.memory.measuredDuration;
    this.segments = this.memory.segments;
    if (this.expanded && !this.loaded) void this.load();
  }

  aboutToDisappear(): void { this.request++; }

  private foregroundChanged(): void {
    if (!this.foreground && this.pending) {
      this.request++;
      this.pending = false;
    } else if (this.foreground && this.expanded && !this.loaded) {
      void this.load();
    }
  }

  private async load(): Promise<void> {
    const target = this.target();
    if (!target || !this.foreground || this.pending) return;
    const app = AppServices.instance, scope = app.moduleScope, request = ++this.request;
    const current = (): boolean => this.request === request && this.expanded && this.foreground
      && app.moduleScope === scope && this.target()?.executionId === target.executionId;
    const requireCurrent = (): void => { if (!current()) throw new Error('OWNER_CHANGED'); };
    this.pending = true;
    this.failed = false;
    try {
      await app.openLink(target.deviceId);
      requireCurrent();
      const result = await loadGroupProcess(target, async (anchor: string): Promise<Object[]> => {
        requireCurrent();
        const options = new DlInvokeOptions();
        const window: Record<string, Object> = { 'radius': 80 };
        options.channel = 'local-db:messages:around-client-id';
        options.args = [target.sessionId, anchor, window];
        options.background = true;
        options.preSend = requireCurrent;
        const value = unwrapInvokeResult(await app.client.invoke(target.deviceId, options));
        if (!Array.isArray(value)) throw new Error('CHAT_RESPONSE_INVALID');
        return value as Object[];
      }, (): boolean => !current());
      if (!current()) return;
      this.segments = result.segments;
      this.loaded = true;
      this.measuredDuration = result.durationMs;
      this.memory.segments = result.segments;
      this.memory.loaded = true;
      this.memory.measuredDuration = result.durationMs;
    } catch (_error) {
      if (current()) this.failed = true;
    } finally {
      if (this.request === request) this.pending = false;
    }
  }

  private toggle(): void {
    this.onDisclosure();
    uiAnimateState(this.getUIContext(), (): void => { this.expanded = !this.expanded; });
    this.memory.expanded = this.expanded;
    if (!this.expanded) { this.request++; this.pending = false; }
    else if (!this.loaded) void this.load();
  }

  private label(): string {
    const context = this.getUIContext().getHostContext();
    const elapsed = this.duration >= 0 ? this.duration : this.measuredDuration;
    if (elapsed < 0) return harmonyV12String(context, 'group169_worked');
    const seconds = Math.max(1, Math.round(elapsed / 1000));
    let duration: string;
    if (seconds >= 86400) {
      duration = harmonyV12String(context, 'group169_days', Math.floor(seconds / 86400),
        Math.floor(seconds % 86400 / 3600), Math.floor(seconds % 3600 / 60));
    } else if (seconds >= 3600) {
      duration = harmonyV12String(context, 'group169_hours', Math.floor(seconds / 3600), Math.floor(seconds % 3600 / 60));
    } else if (seconds < 60) {
      duration = harmonyV12String(context, 'group169_seconds', seconds);
    } else if (seconds % 60 === 0) {
      duration = harmonyV12String(context, 'group169_minutes', Math.floor(seconds / 60));
    } else {
      duration = harmonyV12String(context, 'group169_minute_seconds', Math.floor(seconds / 60), seconds % 60);
    }
    return harmonyV12String(context, 'group169_took', duration);
  }

  @Builder
  private details() {
    Column({ space: UI_SPACE_GROUP }) {
      if (this.pending) {
        LoadingProgress().width(UI_SPACE_PAGE).height(UI_SPACE_PAGE)
      } else if (this.failed) {
        Text($r('app.string.group169_unavailable')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
        UiActionButton({ label: $r('app.string.group169_retry'), compact: true, onAction: (): void => { void this.load(); } })
      } else if (this.loaded && !this.segments.length) {
        Text($r('app.string.group169_empty')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
      }
      ForEach(this.segments, (segment: GroupProcessSegment) => {
        if (segment.kind === 'text') {
          ChatMessageBody({ diagramsActive: this.diagramsActive, content: segment.text, rich: true, onPublicImage: this.onPublicImage,
            messageKey: JSON.stringify(['group-process', this.target()?.executionId, segment.id]) })
        } else {
          ChatProcessWork({ segment: segment, opened: this.memory.opened, onDisclosure: this.onDisclosure })
        }
      }, (segment: GroupProcessSegment): string => segment.id)
    }.width('100%').alignItems(HorizontalAlign.Start)
      .padding({ left: UI_SPACE_GROUP })
      .border({ width: { left: 1 }, color: $r('app.color.border') })
  }

  build() {
    Column() {
      Row({ space: UI_SPACE_TIGHT }) {
        SymbolGlyph($r('sys.symbol.layer')).fontSize(UI_FONT_CAPTION).fontColor([$r('app.color.text_tertiary')])
        Text(this.label()).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
        SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
          .fontSize(UI_FONT_CAPTION).fontColor([$r('app.color.text_tertiary')])
      }.height(UI_TOUCH_TARGET_MIN)
        .accessibilityRole(AccessibilityRoleType.BUTTON).onClick((): void => this.toggle())
      if (this.expanded) {
        Column() { this.details() }.width('100%').padding({ left: GROUP_PROCESS_RAIL_INSET })
          .transition(uiRevealTransition())
      }
    }.alignItems(HorizontalAlign.Start)
      .margin({ top: -UI_SPACE_INLINE, bottom: this.expanded ? 0 : -UI_SPACE_INLINE })
  }
}
