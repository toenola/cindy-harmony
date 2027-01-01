import { AppServices } from '../../core/AppServices';
import { PendingInteraction } from '../../core/interactions/InteractionStore';
import { publicationLimit } from '../../core/messages/portable/taskPresentation';
import { harmonyV12String } from '../../core/HarmonyStrings';
import { audienceScope, AudienceOption, audienceDirectory, initialAudience, publishAudience } from '../../core/interactions/PluginPublish';
import { readObj, readStr } from '../../core/tasks/TaskModels';
import { UiActionButton, UiActionKind } from '../common/UiActions';
import { UiListRow, UiListGroup } from '../common/UiList';

@Component
export struct PluginPublishCard {
  @Prop @Watch('resetDraft') item: PendingInteraction = new PendingInteraction();
  @Prop busy: boolean = false;
  @Prop failure: string = '';
  decide: (decision: Record<string, Object>) => void = () => {};
  @State private allMembers: boolean = false;
  @State private emailPage: number = 0;
  @State private selected: AudienceOption[] = [];
  @State private departments: AudienceOption[] = [];
  @State private matches: AudienceOption[] = [];
  @State private query: string = '';
  @State private failed: boolean = false;
  private request: string = '';
  private generation: number = 0;
  private timer: number = -1;

  aboutToAppear(): void { this.resetDraft(); }

  aboutToDisappear(): void {
    this.generation++;
    clearTimeout(this.timer);
  }

  private audience(): Record<string, Object> { return readObj(this.item.raw, 'audience'); }
  private mode(): string { return readStr(this.audience(), 'kind'); }
  private facts(): Record<string, Object> { return readObj(this.item.raw, 'facts'); }

  private resetDraft(): void {
    if (this.request === this.item.requestId) return;
    this.request = this.item.requestId;
    this.generation++;
    clearTimeout(this.timer);
    this.query = '';
    this.failed = false;
    this.matches = [];
    this.departments = [];
    this.emailPage = 0;
    this.selected = initialAudience(this.audience());
    this.allMembers = readStr(readObj(this.audience(), 'initial'), 'type') === 'all';
    if (this.mode() === 'editable' && !this.allMembers) void this.load('');
  }

  private async load(query: string): Promise<void> {
    const generation = this.generation;
    const app = AppServices.instance;
    const scope = app.moduleScope;
    const current = (): boolean => this.generation === generation && scope === app.moduleScope && (!query || query === this.query);
    try {
      const token = await app.auth.getAccessToken();
      if (!current()) return;
      if (!token) throw new Error('UNAUTHENTICATED');
      const rows = await audienceDirectory(token, query);
      if (!current()) return;
      if (query) this.matches = rows;
      else this.departments = rows;
    } catch (error) {
      if (current()) this.failed = true;
    }
  }

  private search(value: string): void {
    clearTimeout(this.timer);
    this.query = value.trim();
    this.matches = [];
    if (this.query && this.query.length <= 254) this.timer = setTimeout(() => { void this.load(this.query); }, 250);
  }

  private available(): AudienceOption[] {
    const rows = this.matches.concat(this.departments.filter((row: AudienceOption) => row.name.toLowerCase().includes(this.query.toLowerCase())));
    if (/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(this.query) && this.query.length <= 254) {
      rows.push(new AudienceOption('emails', this.query, this.query));
    }
    return rows.filter((row: AudienceOption) => !this.selected.some((picked: AudienceOption) => picked.key() === row.key()));
  }

  private limitText(): string {
    const scope = audienceScope(this.allMembers, this.selected);
    if (!scope) return '';
    const limit = publicationLimit(scope, this.facts(), this.audience());
    if (!limit) return '';
    const context = this.getUIContext().getHostContext();
    if (limit.kind === 'payload') return harmonyV12String(context, 'v171_payloadTooLarge');
    return harmonyV12String(context, 'v171_tooMany').replace('{{kind}}', harmonyV12String(context, 'v171_specified'))
      .replace('{{max}}', String(limit.max)).replace('{{count}}', String(limit.count));
  }

  private emailPages(): number {
    return Math.ceil(this.selected.filter((row: AudienceOption) => row.group === 'emails').length / 50);
  }

  private visibleAudience(): AudienceOption[] {
    return this.selected.filter((row: AudienceOption) => row.group !== 'emails').concat(
      this.selected.filter((row: AudienceOption) => row.group === 'emails').slice(this.emailPage * 50, this.emailPage * 50 + 50));
  }

  private canPublish(): boolean {
    return this.mode() === 'locked' || (this.mode() === 'editable' && publishAudience(this.allMembers, this.selected, this.facts(), this.audience()) !== null);
  }

  private answer(confirmed: boolean): void {
    const result: Record<string, Object> = { 'kind': this.item.kind, 'confirmed': confirmed };
    if (confirmed && this.mode() === 'editable') {
      const scope = publishAudience(this.allMembers, this.selected, this.facts(), this.audience());
      if (!scope) return;
      result['visibilityAudience'] = scope;
    }
    this.decide(result);
  }

  private reason(): ResourceStr {
    const reason = readStr(this.audience(), 'reason');
    if (this.mode() === 'locked') return $r('app.string.v162_publish_keepCurrent');
    if (this.mode() === 'blocked') return reason === 'legacyRoles' ? $r('app.string.v162_publish_blockedLegacyRoles') : $r('app.string.v162_publish_blockedLocked');
    if (reason === 'archived') return $r('app.string.v162_publish_archived');
    if (reason === 'commonManaged') return $r('app.string.v162_publish_commonManaged');
    if (reason === 'repositoryManaged') return $r('app.string.v162_publish_repositoryManaged');
    return $r('app.string.v162_publish_forbidden');
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(readStr(this.facts(), 'name') + ' · ' + readStr(this.facts(), 'version')).layoutWeight(1)
          .fontColor($r('app.color.text_primary'))
        UiActionButton({ label: $r('app.string.v162_publish_cancel'), actionEnabled: !this.busy, onAction: () => this.answer(false) })
        UiActionButton({ label: $r('app.string.v162_publish_confirm'), kind: UiActionKind.Primary,
          actionEnabled: !this.busy && this.canPublish(), onAction: () => this.answer(true) })
      }.width('100%')
      Text((readStr(this.facts(), 'orgName') || readStr(this.facts(), 'orgSlug')) + ' · ' + readStr(this.facts(), 'ghostId')
        + ' · ' + String(this.facts()['sizeBytes']) + ' B').fontColor($r('app.color.text_secondary'))
      if (this.failure) { Text(this.failure).fontColor($r('app.color.danger')) }
      if (this.mode() === 'editable') {
        UiListGroup({ heading: '' }) {
          UiListRow({ label: $r('app.string.v162_publish_all'), checkedRow: this.allMembers,
            onRowClick: () => { this.allMembers = true; } })
          UiListRow({ label: $r('app.string.v162_publish_specified'), checkedRow: !this.allMembers,
            onRowClick: () => { this.allMembers = false; if (!this.departments.length) void this.load(''); } })
          if (!this.allMembers) {
            ForEach(this.audience()['unresolved'] as Record<string, Object>[], (entry: Record<string, Object>) => {
              UiListRow({ label: readStr(entry, 'text'), detail: entry['reason'] === 'ambiguous'
                ? $r('app.string.v162_publish_ambiguous') : $r('app.string.v162_publish_notFound') })
            })
            TextInput({ placeholder: $r('app.string.v162_publish_search'), text: this.query }).onChange((value: string) => this.search(value))
            if (this.failed) {
              UiListRow({ label: $r('app.string.v162_publish_loadFailed'), value: $r('app.string.v162_publish_retry'),
                onRowClick: () => { this.failed = false; void this.load(''); if (this.query) void this.load(this.query); } })
            }
            if (this.limitText()) { Text(this.limitText()).fontColor($r('app.color.danger')) }
            if (this.emailPages() > 1) {
              Row({ space: 8 }) {
                UiActionButton({ label: $r('app.string.v171_previousPage'), compact: true, actionEnabled: this.emailPage > 0,
                  onAction: () => { this.emailPage--; } })
                Text(String(this.emailPage + 1) + ' / ' + String(this.emailPages())).fontColor($r('app.color.text_secondary'))
                UiActionButton({ label: $r('app.string.v171_nextPage'), compact: true, actionEnabled: this.emailPage + 1 < this.emailPages(),
                  onAction: () => { this.emailPage++; } })
              }
            }
            ForEach(this.visibleAudience(), (row: AudienceOption) => {
              UiListRow({ label: row.name, checkedRow: true,
                onRowClick: () => { this.selected = this.selected.filter((value: AudienceOption) => value.key() !== row.key());
                  if (this.emailPage > 0 && this.emailPage >= this.emailPages()) this.emailPage--; } })
            }, (row: AudienceOption) => row.key())
            ForEach(this.available(), (row: AudienceOption) => {
              UiListRow({ label: row.name, onRowClick: () => { this.selected = this.selected.concat([row]); } })
            }, (row: AudienceOption) => row.key())
          }
        }
      } else {
        Text(this.reason()).fontColor($r('app.color.text_secondary'))
      }
    }.width('100%')
  }
}
