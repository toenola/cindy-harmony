import { AppServices } from '../../core/AppServices';
import { ChatOwnedTaskTarget } from '../../core/chat/ChatCards';
import { GroupProcessEntry, loadGroupProcess } from '../../core/chat/groupCards';
import { DlInvokeOptions } from '../../core/device-link/DlClient';
import { unwrapInvokeResult } from '../../core/tasks/TaskStore';
import { ChatMessageBody } from './ChatMessageBody';
import { UiActionButton } from '../common/UiActions';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { UI_FONT_CAPTION, UI_ICON_SIZE_STANDARD, UI_SPACE_INLINE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN } from '../UiKit';

@Component
export struct ChatProcessLine {
  @Prop duration: number = -1;
  target: () => ChatOwnedTaskTarget | null = () => null;
  onPublicImage: (url: string) => void = () => {};
  @Prop @Watch('foregroundChanged') foreground: boolean = true;
  @State private expanded: boolean = false;
  @State private pending: boolean = false;
  @State private failed: boolean = false;
  @State private loaded: boolean = false;
  @State private measuredDuration: number = -1;
  @State private entries: GroupProcessEntry[] = [];
  private request: number = 0;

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
      this.entries = result.entries;
      this.loaded = true;
      this.measuredDuration = result.durationMs;
    } catch (_error) {
      if (current()) this.failed = true;
    } finally {
      if (this.request === request) this.pending = false;
    }
  }

  private toggle(): void {
    this.expanded = !this.expanded;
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

  build() {
    Column({ space: UI_SPACE_TIGHT }) {
      Row({ space: UI_SPACE_TIGHT }) {
        SymbolGlyph($r('sys.symbol.doc_text')).fontSize(UI_FONT_CAPTION).fontColor([$r('app.color.text_tertiary')])
        Text(this.label()).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
        SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
          .fontSize(UI_FONT_CAPTION).fontColor([$r('app.color.text_tertiary')])
      }.height(UI_ICON_SIZE_STANDARD)
        .responseRegion({ x: 0, y: (UI_ICON_SIZE_STANDARD - UI_TOUCH_TARGET_MIN) / 2,
          width: '100%', height: UI_TOUCH_TARGET_MIN })
        .accessibilityRole(AccessibilityRoleType.BUTTON).onClick((): void => this.toggle())
      if (this.expanded) {
        if (this.pending) {
          LoadingProgress().width(UI_SPACE_INLINE).height(UI_SPACE_INLINE)
        } else if (this.failed) {
          Text($r('app.string.group169_unavailable')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
          UiActionButton({ label: $r('app.string.group169_retry'), compact: true, onAction: (): void => { void this.load(); } })
        } else if (this.loaded && !this.entries.length) {
          Text($r('app.string.group169_empty')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
        }
        ForEach(this.entries, (entry: GroupProcessEntry) => {
          if (entry.kind === 'text') {
            ChatMessageBody({ content: entry.value, rich: true, onPublicImage: this.onPublicImage,
              messageKey: JSON.stringify(['group-process', this.target()?.executionId, entry.id]) })
          } else Text(entry.kind === 'thinking' ? $r('app.string.sys_thinking') : entry.value)
            .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
        }, (entry: GroupProcessEntry): string => entry.id)
      }
    }.alignItems(HorizontalAlign.Start)
  }
}
